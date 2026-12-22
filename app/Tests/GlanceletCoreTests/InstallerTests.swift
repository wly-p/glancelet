import Foundation
import Testing
@testable import GlanceletCore

/// Answers like the bootloader of a Nano, and only at its own speed right after a restart.
private final class FakeBootloader: ProgrammerPort {
    let speed: UInt
    var chip: [UInt8] = [0x1E, 0x95, 0x0F]
    var flash = [UInt8](repeating: 0x55, count: 32 * 1024)
    var failsAfter = Int.max, wearsOutAt: Int?
    private(set) var restarts = 0, pagesWritten = 0
    private var baud: UInt = 0, ready = true, listening = false, address = 0, input: [UInt8] = [], out: [UInt8] = []

    init(speed: UInt) { self.speed = speed }

    func setBaud(_ baud: UInt) { self.baud = baud }
    func setReady(_ on: Bool) {
        if on, !ready { restarts += 1; listening = true; input = []; out = Array("noise".utf8) }
        ready = on
    }
    func close() {}
    func read(timeout: Double) -> [UInt8] { defer { out = [] }; return out }

    func write(_ data: [UInt8]) {
        guard listening, baud == speed, pagesWritten < failsAfter else { return }
        input += data
        while let command = input.first {
            let n: Int
            switch command {
            case 0x55: n = 4
            case 0x64: guard input.count >= 4 else { return }; n = 5 + Int(input[1]) << 8 + Int(input[2])
            case 0x74: n = 5
            default: n = 2
            }
            guard input.count >= n else { return }
            let packet = Array(input[..<n])
            input.removeFirst(n)
            #expect(packet.last == 0x20)
            var reply: [UInt8] = []
            switch command {
            case 0x55: address = (Int(packet[1]) | Int(packet[2]) << 8) * 2
            case 0x64:
                for (i, byte) in packet[4..<n - 1].enumerated() { flash[address + i] = byte }
                if let bad = wearsOutAt { flash[bad] = 0 }
                pagesWritten += 1
            case 0x74: reply = Array(flash[address..<address + Int(packet[1]) << 8 + Int(packet[2])])
            case 0x75: reply = chip
            case 0x51: listening = false
            default: break
            }
            out += [0x14] + reply + [0x10]
        }
    }
}

@Suite struct InstallerTests {
    private static let bundled = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../Resources/Firmware/nano-328p.hex")

    private func install(on board: FakeBootloader) throws -> (FirmwareImage, [Double]) {
        let image = try FirmwareImage(contentsOf: Self.bundled)
        var steps: [Double] = []
        try FirmwareInstaller(port: board, pace: 0.02).run(image) { steps.append($0) }
        return (image, steps)
    }

    @Test(arguments: FirmwareInstaller.speeds) func installsThroughEitherBootloader(speed: UInt) throws {
        let board = FakeBootloader(speed: speed)
        let (image, steps) = try install(on: board)
        #expect(Array(board.flash[..<image.bytes.count]) == image.bytes)
        #expect(board.flash[(30 * 1024)...].allSatisfy { $0 == 0x55 })  // the bootloader itself
        #expect(steps.first == 0 && steps.last == 1 && steps == steps.sorted())
    }

    @Test func reportsWhatWentWrong() {
        let silent = FakeBootloader(speed: 9600), other = FakeBootloader(speed: 115_200), dying = FakeBootloader(speed: 115_200), worn = FakeBootloader(speed: 115_200)
        other.chip = [0x1E, 0x98, 0x01]
        dying.failsAfter = 5
        worn.wearsOutAt = 300
        #expect(throws: InstallError.noBootloader) { _ = try install(on: silent) }
        #expect(silent.restarts == 4)
        #expect(throws: InstallError.wrongChip([0x1E, 0x98, 0x01])) { _ = try install(on: other) }
        #expect(other.pagesWritten == 0)
        #expect(throws: InstallError.interrupted) { _ = try install(on: dying) }
        #expect(throws: InstallError.verifyFailed) { _ = try install(on: worn) }
    }

    @Test func bundledFirmwareMatchesTheApp() throws {
        let image = try FirmwareImage(contentsOf: Self.bundled)
        #expect(String(decoding: image.bytes, as: UTF8.self).contains("GLANCELET fw=\(FirmwareImage.currentVersion) "))
    }

    @Test func rejectsDamagedFiles() throws {
        let good = ":0400000001020304F2\n:00000001FF\n"
        #expect(try FirmwareImage(hex: good).bytes == [1, 2, 3, 4])
        for bad in ["", "hello", ":0400000001020304F3\n:00000001FF\n", ":0400000001020304F2\n", ":04000000010203F6\n:00000001FF\n", ":0178000000" + "87\n:00000001FF\n"] {
            #expect(throws: InstallError.badImage) { _ = try FirmwareImage(hex: bad) }
        }
    }
}
