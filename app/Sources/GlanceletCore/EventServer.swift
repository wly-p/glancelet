import Darwin
import Foundation

/// Receives Claude Code hook events on a Unix socket that only this user can open.
public final class EventServer: @unchecked Sendable {
    public enum Failure: Error { case alreadyRunning, system(String) }

    public static var defaultPath: String {
        NSHomeDirectory() + "/Library/Application Support/Glancelet/events.sock"
    }

    private let path: String
    private let fd: Int32
    private let queue = DispatchQueue(label: "Glancelet events")
    private let source: DispatchSourceRead
    private static let limit = 32 << 20

    /// Calls `handler` on a background queue, one event at a time, in arrival order.
    public init(path: String = EventServer.defaultPath, handler: @escaping @Sendable ([String: Any]) -> Void) throws {
        self.path = path
        let folder = (path as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if let probe = Self.socket(path, connect: true) { close(probe); throw Failure.alreadyRunning }
        unlink(path)  // left behind by a crash
        guard let fd = Self.socket(path, connect: false) else { throw Failure.system(String(cString: strerror(errno))) }
        chmod(path, 0o600)
        guard listen(fd, 64) == 0 else { close(fd); throw Failure.system(String(cString: strerror(errno))) }
        self.fd = fd
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler {
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            defer { close(client) }
            if let event = Self.receive(client) { handler(event) }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
    }

    public func stop() {
        guard !source.isCancelled else { return }
        unlink(path)
        source.cancel()
    }

    private static func receive(_ client: Int32) -> [String: Any]? {
        var timeout = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var data = Data(), buffer = [UInt8](repeating: 0, count: 65536)
        while data.count < limit {
            let n = read(client, &buffer, buffer.count)
            if n < 0, errno == EINTR { continue }
            if n <= 0 { break }
            data.append(contentsOf: buffer[..<n])
        }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func socket(_ path: String, connect: Bool) -> Int32? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8), room = MemoryLayout.size(ofValue: address.sun_path)
        guard bytes.count < room else { errno = ENAMETOOLONG; return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                let size = socklen_t(MemoryLayout<sockaddr_un>.size)
                return connect ? Darwin.connect(fd, $0, size) : bind(fd, $0, size)
            }
        }
        guard result == 0 else { let e = errno; close(fd); errno = e; return nil }
        return fd
    }
}
