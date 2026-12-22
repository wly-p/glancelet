import AppKit
import GlanceletCore
import ServiceManagement

enum StyleChoice: String, CaseIterable, Identifiable {
    case clock, system, rotate
    var id: Self { self }
}

@MainActor
final class Screen: ObservableObject {
    @Published fileprivate(set) var frame = Frame()
}

@MainActor
final class AppModel: ObservableObject {
    /// Separate, so that a new frame redraws only the preview and not the menu bar icon.
    let screen = Screen()
    @Published private(set) var status = LinkStatus.searching
    @Published private(set) var hooksInstalled = false
    @Published private(set) var heardFromClaude = false
    @Published private(set) var eventError: String?
    @Published var notice: String?
    @Published var paused = false { didSet { updatePower() } }

    @Published var style: StyleChoice { didSet { defaults.set(style.rawValue, forKey: "style"); tick() } }
    @Published var clock: ClockLook { didSet { defaults.set(clock.rawValue, forKey: "clock"); tick() } }
    @Published var look: SystemLook { didSet { defaults.set(look.rawValue, forKey: "look"); tick() } }
    @Published private(set) var metrics: [Metric] { didSet { defaults.set(metrics.map(\.rawValue), forKey: "metrics"); tick() } }
    @Published var showClaude: Bool { didSet { defaults.set(showClaude, forKey: "showClaude"); tick() } }
    @Published var brightness: Double { didSet { defaults.set(brightness, forKey: "brightness"); link.setContrast(UInt8(brightness)) } }
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    let hooks = ClaudeHooks()
    private let defaults = UserDefaults.standard
    private let link: DeviceLink
    private let sampler = SystemSampler()
    private var sessions = ClaudeSessions()
    private var server: EventServer?
    private var timer: Timer?
    private var lastSample = Date.distantPast
    private var locked = false
    private var asleep = false
    private var running = false
    private var activity: NSObjectProtocol?

    init() {
        defaults.register(defaults: ["style": "clock", "showClaude": true, "brightness": 207.0])
        style = StyleChoice(rawValue: defaults.string(forKey: "style") ?? "") ?? .clock
        clock = ClockLook(rawValue: defaults.string(forKey: "clock") ?? "") ?? .numbers
        look = SystemLook(rawValue: defaults.string(forKey: "look") ?? "") ?? .numbers
        let saved = defaults.stringArray(forKey: "metrics") ?? []
        metrics = saved.isEmpty ? Metric.allCases : Metric.allCases.filter { saved.contains($0.rawValue) }
        showClaude = defaults.bool(forKey: "showClaude")
        brightness = min(255, max(1, defaults.double(forKey: "brightness")))
        link = DeviceLink(preferredPort: defaults.string(forKey: "port"))
    }

    /// False if another copy is already running.
    func start() -> Bool {
        do {
            server = try EventServer { [weak self] event in
                nonisolated(unsafe) let event = event
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.receive(event) } }
            }
        } catch EventServer.Failure.alreadyRunning {
            return false
        } catch {
            eventError = "\(error)"
        }
        hooksInstalled = hooks.isInstalled
        // Without this macOS slows our timers, since the app never has a visible window.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Updating the display")
        link.onStatus = { [weak self] s in DispatchQueue.main.async { MainActor.assumeIsolated { self?.status = s } } }
        link.onPort = { path in UserDefaults.standard.set(path, forKey: "port") }
        link.setContrast(UInt8(brightness))
        link.start()
        running = true
        observeSleep()
        tick()
        return true
    }

    func shutDown() {
        timer?.invalidate()
        server?.stop()
        if running { link.stop() }
    }

    // MARK: Drawing

    private func receive(_ event: [String: Any]) {
        heardFromClaude = true
        sessions.apply(event)
        tick()
    }

    private func tick() {
        let now = Date()
        if now.timeIntervalSince(lastSample) >= 1 {
            lastSample = now
            sampler.sample(at: now)
            sessions.expire(at: now)
        }
        let claude = showClaude ? sessions.scene(at: now) : nil
        let new: Frame
        var interval = 0.08
        if let claude {
            new = ClaudeFace.draw(claude, now: now)
        } else {
            let chosen: Style = switch style {
            case .clock: .clock
            case .system: .system
            case .rotate: Int(now.timeIntervalSinceReferenceDate / 15) % 2 == 0 ? .clock : .system
            }
            let scene = Scene(now: now, system: sampler.stats, clock: clock, look: look, metrics: metrics)
            interval = chosen.interval(scene)
            new = chosen.draw(scene)
        }
        if new != screen.frame { screen.frame = new }
        link.show(new)
        timer?.invalidate()
        let next = Timer(timeInterval: dark ? 0.5 : interval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    // MARK: Power

    private var dark: Bool { paused || locked || asleep }

    private func updatePower(wait: Double = 0) { link.setPowered(!dark, wait: wait) }

    private func observeSleep() {
        let workspace = NSWorkspace.shared.notificationCenter, distributed = DistributedNotificationCenter.default()
        func on(_ center: NotificationCenter, _ name: Notification.Name, _ body: @escaping @MainActor (AppModel) -> Void) {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { body(self) } }
            }
        }
        on(workspace, NSWorkspace.willSleepNotification) { $0.asleep = true; $0.updatePower(wait: 1) }
        on(workspace, NSWorkspace.didWakeNotification) { $0.asleep = false; $0.updatePower(); $0.link.retry() }
        on(workspace, NSWorkspace.screensDidSleepNotification) { $0.asleep = true; $0.updatePower() }
        on(workspace, NSWorkspace.screensDidWakeNotification) { $0.asleep = false; $0.updatePower() }
        on(distributed, .init("com.apple.screenIsLocked")) { $0.locked = true; $0.updatePower() }
        on(distributed, .init("com.apple.screenIsUnlocked")) { $0.locked = false; $0.updatePower() }
    }

    // MARK: Actions

    /// At least one metric always stays chosen.
    func setMetric(_ metric: Metric, _ on: Bool) {
        let new = Metric.allCases.filter { $0 == metric ? on : metrics.contains($0) }
        if !new.isEmpty { metrics = new }
    }

    var connected: Bool { if case .connected = status { true } else { false } }
    func setConnected(_ on: Bool) { link.setEnabled(on) }
    func usePort(_ path: String) { link.usePort(path) }
    func retry() { link.retry() }

    func setHooks(_ install: Bool) {
        do {
            let backup = install ? try hooks.install() : try hooks.remove()
            notice = backup.map { String(localized: "Previous settings saved as \($0.lastPathComponent)") }
        } catch ClaudeHooks.Failure.unreadable {
            notice = String(localized: "Nothing was changed: the settings file is not plain JSON.")
        } catch ClaudeHooks.Failure.changedMeanwhile {
            notice = String(localized: "Nothing was changed: the settings file was being edited. Try again.")
        } catch {
            notice = error.localizedDescription
        }
        hooksInstalled = hooks.isInstalled
    }

    func setLaunchAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { notice = error.localizedDescription }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    var icon: String {
        if paused { return "moon.zzz" }
        return switch status {
        case .connected(let info): info.displayFound ? "eyes" : "exclamationmark.triangle"
        case .failed, .choosePort: "exclamationmark.triangle"
        case .off, .searching, .starting: "eye.slash"
        }
    }

    /// What is going on, and the one thing to do about it.
    var statusText: (title: String, advice: String?) {
        switch status {
        case .off: (String(localized: "Disconnected"), String(localized: "Other programs can use the device now."))
        case .searching: (String(localized: "No device"), String(localized: "Plug in the Nano, and allow the accessory if macOS asks."))
        case .starting: (String(localized: "Starting…"), nil)
        case .connected(let info) where !info.displayFound:
            (String(localized: "Display not found"), String(localized: "The Nano works. Check the four wires to the display."))
        case .connected: (paused ? String(localized: "Paused") : String(localized: "Connected"), nil)
        case .choosePort: (String(localized: "Several devices found"), String(localized: "Choose the one with the display."))
        case .failed(.stuck): (String(localized: "The USB chip is stuck"), String(localized: "Unplug the Nano, wait 5 seconds, and plug it back in."))
        case .failed(.busy): (String(localized: "Another program is using the device"), String(localized: "Close the serial monitor or dashboard that has it open."))
        case .failed(.noReply): (String(localized: "The device does not answer"), String(localized: "Install the Glancelet firmware on the Nano."))
        case .failed(.disconnected): (String(localized: "Connection lost"), String(localized: "Reconnecting…"))
        }
    }
}
