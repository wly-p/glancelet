import AppKit

/// The ways to show CPU, GPU and memory use.
public enum SystemLook: String, CaseIterable, Sendable {
    case numbers, rings, blocks, graph, face, water, tanks

    /// These show one metric at a time and take turns between the chosen ones.
    public var takesTurns: Bool { self == .graph || self == .water }
    public var isAnimated: Bool { self == .face || self == .water || self == .tanks }

    public func draw(_ stats: SystemStats, metrics: [Metric] = Metric.allCases, now: Date) -> Frame {
        let t = now.timeIntervalSinceReferenceDate
        let chosen = metrics.isEmpty ? Metric.allCases : metrics
        let current = chosen[Int(t / 8) % chosen.count]
        return switch self {
        case .numbers: Self.numbers(stats)
        case .rings: Self.rings(stats)
        case .blocks: Self.blocks(stats)
        case .graph: Self.graph(stats, current)
        case .face: Self.face(stats, t)
        case .water: Self.water(stats, current, now)
        case .tanks: Self.tanks(stats, now)
        }
    }

    private static let columns: [(x: CGFloat, metric: Metric)] = [(21, .cpu), (64, .gpu), (107, .ram)]

    private static func percent(_ v: Double?) -> String { v.map { "\(Int(($0 * 100).rounded()))" } ?? "–" }

    private static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }

    private static func header(_ c: inout Canvas) {
        for (x, metric) in columns { c.text(metric.label, x: x, baseline: 12, font: Fonts.label, align: .center) }
    }

    private static func numbers(_ stats: SystemStats) -> Frame {
        var c = Canvas()
        header(&c)
        for (x, metric) in columns {
            let v = stats[metric], text = percent(v)
            c.text(text, x: x, baseline: text.count > 2 ? 44 : 47, font: Fonts.rounded(text.count > 2 ? 21 : 30, .semibold), align: .center)
            c.roundedRect(box(x - 18, 54, 36, 8), radius: 4)
            c.roundedRect(box(x - 17, 55, 34, 6), radius: 3, false)
            if let v { c.roundedRect(box(x - 17, 55, max(6, 34 * v), 6), radius: 3) }
        }
        return c.frame
    }

    private static func rings(_ stats: SystemStats) -> Frame {
        var c = Canvas()
        header(&c)
        for (x, metric) in columns {
            let v = stats[metric], text = percent(v)
            c.draw { $0.setLineWidth(1); $0.strokeEllipse(in: box(x - 17.5, 22.5, 35, 35)) }
            if let v, v > 0 {
                c.draw { g in
                    g.setLineWidth(5)
                    g.setLineCap(.butt)
                    g.addArc(center: CGPoint(x: x, y: 40), radius: 17.5, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * v, clockwise: false)
                    g.strokePath()
                }
            }
            c.text(text, x: x, baseline: text.count > 2 ? 44 : 45, font: Fonts.rounded(text.count > 2 ? 12 : 15, .bold), align: .center)
        }
        return c.frame
    }

    private static func blocks(_ stats: SystemStats) -> Frame {
        var c = Canvas()
        c.text("System", x: 64, baseline: 12, font: Fonts.label, align: .center)
        for (row, metric) in Metric.allCases.enumerated() {
            let y = 18 + row * 16, v = stats[metric]
            c.text(metric.label, x: 1, baseline: CGFloat(y + 11), font: Fonts.label)
            guard let v else { c.text("–", x: 80, baseline: CGFloat(y + 11), font: Fonts.label, align: .center); continue }
            let lit = Int((v * 13).rounded())
            for k in 0..<13 {
                let x = 37 + k * 7
                if k < lit { c.fill(x, y, 5, 12) } else { c.fill(x + 2, y + 5, 2, 2) }
            }
        }
        return c.frame
    }

    private static func title(_ c: inout Canvas, _ metric: Metric, _ v: Double?) {
        c.text(metric.label, x: 3, baseline: 12, font: Fonts.label)
        c.text(v == nil ? "–" : percent(v) + "%", x: 125, baseline: 12, font: Fonts.label, align: .right)
    }

    private static func graph(_ stats: SystemStats, _ metric: Metric) -> Frame {
        var c = Canvas()
        title(&c, metric, stats[metric])
        let values = Array((stats.history[metric] ?? []).suffix(33))
        guard values.count > 1 else { return c.frame }
        // Four pixels a second, newest at the right edge.
        let start = 127 - (values.count - 1) * 4
        let at = { (i: Int) in values[min(max(i, 0), values.count - 1)] }
        let top = (max(0, start)...127).map { x -> Int in
            let p = Double(x - start) / 4, i = Int(p), f = p - Double(i)
            let (a, b, d, e) = (at(i - 1), at(i), at(i + 1), at(i + 2))
            let curve = 0.5 * (2 * b + (d - a) * f + (2 * a - 5 * b + 4 * d - e) * f * f + (3 * b - a - 3 * d + e) * f * f * f)
            return 61 - Int(min(1, max(0, curve)) * 43)
        }
        for (i, y) in top.enumerated() {
            let x = max(0, start) + i, previous = top[max(0, i - 1)]
            c.fill(x, min(y, previous), 1, abs(y - previous) + 3)
            for py in y..<64 where (x + py) % 2 == 0 && (py - y < 12 || x % 2 == 0) { c.fill(x, py, 1, 1) }
        }
        return c.frame
    }

    private static func face(_ stats: SystemStats, _ t: Double) -> Frame {
        var c = Canvas()
        for (x, metric) in columns {
            c.text(metric.label.prefix(1) + percent(stats[metric]), x: x, baseline: 12, font: Fonts.label, align: .center)
        }
        // Memory is always fairly full, so only CPU and GPU affect the mood. The average of a few seconds, so that a short spike does not cause a panic.
        let load = [Metric.cpu, .gpu].compactMap { m -> Double? in
            let recent = (stats.history[m] ?? []).suffix(4)
            return recent.isEmpty ? nil : recent.reduce(0, +) / Double(recent.count)
        }.max() ?? 0
        let blink = t.truncatingRemainder(dividingBy: 4.3) < 0.15
        let hot = load > 0.8, busy = load > 0.5
        let shake: CGFloat = hot && t.truncatingRemainder(dividingBy: 0.4) < 0.2 ? 1 : 0
        let gaze: CGFloat = busy ? 0 : [4, 4, -4, 0][Int(t / 2) % 4]
        for x in [CGFloat(38), 90] {
            let size: CGFloat = hot ? 30 : 24, height: CGFloat = blink ? 4 : size
            c.roundedRect(box(x - size / 2 + shake, 33 - height / 2, size, height), radius: hot ? 13 : 9)
            if !blink { c.roundedRect(box(x - 4 + gaze + shake, busy ? 29 : 25, 8, 8), radius: 4, false) }
        }
        c.draw { g in
            g.setLineWidth(3)
            if hot {
                g.move(to: CGPoint(x: 49, y: 57))
                for i in 1...6 { g.addLine(to: CGPoint(x: 49 + i * 5, y: (i + Int(shake)) % 2 == 0 ? 57 : 53)) }
            } else if busy {
                g.move(to: CGPoint(x: 56, y: 55))
                g.addLine(to: CGPoint(x: 72, y: 55))
            } else {
                g.addArc(center: CGPoint(x: 64, y: 45), radius: 11, startAngle: 0.25 * .pi, endAngle: 0.75 * .pi, clockwise: false)
            }
            g.strokePath()
        }
        if hot {  // a drop of sweat runs down
            let y = 17 + CGFloat(t.truncatingRemainder(dividingBy: 1.5) / 1.5) * 28
            c.draw { g in
                g.move(to: CGPoint(x: 116, y: y))
                g.addQuadCurve(to: CGPoint(x: 116, y: y + 14), control: CGPoint(x: 127, y: y + 14))
                g.addQuadCurve(to: CGPoint(x: 116, y: y), control: CGPoint(x: 105, y: y + 14))
                g.fillPath()
            }
        }
        return c.frame
    }

    private static func water(_ stats: SystemStats, _ metric: Metric, _ now: Date) -> Frame {
        var c = Canvas(), number = Canvas()
        let t = now.timeIntervalSinceReferenceDate, v = stats[metric]
        c.text(metric.label, x: 64, baseline: 12, font: Fonts.label, align: .center)
        number.text(v == nil ? "–" : percent(v) + "%", x: 64, baseline: 56, font: Fonts.rounded(v ?? 0 >= 0.995 ? 38 : 42, .bold), align: .center)
        let level = stats.eased(metric, at: now) ?? -1
        c.flood(0..<128, 16..<64, around: number.frame) { x in 63 - level * 44 + 2.2 * sin(x / 9 + t * 3) + 1.2 * sin(x / 5 - t * 2) }
        return c.frame
    }

    private static func tanks(_ stats: SystemStats, _ now: Date) -> Frame {
        var c = Canvas(), number = Canvas()
        let t = now.timeIntervalSinceReferenceDate
        header(&c)
        for (x, metric) in columns {
            let text = percent(stats[metric])
            c.roundedRect(box(x - 20, 17, 40, 47), radius: 6)
            c.roundedRect(box(x - 19, 18, 38, 45), radius: 5, false)
            number.text(text, x: x, baseline: 49, font: Fonts.rounded(text.count > 2 ? 17 : 24, .bold), align: .center)
        }
        for (i, (x, metric)) in columns.enumerated() {
            // Without a reading the tank is empty, which looks different from 0%.
            let level = stats.eased(metric, at: now) ?? -1
            c.flood(Int(x) - 17..<Int(x) + 17, 20..<62, around: number.frame) { px in 62 - level * 42 + 1.6 * sin(px / 5 + t * 3 + Double(i)) }
        }
        return c.frame
    }
}

private extension Canvas {
    /// Fills below a surface, inverting `number` where it is under water.
    mutating func flood(_ xs: Range<Int>, _ ys: Range<Int>, around number: Frame, surface: (Double) -> Double) {
        for x in xs {
            let top = surface(Double(x))
            for y in ys { fill(x, y, 1, 1, (Double(y) >= top) != number[x, y]) }
        }
    }
}
