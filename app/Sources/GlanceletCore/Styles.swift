import AppKit

/// Everything a style may show. Styles are pure functions of this.
public struct Scene: Sendable {
    public var now: Date
    public var system: SystemStats
    public var claude: ClaudeScene?

    public init(now: Date = Date(), system: SystemStats = SystemStats(), claude: ClaudeScene? = nil) {
        self.now = now
        self.system = system
        self.claude = claude
    }
}

public enum Style: String, CaseIterable, Sendable {
    case clock, system

    public func draw(_ scene: Scene) -> Frame {
        switch self {
        case .clock: Self.drawClock(scene)
        case .system: Self.drawSystem(scene)
        }
    }

    // Rows 0-15 are yellow and 16-63 blue on common panels, so nothing crosses row 16.

    private static let day = formatter("EEE d MMM"), time = formatter("HH:mm")

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }

    static func drawClock(_ scene: Scene) -> Frame {
        var c = Canvas()
        c.text(day.string(from: scene.now), x: 64, baseline: 12, font: Fonts.label, align: .center)
        c.text(time.string(from: scene.now), x: 64, baseline: 54, font: Fonts.rounded(45, .semibold), align: .center)
        let second = Calendar.current.component(.second, from: scene.now)
        c.fill(4, 61, second * 120 / 59, 2)
        return c.frame
    }

    static func drawSystem(_ scene: Scene) -> Frame {
        var c = Canvas()
        let percent = { (v: Double) in "\(Int((v * 100).rounded()))%" }
        c.text("CPU", x: 2, baseline: 12, font: Fonts.label)
        c.text(percent(scene.system.cpu), x: 126, baseline: 12, font: Fonts.label, align: .right)
        let bars = scene.system.history.suffix(32)
        for (i, value) in bars.enumerated() {
            let h = max(1, Int(value * 34))
            c.fill((32 - bars.count + i) * 4, 53 - h, 3, h)
        }
        c.text("Memory", x: 2, baseline: 63, font: Fonts.small(for: ""))
        c.roundedRect(CGRect(x: 52, y: 57, width: 74, height: 6), radius: 3)
        c.roundedRect(CGRect(x: 53, y: 58, width: 72, height: 4), radius: 2, false)
        c.fill(54, 59, Int(scene.system.memory * 70), 2)
        return c.frame
    }
}

/// The Claude screens share the eyes of the device's own idle animation.
public enum ClaudeFace {
    public static func draw(_ claude: ClaudeScene, now: Date) -> Frame {
        var c = Canvas()
        let t = now.timeIntervalSinceReferenceDate
        band(&c, claude, t)
        switch claude.state {
        case .waiting: waiting(&c, t)
        case .working: working(&c, t)
        case .done: happy(&c)
        case .failed: failed(&c)
        }
        name(&c, claude.name, t)
        return c.frame
    }

    private static func band(_ c: inout Canvas, _ claude: ClaudeScene, _ t: Double) {
        let title = switch claude.state {
        case .waiting: "NEED YOU"
        case .working: "Working"
        case .done: "Done"
        case .failed: "Stopped"
        }
        let count = claude.count > 1 ? (claude.state == .waiting ? "\(claude.index + 1)/\(claude.count)" : "×\(claude.count)") : ""
        if count.isEmpty {
            c.text(title, x: 64, baseline: 12, font: Fonts.label, align: .center)
        } else {
            c.text(title, x: 5, baseline: 12, font: Fonts.label)
            c.text(count, x: 123, baseline: 12, font: Fonts.label, align: .right)
        }
        // A slow flash that still catches the eye from the side.
        if claude.state == .waiting, t.truncatingRemainder(dividingBy: 1.2) < 0.8 { c.invert(0, 0, 128, 15) }
    }

    private static func eye(_ c: inout Canvas, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        c.roundedRect(CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), radius: 8)
    }

    private static func waiting(_ c: inout Canvas, _ t: Double) {
        let phase = t.truncatingRemainder(dividingBy: 2.4)
        let hop: CGFloat = phase < 0.2 ? -2 : 0
        let height: CGFloat = phase > 2.2 ? 4 : 26
        for x in [CGFloat(38), 90] {
            eye(&c, x, 34 + hop, 26, height)
            // Pupils glance up at you.
            if height > 10 { c.roundedRect(CGRect(x: x - 5, y: 24 + hop, width: 10, height: 11), radius: 5, false) }
        }
        c.roundedRect(CGRect(x: 61, y: 21 + hop, width: 6, height: 17), radius: 3)
        c.roundedRect(CGRect(x: 61, y: 41 + hop, width: 6, height: 6), radius: 3)
    }

    private static func working(_ c: inout Canvas, _ t: Double) {
        // Eyes follow a line of text, then jump back.
        let sweep = CGFloat(t.truncatingRemainder(dividingBy: 2) / 2)
        let dx = sweep < 0.85 ? -10 + 20 * sweep / 0.85 : 10 - 20 * (sweep - 0.85) / 0.15
        let blink = t.truncatingRemainder(dividingBy: 5) < 0.15
        for x in [CGFloat(44), 84] { eye(&c, x + dx.rounded(), 34, 24, blink ? 4 : 18) }
    }

    private static func happy(_ c: inout Canvas) {
        c.draw { ctx in
            ctx.setLineWidth(5)
            for x in [CGFloat(42), 86] { ctx.addArc(center: CGPoint(x: x, y: 42), radius: 12, startAngle: .pi * 1.08, endAngle: .pi * 1.92, clockwise: false); ctx.strokePath() }
        }
    }

    private static func failed(_ c: inout Canvas) {
        c.draw { ctx in
            ctx.setLineWidth(5)
            for x in [CGFloat(42), 86] {
                ctx.move(to: CGPoint(x: x - 8, y: 26)); ctx.addLine(to: CGPoint(x: x + 8, y: 42))
                ctx.move(to: CGPoint(x: x + 8, y: 26)); ctx.addLine(to: CGPoint(x: x - 8, y: 42))
            }
            ctx.strokePath()
        }
    }

    private static func name(_ c: inout Canvas, _ name: String, _ t: Double) {
        let font = Fonts.small(for: name), w = Canvas.textWidth(name, font)
        guard w > 124 else { c.text(name, x: 64, baseline: 61, font: font, align: .center); return }
        // Long names pause, scroll to the end, pause, and start over.
        let travel = Double(w) - 124, speed = 18.0, cycle = travel / speed + 4
        let p = t.truncatingRemainder(dividingBy: cycle)
        let offset = min(max(0, p - 2) * speed, travel)
        c.text(name, x: 2 - offset.rounded(), baseline: 61, font: font)
    }
}
