import Foundation
@testable import GlanceletCore

/// Behaves like the firmware: 512-byte buffer, CRC checks, acks, power state.
final class FakeNano: Transport, @unchecked Sendable {
    private let lock = NSLock()
    private var out: [UInt8]
    private var input: [UInt8] = []
    private var pagesOK: UInt8 = 0
    private var _screen = Frame()
    private var _powered = true
    private var _dataPackets = 0
    private var _corrupt = 0
    private var _dead = false
    private var _closed = false
    private var _overrun = false

    static let boot = "GLANCELET fw=1 board=nano-328p oled=128x64 yellow=16 caps=power,contrast\nBUS sda=1 scl=1 oled=OK\nREADY\n"

    init(boot: String = FakeNano.boot) { out = Array(boot.utf8) }

    var screen: Frame { lock.withLock { _screen } }
    var powered: Bool { lock.withLock { _powered } }
    var dataPackets: Int { lock.withLock { _dataPackets } }
    var closed: Bool { lock.withLock { _closed } }
    var overrun: Bool { lock.withLock { _overrun } }
    func corruptNext(_ writes: Int) { lock.withLock { _corrupt = writes } }
    func unplug() { lock.withLock { _dead = true } }
    func restart() { lock.withLock { _screen = Frame(); _powered = true; input = []; pagesOK = 0; out += Array(Self.boot.utf8) } }

    func close() { lock.withLock { _closed = true } }

    func read(timeout: Double) throws -> [UInt8] {
        let data = try lock.withLock { () -> [UInt8] in
            if _dead { throw LinkError.disconnected("device removed") }
            defer { out = [] }
            return out
        }
        if data.isEmpty { Thread.sleep(forTimeInterval: min(timeout, 0.005)) }
        return data
    }

    func write(_ data: [UInt8]) throws {
        try lock.withLock {
            if _dead { throw LinkError.disconnected("device removed") }
            if data.count > 512 { _overrun = true }
            var data = data
            if _corrupt > 0 { _corrupt -= 1; data[data.count / 2] ^= 0x10 }
            input += data
            parse()
        }
    }

    private func parse() {
        while let start = input.indices.first(where: { input[$0] == 0xA5 && $0 + 1 < input.count && input[$0 + 1] == 0x5A }) {
            input.removeFirst(start)
            guard input.count >= 7 else { return }
            let n = Int(input[5]) * 8
            guard n <= 128 else { input.removeFirst(2); continue }
            guard input.count >= 7 + n else { return }
            let body = Array(input[2..<6 + n]), crc = input[6 + n]
            input.removeFirst(7 + n)
            guard Wire.crc8(body) == crc else { continue }
            switch body[0] {
            case UInt8(ascii: "D"):
                for (i, byte) in body[4...].enumerated() {
                    for bit in 0..<8 { _screen[Int(body[2]) * 8 + i, Int(body[1]) * 8 + bit] = byte >> bit & 1 == 1 }
                }
                pagesOK |= 1 << body[1]
                _dataPackets += 1
            case UInt8(ascii: "P"): _powered = body[1] == 1
            case UInt8(ascii: "F"):
                out += [0xA6, body[1], pagesOK, Wire.crc8([body[1], pagesOK])]
                pagesOK = 0
            default: break
            }
        }
    }
}
