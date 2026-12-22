import AppKit

/// The ways to show the time.
public enum ClockLook: String, CaseIterable, Sendable {
    case numbers, flip, eyes, sky

    static let flipTime = 0.8

    public func draw(_ now: Date) -> Frame {
        let frame = switch self {
        case .numbers: Self.numbers(now)
        case .flip: Self.flip(now)
        case .eyes: Self.eyes(now)
        case .sky: Self.sky(now)
        }
        return frame.drifting(at: now)
    }

    /// Seconds until the picture is worth drawing again.
    public func interval(at now: Date) -> TimeInterval {
        switch self {
        case .numbers, .sky: return 0.5
        case .eyes: return 0.1
        case .flip:
            let second = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60)
            return second < Self.flipTime ? 0.06 : min(0.5, 60.01 - second)
        }
    }

    // MARK: Text

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }

    private static let day = formatter("EEE d MMM"), time = formatter("HH:mm")

    private static func parts(_ date: Date) -> [String] { time.string(from: date).split(separator: ":").map(String.init) }

    private static func header(_ c: inout Canvas, _ text: String) {
        c.text(text, x: 64, baseline: 12, font: Fonts.label, align: .center)
    }

    // MARK: Looks

    private static func numbers(_ now: Date) -> Frame {
        var c = Canvas()
        header(&c, day.string(from: now))
        c.text(time.string(from: now), x: 64, baseline: 54, font: Fonts.rounded(45, .semibold), align: .center)
        c.fill(4, 61, Calendar.current.component(.second, from: now) * 120 / 59, 2)
        return c.frame
    }

    private static func flip(_ now: Date) -> Frame {
        var c = Canvas()
        header(&c, day.string(from: now))
        let second = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60)
        let new = parts(now), old = parts(now.addingTimeInterval(-60))
        for (i, x) in [2, 66].enumerated() {
            let after = card(new[i], x)
            guard second < flipTime, new[i] != old[i] else { c.copy(after, columns: x..<x + 60) { $0 }; continue }
            // The old top half folds down to the hinge, then the new bottom half folds out.
            let before = card(old[i], x), p = second / flipTime * 2
            c.copy(after, columns: x..<x + 60, rows: 16..<40) { $0 }
            c.copy(before, columns: x..<x + 60, rows: 40..<64) { $0 }
            if p < 1 {
                let h = max(1, 23 * (1 - p))
                c.copy(before, columns: x..<x + 60, rows: 40 - Int(h)..<40) { 40 - Int(Double(40 - $0) * 23 / h) }
            } else {
                let h = max(1, 23 * (p - 1))
                c.copy(after, columns: x..<x + 60, rows: 40..<40 + Int(h)) { 40 + Int(Double($0 - 40) * 23 / h) }
            }
            c.fill(x, 39, 60, 1, false)
        }
        return c.frame
    }

    private static func card(_ text: String, _ x: Int) -> Frame {
        var c = Canvas()
        c.roundedRect(CGRect(x: x, y: 17, width: 60, height: 46), radius: 7)
        c.text(text, x: CGFloat(x + 30), baseline: 55, font: Fonts.rounded(43, .bold), align: .center, on: false)
        c.fill(x, 39, 60, 1, false)
        return c.frame
    }

    private static func eyes(_ now: Date) -> Frame {
        var c = Canvas()
        header(&c, day.string(from: now))
        let blink = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 7) < 0.2
        for (x, text) in zip([CGFloat(6), 68], parts(now)) {
            if blink { c.roundedRect(CGRect(x: x, y: 34, width: 54, height: 5), radius: 2.5); continue }
            c.roundedRect(CGRect(x: x, y: 18, width: 54, height: 36), radius: 14)
            c.text(text, x: x + 27, baseline: 47, font: Fonts.rounded(31, .bold), align: .center, on: false)
        }
        c.draw { g in
            g.setLineWidth(3)
            g.addArc(center: CGPoint(x: 64, y: 50), radius: 11, startAngle: 0.25 * .pi, endAngle: 0.75 * .pi, clockwise: false)
            g.strokePath()
        }
        return c.frame
    }

    /// The sun crosses from 6 to 18 and the moon from 18 to 6, whatever the season.
    private static func sky(_ now: Date) -> Frame {
        var c = Canvas()
        header(&c, time.string(from: now))
        let clock = Calendar.current.dateComponents([.hour, .minute], from: now)
        let hours = Double(clock.hour ?? 0) + Double(clock.minute ?? 0) / 60, isDay = (6..<18).contains(hours)
        let p = (hours + (isDay ? -6 : hours < 6 ? 6 : -18)) / 12
        let x = 14 + p * 100, y = 47 - 19 * sin(p * .pi)
        if isDay {
            c.draw { g in
                g.fillEllipse(in: CGRect(x: x - 7, y: y - 7, width: 14, height: 14))
                g.setLineWidth(2)
                for i in 0..<8 {
                    let a = Double(i) * .pi / 4
                    g.move(to: CGPoint(x: x + 10 * cos(a), y: y + 10 * sin(a)))
                    g.addLine(to: CGPoint(x: x + 12 * cos(a), y: y + 12 * sin(a)))
                }
                g.strokePath()
            }
        } else {
            let t = Int(now.timeIntervalSinceReferenceDate)
            for (i, star) in [(14, 24), (34, 19), (52, 36), (70, 21), (88, 32), (104, 19), (116, 38)].enumerated() {
                let (sx, sy) = star, bright = (t + i * 3) % 7 < 2
                c.fill(sx, sy, 1, 1)
                if bright { c.fill(sx - 1, sy, 3, 1); c.fill(sx, sy - 1, 1, 3) }
            }
            c.draw(false) { $0.fillEllipse(in: CGRect(x: x - 11, y: y - 11, width: 22, height: 22)) }  // no stars across the moon
            var moon = Canvas()
            moon.draw { $0.fillEllipse(in: CGRect(x: x - 8, y: y - 8, width: 16, height: 16)) }
            moon.draw(false) { $0.fillEllipse(in: CGRect(x: x - 3, y: y - 11, width: 15, height: 15)) }
            c.merge(moon.frame)
        }
        c.draw { g in
            let ridge = [(0, 56), (24, 47), (46, 57), (78, 44), (106, 57), (128, 50)]
            g.move(to: CGPoint(x: 0, y: 64))
            for (rx, ry) in ridge { g.addLine(to: CGPoint(x: rx, y: ry)) }
            g.addLine(to: CGPoint(x: 128, y: 64))
            g.fillPath()
        }
        return c.frame
    }
}

private extension Canvas {
    /// Replaces an area with rows taken from another frame.
    mutating func copy(_ other: Frame, columns: Range<Int>, rows: Range<Int> = 16..<64, from source: (Int) -> Int) {
        for y in rows { for x in columns { fill(x, y, 1, 1, other[x, source(y)]) } }
    }

    mutating func merge(_ other: Frame) {
        for y in 0..<height { for x in 0..<width where other[x, y] { fill(x, y, 1, 1) } }
    }
}

extension Frame {
    /// OLED pixels wear out where they are always lit, so the picture drifts a pixel
    /// every three minutes. Only sideways: up or down would cross the color boundary.
    func drifting(at now: Date) -> Frame {
        shifted([0, 1, 0, -1][Int(now.timeIntervalSinceReferenceDate / 180) % 4])
    }

    func shifted(_ dx: Int) -> Frame {
        guard dx != 0 else { return self }
        var f = Frame(width: width, height: height)
        for y in 0..<height { for x in 0..<width where self[x, y] { f[x + dx, y] = true } }
        return f
    }
}
