import AppKit

/// Everything a style may show. Styles are pure functions of this.
public struct Scene: Sendable {
    public var now: Date
    public var system: SystemStats
    public var clock: ClockLook
    public var look: SystemLook
    public var metrics: [Metric]

    public init(now: Date = Date(), system: SystemStats = SystemStats(), clock: ClockLook = .numbers, look: SystemLook = .numbers, metrics: [Metric] = Metric.allCases) {
        self.now = now
        self.system = system
        self.clock = clock
        self.look = look
        self.metrics = metrics
    }
}

public enum Style: String, CaseIterable, Sendable {
    case clock, system

    public func draw(_ scene: Scene) -> Frame {
        switch self {
        case .clock: scene.clock.draw(scene.now)
        case .system: scene.look.draw(scene.system, metrics: scene.metrics, now: scene.now)
        }
    }

    /// Seconds until the picture is worth drawing again.
    public func interval(_ scene: Scene) -> TimeInterval {
        switch self {
        case .clock: scene.clock.interval(at: scene.now)
        case .system: scene.look.isAnimated ? 0.08 : 0.5
        }
    }
}

// Rows 0-15 are yellow and 16-63 blue on common panels, so nothing crosses row 16.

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
