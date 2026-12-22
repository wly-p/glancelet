/// A 1-bit image in the display's own layout: pages of 8 rows, one byte per column,
/// least significant bit at the top.
public struct Frame: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public private(set) var bytes: [UInt8]

    public init(width: Int = 128, height: Int = 64) {
        self.width = width
        self.height = height
        bytes = [UInt8](repeating: 0, count: width * height / 8)
    }

    public var pages: Int { height / 8 }
    public var tiles: Int { width / 8 }
    public var litPixels: Int { bytes.reduce(0) { $0 + $1.nonzeroBitCount } }

    public subscript(x: Int, y: Int) -> Bool {
        get {
            guard x >= 0, y >= 0, x < width, y < height else { return false }
            return bytes[y / 8 * width + x] >> (y % 8) & 1 == 1
        }
        set {
            guard x >= 0, y >= 0, x < width, y < height else { return }
            let bit = UInt8(1) << (y % 8)
            if newValue { bytes[y / 8 * width + x] |= bit } else { bytes[y / 8 * width + x] &= ~bit }
        }
    }

    func tile(page: Int, _ tile: Int) -> ArraySlice<UInt8> {
        let start = page * width + tile * 8
        return bytes[start..<start + 8]
    }
}
