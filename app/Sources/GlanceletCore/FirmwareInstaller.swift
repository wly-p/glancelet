import Foundation

public enum InstallError: Error, Equatable {
    case badImage
    case noBootloader          // nothing answered at either speed
    case wrongChip([UInt8])
    case verifyFailed
    case interrupted           // stopped answering halfway; the bootloader is untouched, so trying again works
}

/// What the bootloader needs besides reading and writing.
protocol ProgrammerPort: Transport {
    func setBaud(_ baud: UInt) throws
    /// The Nano restarts when this goes from off to on.
    func setReady(_ on: Bool) throws
}

/// Machine code for the ATmega328P, read from an Intel HEX file.
public struct FirmwareImage: Sendable {
    /// The version the app was built to go with.
    public static let currentVersion = 1
    /// The older of the two Nano bootloaders occupies the last 2 KB.
    static let room = 30 * 1024

    public let bytes: [UInt8]

    public init(hex: String) throws {
        var data: [Int: UInt8] = [:], base = 0, ended = false
        for line in hex.split(whereSeparator: \.isNewline) {
            guard !ended, line.first == ":", line.count >= 11, line.count % 2 == 1 else { throw InstallError.badImage }
            let digits = Array(line.dropFirst().utf8)
            let record = try stride(from: 0, to: digits.count, by: 2).map { i -> UInt8 in
                guard let byte = UInt8(String(decoding: digits[i...i + 1], as: UTF8.self), radix: 16) else { throw InstallError.badImage }
                return byte
            }
            let count = Int(record[0]), address = Int(record[1]) << 8 | Int(record[2])
            guard record.count == count + 5, record.reduce(0, &+) == 0 else { throw InstallError.badImage }
            let body = record[4..<4 + count]
            switch record[3] {
            case 0: for (i, byte) in body.enumerated() { data[base + address + i] = byte }
            case 1: ended = true
            case 2 where count == 2: base = (Int(record[4]) << 8 | Int(record[5])) << 4
            case 4 where count == 2: base = (Int(record[4]) << 8 | Int(record[5])) << 16
            case 3, 5: break  // start address, meaningless here
            default: throw InstallError.badImage
            }
        }
        guard ended, let last = data.keys.max(), last < Self.room else { throw InstallError.badImage }
        bytes = (0...last).map { data[$0] ?? 0xFF }
    }

    public init(contentsOf url: URL) throws { try self.init(hex: String(contentsOf: url, encoding: .utf8)) }
}

/// Writes firmware through the bootloader every Nano comes with, which speaks STK500 version 1.
public struct FirmwareInstaller {
    /// New bootloaders first. An old one, nominally at 57600, really runs at 16 MHz / 272.
    static let speeds: [UInt] = [115_200, 58_824]
    static let signature: [UInt8] = [0x1E, 0x95, 0x0F]
    private static let page = 128
    private static let end: UInt8 = 0x20, inSync: UInt8 = 0x14, ok: UInt8 = 0x10

    private let port: ProgrammerPort
    private let pace: Double  // tests hurry

    init(port: ProgrammerPort, pace: Double = 1) {
        self.port = port
        self.pace = pace
    }

    /// Replaces the program on the board. Blocks for some seconds; `progress` goes from 0 to 1.
    /// The port must be free.
    public static func install(_ image: FirmwareImage, port path: String, progress: (Double) -> Void) throws {
        let port = try SerialPort(path: path, baud: speeds[0])
        defer { port.close() }
        try FirmwareInstaller(port: port).run(image, progress: progress)
    }

    func run(_ image: FirmwareImage, progress: (Double) -> Void) throws {
        progress(0)
        // One open port for everything: some USB chips lock up when it is reopened quickly.
        guard try (Self.speeds + Self.speeds).contains(where: { try connect(at: $0) }) else { throw InstallError.noBootloader }
        let chip = try command([0x75], reply: 3)
        guard chip == Self.signature else { throw InstallError.wrongChip(chip) }
        _ = try command([0x50])

        let pages = stride(from: 0, to: image.bytes.count, by: Self.page).map { start -> (Int, [UInt8]) in
            let data = Array(image.bytes[start..<min(start + Self.page, image.bytes.count)])
            return (start, data + [UInt8](repeating: 0xFF, count: Self.page - data.count))
        }
        let size = [UInt8(Self.page >> 8), UInt8(Self.page & 255), UInt8(ascii: "F")]
        for (i, (address, data)) in pages.enumerated() {
            try move(to: address)
            _ = try command([0x64] + size + data)
            progress(Double(i + 1) / Double(pages.count) * 0.6)
        }
        for (i, (address, data)) in pages.enumerated() {
            try move(to: address)
            guard try command([0x74] + size, reply: Self.page) == data else { throw InstallError.verifyFailed }
            progress(0.6 + Double(i + 1) / Double(pages.count) * 0.4)
        }
        _ = try? command([0x51])  // some bootloaders restart before answering
    }

    /// Restarts the board and looks for its bootloader, which listens for about a second.
    private func connect(at baud: UInt) throws -> Bool {
        try port.setBaud(baud)
        try port.setReady(false)
        Thread.sleep(forTimeInterval: 0.25 * pace)
        try port.setReady(true)
        Thread.sleep(forTimeInterval: 0.1 * pace)
        try drain()
        for _ in 0..<6 {
            try port.write([0x30, Self.end])
            if try receive(2, within: 0.15 * pace) == [Self.inSync, Self.ok] {
                try drain()  // late answers to earlier attempts
                return true
            }
        }
        return false
    }

    private func move(to address: Int) throws {
        let word = address / 2
        _ = try command([0x55, UInt8(word & 255), UInt8(word >> 8)])
    }

    private func command(_ bytes: [UInt8], reply: Int = 0) throws -> [UInt8] {
        try port.write(bytes + [Self.end])
        let answer = try receive(reply + 2, within: 2 * pace)
        guard answer.count == reply + 2, answer.first == Self.inSync, answer.last == Self.ok else { throw InstallError.interrupted }
        return Array(answer[1..<reply + 1])
    }

    private func receive(_ count: Int, within seconds: Double) throws -> [UInt8] {
        var bytes: [UInt8] = []
        let deadline = Date().addingTimeInterval(seconds)
        while bytes.count < count, Date() < deadline { bytes += try port.read(timeout: 0.02) }
        return bytes
    }

    private func drain() throws { while try !port.read(timeout: 0.03 * pace).isEmpty {} }
}
