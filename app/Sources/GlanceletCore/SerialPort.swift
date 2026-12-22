import Darwin
import Foundation

public enum LinkError: Error, Equatable {
    case busy            // another program holds the port
    case stuck           // the USB serial chip rejects every setting until it is replugged
    case noReply         // nothing that speaks our protocol
    case disconnected(String)
}

/// Byte stream to a device. Tests substitute a simulated Nano.
protocol Transport: AnyObject {
    func write(_ data: [UInt8]) throws
    /// Returns what arrives within `timeout` seconds, possibly nothing.
    func read(timeout: Double) throws -> [UInt8]
    func close()
}

final class SerialPort: ProgrammerPort {
    private var fd: Int32

    init(path: String, baud: UInt = 500_000) throws {
        fd = open(path, O_RDWR | O_NOCTTY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw errno == EBUSY ? LinkError.busy : LinkError.disconnected(Self.reason()) }
        do {
            guard flock(fd, LOCK_EX | LOCK_NB) == 0, ioctl(fd, TIOCEXCL) == 0 else { throw LinkError.busy }
            var tio = termios()
            guard tcgetattr(fd, &tio) == 0 else { throw LinkError.disconnected(Self.reason()) }
            cfmakeraw(&tio)
            tio.c_cflag |= tcflag_t(CLOCAL | CREAD)
            cfsetspeed(&tio, speed_t(B9600))
            guard tcsetattr(fd, TCSANOW, &tio) == 0 else {
                throw errno == EINVAL ? LinkError.stuck : LinkError.disconnected(Self.reason())
            }
            try setBaud(baud)
            var latency: UInt = 1000  // microseconds; IOSSDATALAT, optional
            _ = ioctl(fd, 0x8008_5400, &latency)
        } catch {
            close()
            throw error
        }
    }

    deinit { close() }

    func setBaud(_ baud: UInt) throws {
        var speed = speed_t(baud)
        guard ioctl(fd, 0x8008_5402, &speed) == 0 else {  // IOSSIOSPEED
            throw errno == EINVAL ? LinkError.stuck : LinkError.disconnected(Self.reason())
        }
    }

    func setReady(_ on: Bool) throws {
        var lines = TIOCM_DTR | TIOCM_RTS
        guard ioctl(fd, on ? 0x8004_746C : 0x8004_746B, &lines) == 0 else {  // TIOCMBIS, TIOCMBIC
            throw LinkError.disconnected(Self.reason())
        }
    }

    func close() {
        guard fd >= 0 else { return }
        tcflush(fd, TCIOFLUSH)  // closing would otherwise wait for unsent bytes
        Darwin.close(fd)
        fd = -1
    }

    func write(_ data: [UInt8]) throws {
        var sent = 0
        let deadline = Date().addingTimeInterval(2)
        while sent < data.count {
            let n = data[sent...].withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
            if n > 0 { sent += n; continue }
            guard n == 0 || errno == EAGAIN || errno == EINTR else { throw LinkError.disconnected(Self.reason()) }
            guard Date() < deadline else { throw LinkError.disconnected("write timed out") }
            try wait(for: POLLOUT, timeout: 0.1)
        }
    }

    func read(timeout: Double) throws -> [UInt8] {
        guard try wait(for: POLLIN, timeout: timeout) else { return [] }
        var buffer = [UInt8](repeating: 0, count: 256)
        let n = Darwin.read(fd, &buffer, buffer.count)
        if n > 0 { return Array(buffer[..<n]) }
        if n < 0, errno == EAGAIN || errno == EINTR { return [] }
        throw LinkError.disconnected(n == 0 ? "device removed" : Self.reason())
    }

    @discardableResult
    private func wait(for events: Int32, timeout: Double) throws -> Bool {
        var p = pollfd(fd: fd, events: Int16(events), revents: 0)
        let ready = poll(&p, 1, Int32(max(0, timeout) * 1000))
        if ready > 0, p.revents & Int16(events) == 0 { throw LinkError.disconnected("device removed") }
        return ready > 0
    }

    private static func reason() -> String { String(cString: strerror(errno)) }
}
