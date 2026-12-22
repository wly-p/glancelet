/// JSON that keeps key order and the exact text of strings and numbers, so that editing
/// someone's settings file changes nothing except what was meant to change.
indirect enum OrderedJSON: Equatable {
    case object([(key: String, value: OrderedJSON)])   // keys are raw, without quotes
    case array([OrderedJSON])
    case raw(String)

    struct SyntaxError: Error {}

    static func == (a: Self, b: Self) -> Bool {
        switch (a, b) {
        case let (.object(x), .object(y)): x.count == y.count && zip(x, y).allSatisfy { $0.key == $1.key && $0.value == $1.value }
        case let (.array(x), .array(y)): x == y
        case let (.raw(x), .raw(y)): x == y
        default: false
        }
    }

    static func string(_ s: String) -> Self {
        .raw("\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"")
    }

    subscript(key: String) -> OrderedJSON? {
        get { if case let .object(o) = self { o.first { $0.key == key }?.value } else { nil } }
        set {
            guard case var .object(o) = self else { return }
            let i = o.firstIndex { $0.key == key }
            if let i, let newValue { o[i].value = newValue } else if let i { o.remove(at: i) } else if let newValue { o.append((key, newValue)) }
            self = .object(o)
        }
    }

    var items: [OrderedJSON]? { if case let .array(a) = self { a } else { nil } }

    init(parsing text: String) throws {
        var p = Parser(s: Array(text.utf8))
        self = try p.value()
        p.space()
        guard p.i == p.s.count else { throw SyntaxError() }
    }

    func text(indent: String = "") -> String {
        let inner = indent + "  "
        switch self {
        case let .raw(s): return s
        case let .array(a):
            return a.isEmpty ? "[]" : "[\n" + a.map { inner + $0.text(indent: inner) }.joined(separator: ",\n") + "\n\(indent)]"
        case let .object(o):
            return o.isEmpty ? "{}" : "{\n" + o.map { "\(inner)\"\($0.key)\": \($0.value.text(indent: inner))" }.joined(separator: ",\n") + "\n\(indent)}"
        }
    }

    private struct Parser {
        let s: [UInt8]
        var i = 0

        mutating func space() { while i < s.count, [32, 9, 10, 13].contains(s[i]) { i += 1 } }

        mutating func take(_ c: Character) -> Bool {
            space()
            guard i < s.count, s[i] == c.asciiValue else { return false }
            i += 1
            return true
        }

        mutating func string() throws -> String {
            guard take("\"") else { throw SyntaxError() }
            let start = i
            while i < s.count, s[i] != 0x22 { i += s[i] == 0x5C ? 2 : 1 }
            guard i < s.count else { throw SyntaxError() }
            defer { i += 1 }
            return String(decoding: s[start..<i], as: UTF8.self)
        }

        mutating func value() throws -> OrderedJSON {
            space()
            guard i < s.count else { throw SyntaxError() }
            switch s[i] {
            case UInt8(ascii: "{"):
                i += 1
                var o: [(key: String, value: OrderedJSON)] = []
                if take("}") { return .object(o) }
                repeat {
                    let k = try string()
                    guard take(":") else { throw SyntaxError() }
                    o.append((k, try value()))
                } while take(",")
                guard take("}") else { throw SyntaxError() }
                return .object(o)
            case UInt8(ascii: "["):
                i += 1
                var a: [OrderedJSON] = []
                if take("]") { return .array(a) }
                repeat { a.append(try value()) } while take(",")
                guard take("]") else { throw SyntaxError() }
                return .array(a)
            case UInt8(ascii: "\""): return .raw("\"\(try string())\"")
            default:
                let start = i
                while i < s.count, !",]} \n\r\t".utf8.contains(s[i]) { i += 1 }
                guard i > start else { throw SyntaxError() }
                return .raw(String(decoding: s[start..<i], as: UTF8.self))
            }
        }
    }
}
