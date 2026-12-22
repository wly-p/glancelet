import Foundation

public enum LinkStatus: Equatable, Sendable {
    case off                     // the user released the port
    case searching
    case starting
    case connected(DeviceInfo)
    case choosePort([String])
    case failed(LinkError)       // retried automatically
}

/// Keeps one device showing the latest frame. Owns the serial port on its own thread;
/// callers only state what should be shown.
public final class DeviceLink: @unchecked Sendable {
    public struct Stats: Sendable { public var frames = 0, resends = 0, connects = 0 }

    /// Called on the link thread whenever the status changes.
    public var onStatus: (@Sendable (LinkStatus) -> Void)?
    /// Called on the link thread with the port path after a successful connection.
    public var onPort: (@Sendable (String) -> Void)?

    private let lock = NSCondition()
    // Wanted state, guarded by `lock`.
    private var frame = Frame()
    private var powered = true
    private var contrast: UInt8 = 0xCF
    private var enabled = true
    private var preferred: String?
    private var stopping = false
    private var changes = 0
    private var settled = -1       // the last `changes` value fully applied to the device
    private var finished = false
    private var rejected: [String: Int] = [:]
    private var _stats = Stats()
    private var _status = LinkStatus.searching

    // Link thread only.
    private var transport: Transport?
    private var info = DeviceInfo()
    private var shown = Frame()
    private var unknown: Set<Int> = []
    private var sequence: UInt8 = 0
    private var tail: [UInt8] = []   // recent input, to notice a restart
    private var sentPower: Bool?
    private var sentContrast: UInt8?
    private var lastExchange = Date.distantPast

    private let findPorts: () -> [String]
    private let openPort: (String) throws -> Transport
    private let bootTimeout: Double
    private let retryDelay: Double
    private let heartbeat: Double

    public convenience init(preferredPort: String? = nil) {
        self.init(findPorts: PortFinder.candidates, openPort: { try SerialPort(path: $0) })
        preferred = preferredPort
    }

    init(findPorts: @escaping () -> [String], openPort: @escaping (String) throws -> Transport,
         bootTimeout: Double = 5, retryDelay: Double = 2, heartbeat: Double = 2) {
        self.findPorts = findPorts
        self.openPort = openPort
        self.bootTimeout = bootTimeout
        self.retryDelay = retryDelay
        self.heartbeat = heartbeat
    }

    public func start() {
        let thread = Thread { [self] in run() }
        thread.name = "Glancelet device link"
        thread.start()
    }

    // MARK: Wanted state

    public var status: LinkStatus { lock.withLock { _status } }
    public var stats: Stats { lock.withLock { _stats } }

    public func show(_ new: Frame) { change { guard frame != new else { return false }; frame = new; return true } }
    public func setContrast(_ value: UInt8) { change { guard contrast != value else { return false }; contrast = value; return true } }
    public func setEnabled(_ on: Bool) { change { rejected = [:]; enabled = on; return true } }
    public func usePort(_ path: String?) { change { rejected = [:]; preferred = path; return true } }
    public func retry() { change { rejected = [:]; return true } }

    /// With `wait`, returns once the device has switched or after that many seconds.
    public func setPowered(_ on: Bool, wait: Double = 0) {
        change { powered = on; return true }
        guard wait > 0 else { return }
        let deadline = Date().addingTimeInterval(wait)
        lock.withLock {
            let goal = changes
            while settled < goal, case .connected = _status, lock.wait(until: deadline) {}
        }
    }

    /// Turns the display back on so the device can play its idle animation, then frees the port.
    public func stop(wait: Double = 1.5) {
        setPowered(true, wait: wait)
        change { stopping = true; return true }
        let deadline = Date().addingTimeInterval(wait)
        lock.withLock { while !finished, lock.wait(until: deadline) {} }
    }

    private func change(_ body: () -> Bool) {
        lock.withLock {
            if body() { changes += 1; lock.broadcast() }
        }
    }

    // MARK: Link thread

    private func run() {
        while true {
            let (stop, on, seen) = lock.withLock { (stopping, enabled, changes) }
            if stop { break }
            if !on {
                disconnect()
                set(.off)
                sleep(until: .distantFuture, unlessChangedSince: seen)
                continue
            }
            do {
                if transport == nil, try !connect() {
                    sleep(until: Date().addingTimeInterval(retryDelay), unlessChangedSince: seen)
                    continue
                }
                try update()
                lock.withLock { settled = seen; lock.broadcast() }
                sleep(until: lastExchange.addingTimeInterval(heartbeat), unlessChangedSince: seen)
            } catch {
                disconnect()
                set(.failed(error as? LinkError ?? .disconnected("\(error)")))
                // Waits out the delay even while new frames keep arriving.
                pause(retryDelay)
            }
        }
        disconnect()
        lock.withLock { finished = true; lock.broadcast() }
    }

    private func sleep(until date: Date, unlessChangedSince seen: Int) {
        lock.withLock { while changes == seen, lock.wait(until: date) {} }
    }

    private func pause(_ seconds: Double) {
        let deadline = Date().addingTimeInterval(seconds)
        lock.withLock { while !stopping, enabled, lock.wait(until: deadline) {} }
    }

    private func set(_ status: LinkStatus) {
        let changed = lock.withLock { () -> Bool in
            guard _status != status else { return false }
            _status = status
            lock.broadcast()
            return true
        }
        if changed { onStatus?(status) }
    }

    private func disconnect() {
        transport?.close()
        transport = nil
    }

    private func connect() throws -> Bool {
        let present = findPorts()
        let (wanted, tries) = lock.withLock { () -> (String?, [String: Int]) in
            rejected = rejected.filter { present.contains($0.key) }  // replugging gives a port a fresh start
            return (preferred, rejected)
        }
        // Opening a port resets the board behind it, so leave boards that did not answer alone.
        let usable = present.filter { tries[$0, default: 0] < 2 }
        guard let path = usable.first(where: { $0 == wanted }) ?? (usable.count == 1 ? usable[0] : nil) else {
            if usable.count > 1 { set(.choosePort(usable)) }
            else { set(present.isEmpty ? .searching : .failed(.noReply)) }
            return false
        }
        let port = try openPort(path)
        transport = port
        set(.starting)
        var boot = ""
        let deadline = Date().addingTimeInterval(bootTimeout)
        while !boot.contains("READY") {
            if lock.withLock({ stopping || !enabled }) { disconnect(); return false }
            guard Date() < deadline else {
                lock.withLock { rejected[path, default: 0] += 1 }
                throw LinkError.noReply
            }
            boot += String(decoding: try port.read(timeout: 0.1), as: UTF8.self)
        }
        info = DeviceInfo(boot: boot)
        tail = []
        forgetDisplay()
        lock.withLock { rejected[path] = nil; preferred = path; _stats.connects += 1 }
        onPort?(path)
        set(.connected(info))
        return true
    }

    private func forgetDisplay() {
        shown = Frame(width: info.width, height: info.height)
        unknown = Set(0..<shown.pages)
        sentPower = nil
        sentContrast = nil
    }

    private func update() throws {
        // The device may have started its idle animation, which overwrites the display.
        if Date().timeIntervalSince(lastExchange) > 4 { forgetDisplay() }
        var (target, on, level) = lock.withLock { (frame, powered, contrast) }
        if target.width != shown.width || target.height != shown.height { target = Frame(width: shown.width, height: shown.height) }
        if !on, !info.capabilities.contains("power") { target = Frame(width: shown.width, height: shown.height) }

        var controls: [UInt8] = []
        if info.capabilities.contains("contrast"), sentContrast != level { controls += Wire.packet("C", level) }
        // Off goes first; on goes last, once the new picture is in place.
        let power = info.capabilities.contains("power") ? Wire.packet("P", on ? 1 : 0) : []
        if !on, sentPower != false { controls += power }
        if !controls.isEmpty { _ = try exchange([], extra: controls, for: target) }
        sentContrast = level

        var failures = 0
        while case let runs = Wire.runs(from: shown, to: target, unknown: unknown), !runs.isEmpty {
            // Three pages fit the device's 512-byte receive buffer.
            if try exchange(Array(runs.prefix(3)), for: target) {
                failures = 0
            } else {
                failures += 1
                lock.withLock { _stats.resends += 1 }
                if failures >= 8 { throw LinkError.disconnected("device stopped answering") }
            }
            if runs.count <= 3, failures == 0 { lock.withLock { _stats.frames += 1 } }
        }
        // Repeating the power state in every heartbeat makes up for a lost packet.
        if sentPower != on || Date().timeIntervalSince(lastExchange) >= heartbeat * 0.9 {
            var failures = 0
            while try !exchange([], extra: power, for: target) {
                failures += 1
                if failures >= 8 { throw LinkError.disconnected("device stopped answering") }
            }
            sentPower = on
        }
    }

    /// Sends one batch and records the pages the device confirms. False if any must be resent.
    private func exchange(_ runs: [Wire.Run], extra: [UInt8] = [], for target: Frame) throws -> Bool {
        guard let transport else { throw LinkError.disconnected("closed") }
        sequence &+= 1
        try transport.write(extra + runs.flatMap { $0.packet(from: target) } + Wire.packet("F", sequence))
        var buffer: [UInt8] = []
        let deadline = Date().addingTimeInterval(0.3)
        while Date() < deadline {
            let received = try transport.read(timeout: 0.05)
            buffer += received
            tail = Array((tail + received).suffix(64))
            if String(decoding: tail, as: UTF8.self).contains("READY") {  // it restarted by itself
                tail = []
                forgetDisplay()
                return false
            }
            if let pages = Wire.ack(in: buffer, sequence: sequence) {
                lastExchange = Date()
                let written = runs.filter { pages >> $0.page & 1 == 1 }
                for run in written {
                    shown.copy(run, from: target)
                    unknown.remove(run.page)
                }
                return written.count == runs.count
            }
        }
        return false
    }
}

extension Frame {
    mutating func copy(_ run: Wire.Run, from other: Frame) {
        for x in run.first * 8..<(run.first + run.count) * 8 {
            for y in run.page * 8..<run.page * 8 + 8 { self[x, y] = other[x, y] }
        }
    }
}
