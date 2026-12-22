/// Serial protocol. See docs/protocol.md.
enum Wire {
    static func crc8(_ data: some Sequence<UInt8>) -> UInt8 {
        data.reduce(0) { crc, byte in
            (0..<8).reduce(crc ^ byte) { c, _ in c & 0x80 != 0 ? c << 1 ^ 0x07 : c << 1 }
        }
    }

    static func packet(_ type: Character, _ a: UInt8, _ b: UInt8 = 0, _ n: UInt8 = 0, _ data: [UInt8] = []) -> [UInt8] {
        let body = [type.asciiValue!, a, b, n] + data
        return [0xA5, 0x5A] + body + [crc8(body)]
    }

    /// A horizontal run of changed tiles on one page.
    struct Run: Equatable {
        let page: Int
        let first: Int
        let count: Int

        func packet(from frame: Frame) -> [UInt8] {
            let start = page * frame.width + first * 8
            return Wire.packet("D", UInt8(page), UInt8(first), UInt8(count), Array(frame.bytes[start..<start + count * 8]))
        }
    }

    /// Runs needed to turn `shown` into `frame`. Pages in `unknown` are sent whole.
    static func runs(from shown: Frame, to frame: Frame, unknown: Set<Int>) -> [Run] {
        (0..<frame.pages).compactMap { page in
            if unknown.contains(page) { return Run(page: page, first: 0, count: frame.tiles) }
            let changed = (0..<frame.tiles).filter { shown.tile(page: page, $0) != frame.tile(page: page, $0) }
            guard let first = changed.first, let last = changed.last else { return nil }
            return Run(page: page, first: first, count: last - first + 1)
        }
    }

    /// Finds the ack for `sequence` in `buffer`; returns the bitmask of written pages.
    static func ack(in buffer: [UInt8], sequence: UInt8) -> UInt8? {
        guard buffer.count >= 4 else { return nil }
        for i in 0...(buffer.count - 4) where buffer[i] == 0xA6 && buffer[i + 1] == sequence {
            if buffer[i + 3] == crc8(buffer[(i + 1)...(i + 2)]) { return buffer[i + 2] }
        }
        return nil
    }
}

/// What the device reports about itself at boot.
public struct DeviceInfo: Equatable, Sendable {
    /// 0 for firmware from before devices described themselves.
    public var firmware = 0
    public var board = "unknown"
    public var width = 128
    public var height = 64
    public var capabilities: Set<String> = []
    public var displayFound = true

    public init() {}

    init(boot: String) {
        displayFound = !boot.contains("oled=FAIL")
        guard let line = boot.split(whereSeparator: \.isNewline).last(where: { $0.contains("GLANCELET ") }) else { return }
        for field in line.split(separator: " ") {
            let pair = field.split(separator: "=", maxSplits: 1).map(String.init)
            guard pair.count == 2 else { continue }
            switch pair[0] {
            case "fw": firmware = Int(pair[1]) ?? 0
            case "board": board = pair[1]
            case "oled":
                let size = pair[1].split(separator: "x").compactMap { Int($0) }
                if size.count == 2 { (width, height) = (size[0], size[1]) }
            case "caps": capabilities = Set(pair[1].split(separator: ",").map(String.init))
            default: break
            }
        }
    }
}
