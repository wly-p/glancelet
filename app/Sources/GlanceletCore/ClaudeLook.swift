import AppKit

/// The ways to show Claude Code. Every look draws the same screens.
public enum ClaudeLook: String, CaseIterable, Sendable {
    case eyes, words, cat, score, icons
    case bigEyes = "classic"

    public func draw(_ screen: ClaudeScreen, usage: ClaudeUsage, now: Date) -> Frame {
        var p = Painter(usage: usage.current(at: now), now: now)
        switch screen {
        case .status(let scene):
            switch self {
            case .eyes: p.eyes(scene)
            case .words: p.words(scene)
            case .cat: p.cat(scene)
            case .score: p.score(scene)
            case .icons: p.icons(scene)
            case .bigEyes: p.bigEyes(scene)
            }
            return p.c.frame
        case .idle:
            switch self {
            case .cat: p.catIdle()
            case .words: p.wordsIdle()
            case .score: p.score(ClaudeScene(state: .done, name: "No sessions", count: 0))
            case .eyes, .icons: p.eyesIdle(big: false)
            case .bigEyes: p.eyesIdle(big: true)
            }
        case .usage:
            if p.usage.isEmpty { p.noUsage() } else {
                switch self {
                case .eyes: p.eyesUsage()
                case .words: p.wordsUsage()
                case .cat: p.catUsage()
                case .score: p.scoreUsage(nil)
                case .icons: p.iconsUsage()
                case .bigEyes: p.bigEyesUsage()
                }
            }
        case .limit(let limit):
            switch self {
            case .eyes: p.eyesLimit(limit)
            case .words: p.wordsLimit(limit)
            case .cat: p.catLimit(limit)
            case .score: p.scoreLimit(limit)
            case .icons: p.iconsLimit(limit)
            case .bigEyes: p.bigEyesLimit(limit)
            }
        }
        // These can stay on for hours.
        return p.c.frame.drifting(at: now)
    }

    public static func interval(_ screen: ClaudeScreen) -> TimeInterval {
        if case .status = screen { 0.08 } else { 0.25 }
    }
}

private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

private struct Painter {
    var c = Canvas()
    let usage: ClaudeUsage
    let now: Date
    let t: Double

    init(usage: ClaudeUsage, now: Date) {
        self.usage = usage
        self.now = now
        t = now.timeIntervalSinceReferenceDate
    }

    // MARK: Words

    static func title(_ s: ClaudeScene.State) -> String {
        switch s {
        case .waiting: "NEED YOU"
        case .working: "Working"
        case .done: "Done"
        case .failed: "Stopped"
        }
    }

    static func elapsed(_ s: TimeInterval) -> String {
        let m = Int(s / 60)
        return m < 1 ? "<1m" : m < 60 ? "\(m)m" : m < 1440 ? "\(m / 60)h" : "\(m / 1440)d"
    }

    func age(_ scene: ClaudeScene) -> String { Self.elapsed(now.timeIntervalSince(scene.since)) }

    func left(_ w: ClaudeUsage.Window) -> String {
        let m = max(1, Int((w.resets.timeIntervalSince(now) / 60).rounded(.up)))
        return m < 60 ? "\(m)m" : m < 1440 ? "\(m / 60)h\(String(format: "%02d", m % 60))m" : "\(m / 1440)d\(m / 60 % 24)h"
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }

    private static let clock = formatter("HH:mm"), day = formatter("EEE")

    func moment(_ date: Date) -> String {
        (abs(date.timeIntervalSince(now)) < 20 * 3600 ? Self.clock : Self.day).string(from: date)
    }

    /// The numbers only arrive while Claude Code runs in a terminal, so say when they are old.
    var asOf: String? { now.timeIntervalSince(usage.updated) > 900 ? moment(usage.updated) : nil }

    /// Shows several short texts one after another in the same place.
    func turn(_ texts: [String?]) -> String {
        let texts = texts.compactMap { $0 }
        return texts.isEmpty ? "" : texts[Int(t / 4) % texts.count]
    }

    func percent(_ w: ClaudeUsage.Window?) -> String { w.map { "\(Int($0.used))" } ?? "–" }
    func share(_ w: ClaudeUsage.Window?) -> Double { (w?.used ?? 0) / 100 }
    var spent: String? { usage.fiveHour.map { "\(Int($0.used))%" } }

    func count(_ s: ClaudeScene) -> String? {
        s.count < 2 ? nil : s.state == .waiting ? "\(s.index + 1)/\(s.count)" : "×\(s.count)"
    }

    static func fitted(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight, width: CGFloat) -> NSFont {
        var size = size
        while size > 12, Canvas.textWidth(text, Fonts.rounded(size, weight)) > width { size -= 1 }
        return Fonts.rounded(size, weight)
    }

    // MARK: Shared parts

    mutating func header(_ left: String, _ right: String = "") {
        if right.isEmpty { return c.text(left, x: 64, baseline: 12, font: Fonts.label, align: .center) }
        c.text(left, x: 4, baseline: 12, font: Fonts.label)
        c.text(right, x: 124, baseline: 12, font: Fonts.label, align: .right)
    }

    /// A slow flash that still catches the eye from the side.
    var flash: Bool { t.truncatingRemainder(dividingBy: 1.2) < 0.8 }

    mutating func header(_ scene: ClaudeScene, _ right: [String?]) {
        header(Self.title(scene.state), turn(right))
        if scene.state == .waiting, flash { c.invert(0, 0, 128, 15) }
    }

    /// Long names pause, scroll to the end, pause, and start over.
    mutating func name(_ name: String, baseline: CGFloat = 61, width: CGFloat = 128) {
        let font = Fonts.small(for: name), w = Canvas.textWidth(name, font), room = width - 4
        guard w > room else { c.text(name, x: width / 2, baseline: baseline, font: font, align: .center); return }
        let travel = Double(w - room), speed = 18.0
        let p = t.truncatingRemainder(dividingBy: travel / speed + 4)
        c.text(name, x: 2 - min(max(0, p - 2) * speed, travel).rounded(), baseline: baseline, font: font)
    }

    mutating func footer(_ text: String) { c.text(text, x: 64, baseline: 61, font: Fonts.small(for: text), align: .center) }

    mutating func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ value: Double) {
        c.roundedRect(rect(x, y, w, h), radius: h / 2)
        c.roundedRect(rect(x + 1, y + 1, w - 2, h - 2), radius: h / 2 - 1, false)
        if value > 0 { c.roundedRect(rect(x + 1, y + 1, max(h - 2, (w - 2) * value), h - 2), radius: h / 2 - 1) }
    }

    mutating func arcs(_ xs: [CGFloat], _ y: CGFloat, radius: CGFloat, width: CGFloat, smiling: Bool, _ on: Bool = true) {
        c.draw(on) { g in
            g.setLineWidth(width)
            for x in xs {
                g.addArc(center: point(x, y), radius: radius, startAngle: (smiling ? 1.08 : 0.1) * .pi, endAngle: (smiling ? 1.92 : 0.9) * .pi, clockwise: false)
                g.strokePath()
            }
        }
    }

    mutating func crosses(_ xs: [CGFloat], _ y: CGFloat, _ r: CGFloat, width: CGFloat, _ on: Bool = true) {
        c.draw(on) { g in
            g.setLineWidth(width)
            for x in xs {
                g.move(to: point(x - r, y - r)); g.addLine(to: point(x + r, y + r))
                g.move(to: point(x + r, y - r)); g.addLine(to: point(x - r, y + r))
            }
            g.strokePath()
        }
    }

    mutating func sweat(_ x: CGFloat, _ top: CGFloat) {
        let y = top + CGFloat(Int(t * 4) % 5)
        c.draw { g in
            g.move(to: point(x, y))
            g.addQuadCurve(to: point(x, y + 13), control: point(x + 10, y + 13))
            g.addQuadCurve(to: point(x, y), control: point(x - 10, y + 13))
            g.fillPath()
        }
    }

    mutating func snore(_ x: CGFloat) {
        let step = Int(t) % 3
        if step > 0 { c.text("z", x: x, baseline: 34, font: Fonts.rounded(12, .bold)) }
        if step > 1 { c.text("Z", x: x + 9, baseline: 28, font: Fonts.rounded(16, .bold)) }
    }

    mutating func noUsage() {
        header("Usage")
        c.text("No data yet", x: 64, baseline: 36, font: Fonts.rounded(17, .semibold), align: .center)
        footer("Use Claude in Terminal")
    }

    func resets(_ w: ClaudeUsage.Window?) -> String {
        turn([w.map { "resets in " + left($0) }, asOf.map { "as of " + $0 }])
    }

    func returns(_ l: ClaudeLimit) -> String { l.window.map { "back in " + left($0) } ?? "usage limit reached" }
    func returnTime(_ l: ClaudeLimit) -> String { l.window.map { moment($0.resets) } ?? "" }
    func spentTitle(_ l: ClaudeLimit) -> String { "\(l.label ?? "") \(percent(l.window))%" }

    // MARK: No sessions

    mutating func eyesIdle(big: Bool) {
        header("Claude")
        if big { pupils([36, 68], 18, 24, 26, look: Int(t / 3) % 2 == 0 ? 0.6 : 0.35) } else {
            let blink = t.truncatingRemainder(dividingBy: 5) < 0.25
            for x in [CGFloat(44), 84] { eye(x, 34, 24, blink ? 4 : 18) }
        }
        footer("No sessions")
    }

    mutating func wordsIdle() {
        header("No sessions")
        c.text("IDLE", x: 64, baseline: 55, font: Self.fitted("IDLE", 44, .heavy, width: 120), align: .center)
    }

    mutating func catIdle() {
        header("Claude")
        head(64)
        catEyes([52, 76], open: t.truncatingRemainder(dividingBy: 5) > 0.25)
        c.text("No sessions", x: 64, baseline: 62, font: Fonts.small(for: ""), align: .center)
    }

    // MARK: Eyes

    mutating func eye(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        c.roundedRect(rect(x - w / 2, y - h / 2, w, h), radius: 8)
    }

    mutating func eyes(_ s: ClaudeScene) {
        switch s.state {
        case .waiting:
            let phase = t.truncatingRemainder(dividingBy: 2.4)
            let hop: CGFloat = phase < 0.2 ? -2 : 0, height: CGFloat = phase > 2.2 ? 4 : 26
            for x in [CGFloat(38), 90] {
                eye(x, 34 + hop, 26, height)
                // Pupils glance up at you.
                if height > 10 { c.roundedRect(rect(x - 5, 24 + hop, 10, 11), radius: 5, false) }
            }
            c.roundedRect(rect(61, 21 + hop, 6, 17), radius: 3)
            c.roundedRect(rect(61, 41 + hop, 6, 6), radius: 3)
        case .working:
            // Eyes follow a line of text, then jump back.
            let sweep = CGFloat(t.truncatingRemainder(dividingBy: 2) / 2)
            let dx = sweep < 0.85 ? -10 + 20 * sweep / 0.85 : 10 - 20 * (sweep - 0.85) / 0.15
            let blink = t.truncatingRemainder(dividingBy: 5) < 0.15
            for x in [CGFloat(44), 84] { eye(x + dx.rounded(), 34, 24, blink ? 4 : 18) }
        case .done: arcs([42, 86], 42, radius: 12, width: 5, smiling: true)
        case .failed: crosses([42, 86], 34, 8, width: 5)
        }
        header(s, [count(s), s.state == .working ? spent : nil])
        name(s.name)
    }

    mutating func eyesUsage() {
        for (x, label, w) in [(CGFloat(33), "5h", usage.fiveHour), (95, "Week", usage.week)] {
            let text = percent(w)
            c.text(label, x: x, baseline: 12, font: Fonts.label, align: .center)
            c.roundedRect(rect(x - 27, 17, 54, 32), radius: 13)
            c.text(text, x: x, baseline: 43, font: Self.fitted(text, 28, .bold, width: 46), align: .center, on: false)
        }
        footer(resets(usage.fiveHour ?? usage.week))
    }

    mutating func eyesLimit(_ l: ClaudeLimit) {
        if l.isOut {
            header("Limit hit", returnTime(l))
            arcs([42, 86], 28, radius: 11, width: 5, smiling: false)
            snore(104)
            footer(returns(l))
        } else {
            header(spentTitle(l), "Low")
            for x in [CGFloat(42), 86] {
                eye(x, 33, 26, 26)
                c.fill(Int(x) - 14, 19, 28, 12, false)
                c.roundedRect(rect(x - 4, 32, 8, 8), radius: 4, false)
            }
            sweat(112, 22)
            footer(resets(l.window))
        }
    }

    // MARK: Words

    mutating func words(_ s: ClaudeScene) {
        let word = switch s.state {
        case .waiting: "YOU!"
        case .working: "BUSY"
        case .done: "DONE"
        case .failed: "STOP"
        }
        c.text(word, x: 64, baseline: 55, font: Self.fitted(word, 44, .heavy, width: 120), align: .center)
        if s.state == .waiting, flash { c.invert(0, 16, 128, 48) }
        if s.state == .working {
            let x = Int(t * 40) % 160 - 32
            c.fill(max(0, x), 61, min(128, x + 32) - max(0, x), 2)
        }
        let right = turn([count(s), s.state == .working ? spent : nil])
        guard !right.isEmpty else { return name(s.name, baseline: 12) }
        let w = Canvas.textWidth(right, Fonts.label) + 8
        name(s.name, baseline: 12, width: 128 - w)
        c.fill(128 - Int(w), 0, Int(w), 15, false)
        c.text(right, x: 124, baseline: 12, font: Fonts.label, align: .right)
    }

    mutating func wordsUsage() {
        // One limit at a time keeps the number big.
        let windows = [("5h", usage.fiveHour), ("Week", usage.week)].filter { $0.1 != nil }
        let (label, w) = windows[Int(t / 5) % windows.count]
        header(label, asOf.map { t.truncatingRemainder(dividingBy: 5) < 2.5 ? "@" + $0 : left(w!) } ?? left(w!))
        let text = percent(w) + "%"
        c.text(text, x: 64, baseline: 51, font: Self.fitted(text, 42, .heavy, width: 122), align: .center)
        bar(4, 56, 120, 7, share(w))
    }

    mutating func wordsLimit(_ l: ClaudeLimit) {
        if l.isOut {
            header("Limit hit", returnTime(l))
            var text = "LIMIT"
            if let w = l.window {
                let m = max(1, Int((w.resets.timeIntervalSince(now) / 60).rounded(.up)))
                text = m < 1440 ? "\(m / 60):\(String(format: "%02d", m % 60))" : left(w)
            }
            c.text(text, x: 64, baseline: 55, font: Self.fitted(text, 46, .heavy, width: 122), align: .center)
        } else {
            header("\(l.label ?? "") almost out")
            let text = percent(l.window) + "%"
            c.text(text, x: 64, baseline: 55, font: Self.fitted(text, 44, .heavy, width: 122), align: .center)
            c.invert(0, 16, 128, 48)
        }
    }

    // MARK: Cat

    mutating func head(_ x: CGFloat) {
        for (e, d) in [(x - 16, CGFloat(1)), (x + 16, -1)] {
            c.draw { g in
                g.move(to: point(e - 9 * d, 33)); g.addLine(to: point(e - 7 * d, 18)); g.addLine(to: point(e + 8 * d, 26))
                g.fillPath()
            }
        }
        c.roundedRect(rect(x - 27, 23, 54, 27), radius: 12)
        c.fill(Int(x) - 2, 40, 4, 3, false)
    }

    mutating func catEyes(_ xs: [CGFloat], open: Bool) {
        for x in xs {
            guard open else { c.fill(Int(x) - 5, 34, 10, 3, false); continue }
            c.roundedRect(rect(x - 5, 29, 10, 12), radius: 5, false)
            c.roundedRect(rect(x, 30, 4, 4), radius: 2)
        }
    }

    mutating func cat(_ s: ClaudeScene) {
        head(64)
        switch s.state {
        case .waiting:
            catEyes([52, 76], open: t.truncatingRemainder(dividingBy: 3) > 0.15)
            let dx: CGFloat = Int(t * 3) % 2 == 0 ? 0 : 3
            c.roundedRect(rect(13 + dx, 20, 16, 15), radius: 7)
            c.roundedRect(rect(18, 28, 10, 23), radius: 3)
            for x in [16, 20, 24] { c.fill(x + Int(dx), 23, 2, 2, false) }
            c.roundedRect(rect(18 + dx, 27, 6, 4), radius: 2, false)
            c.text("!", x: 108, baseline: 46, font: Fonts.rounded(34, .heavy), align: .center)
        case .working:
            catEyes([52, 76], open: false)
            c.fill(34, 47, 60, 4, false)
            c.fill(36, 48, 56, 3)
            // Paws take turns on the keyboard.
            for (i, x) in [CGFloat(44), 75].enumerated() {
                let y: CGFloat = Int(t * 5) % 2 == i ? 41 : 44
                c.roundedRect(rect(x - 1, y - 1, 11, 8), radius: 4, false)
                c.roundedRect(rect(x, y, 9, 6), radius: 3)
            }
            for i in 0..<Int(t * 2) % 4 { c.fill(102 + i * 7, 34 - i * 4, 3, 3) }
        case .done:
            arcs([52, 76], 33, radius: 5, width: 2, smiling: false, false)
            snore(98)
        case .failed: crosses([52, 76], 34, 4, width: 2, false)
        }
        header(s, [count(s), s.state == .working ? spent : nil])
        name(s.name, baseline: 62)
    }

    mutating func catUsage() {
        let first = usage.fiveHour ?? usage.week
        header("Usage", turn([first.map(left), asOf.map { "@" + $0 }]))
        head(30)
        catEyes([18, 42], open: t.truncatingRemainder(dividingBy: 5) > 0.25)
        for (y, label, w) in [(CGFloat(18), "5h", usage.fiveHour), (41, "Wk", usage.week)] {
            c.text(label, x: 66, baseline: y + 10, font: Fonts.small(for: label))
            c.text(percent(w), x: 125, baseline: y + 10, font: Fonts.label, align: .right)
            bar(66, y + 13, 60, 7, share(w))
        }
    }

    mutating func catLimit(_ l: ClaudeLimit) {
        if l.isOut {
            header("Limit hit", returnTime(l))
            head(64)
            arcs([52, 76], 33, radius: 5, width: 2, smiling: false, false)
            snore(98)
            c.text(returns(l), x: 64, baseline: 62, font: Fonts.small(for: ""), align: .center)
        } else {
            header(spentTitle(l), "Low")
            head(46)
            for x in [CGFloat(34), 58] { c.roundedRect(rect(x - 5, 29, 10, 10), radius: 5, false); c.fill(Int(x) - 1, 33, 3, 3) }
            sweat(82, 18)
            // An almost empty bowl.
            c.draw { g in
                g.move(to: point(94, 34)); g.addLine(to: point(124, 34)); g.addLine(to: point(119, 46)); g.addLine(to: point(99, 46))
                g.fillPath()
            }
            c.fill(107, 31, 4, 3)
            c.text(resets(l.window), x: 64, baseline: 62, font: Fonts.small(for: ""), align: .center)
        }
    }

    // MARK: Score

    mutating func score(_ s: ClaudeScene) {
        for (x, label, state) in [(CGFloat(21), "YOU", ClaudeScene.State.waiting), (64, "RUN", .working), (106, "DONE", .done)] {
            let n = s.tally[state] ?? (state == s.state ? s.count : 0), text = "\(n)"
            c.text(label, x: x, baseline: 12, font: Fonts.label, align: .center)
            c.text(text, x: x, baseline: 46, font: Self.fitted(text, 34, n > 0 ? .bold : .light, width: 36), align: .center)
            if state == .waiting, n > 0, flash { c.invert(Int(x) - 19, 17, 38, 33) }
        }
        name(s.state == .failed ? "Stopped: " + s.name : s.name, baseline: 62)
    }

    mutating func scoreUsage(_ alert: ClaudeLimit?) {
        for (x, label, w) in [(CGFloat(32), "5h", usage.fiveHour), (96, "Week", usage.week)] {
            let text = percent(w)
            c.text(label, x: x, baseline: 12, font: Fonts.label, align: .center)
            c.text(text, x: x, baseline: 45, font: Self.fitted(text, 34, .bold, width: 48), align: .center)
            if label == alert?.label { c.invert(Int(x) - 27, 17, 54, 32) }
        }
        footer(alert.map { $0.isOut ? returns($0) : resets($0.window) } ?? resets(usage.fiveHour ?? usage.week))
    }

    mutating func scoreLimit(_ l: ClaudeLimit) {
        if l.window == nil { eyesLimit(l) } else { scoreUsage(l) }
    }

    // MARK: Icons

    mutating func icons(_ s: ClaudeScene) {
        let o = point(29, 32)
        switch s.state {
        case .waiting:
            let swing = 0.22 * sin(t * 9) * (t.truncatingRemainder(dividingBy: 2) < 1.2 ? 1 : 0)
            c.draw { g in
                g.translateBy(x: 29, y: 18); g.rotate(by: swing); g.translateBy(x: -29, y: -18)
                g.move(to: point(14, 42))
                g.addQuadCurve(to: point(19, 30), control: point(19, 39))
                g.addCurve(to: point(39, 30), control1: point(19, 15), control2: point(39, 15))
                g.addQuadCurve(to: point(44, 42), control: point(39, 39))
                g.fillPath()
                g.fillEllipse(in: rect(25, 43, 8, 5)); g.fillEllipse(in: rect(26, 17, 6, 5))
            }
        case .working:
            let a = CGFloat((t * 4).truncatingRemainder(dividingBy: 2 * .pi))
            c.draw { g in g.setLineWidth(5); g.addArc(center: o, radius: 12, startAngle: a, endAngle: a + 1.5 * .pi, clockwise: false); g.strokePath() }
        case .done:
            c.roundedRect(rect(14, 17, 30, 30), radius: 15)
            c.draw(false) { g in g.setLineWidth(4); g.move(to: point(22, 32)); g.addLine(to: point(27, 37)); g.addLine(to: point(37, 27)); g.strokePath() }
        case .failed:
            c.roundedRect(rect(14, 17, 30, 30), radius: 15)
            c.fill(23, 26, 12, 12, false)
        }
        let text = age(s)
        c.text(text, x: 88, baseline: 45, font: Self.fitted(text, 33, .bold, width: 70), align: .center)
        header(s, [count(s), s.state == .working ? spent : nil])
        name(s.name, baseline: 62)
    }

    mutating func iconsUsage() {
        let old = asOf != nil && Int(t / 4) % 2 == 1
        for (x, label, w, note) in [(CGFloat(32), "5h", usage.fiveHour, "as of"), (96, "Week", usage.week, asOf ?? "")] {
            c.text(old ? note : label, x: x, baseline: 12, font: Fonts.label, align: .center)
            c.draw { g in
                g.strokeEllipse(in: rect(x - 19.5, 19.5, 39, 39))
                guard let w, w.used > 0 else { return }
                g.setLineWidth(6)
                g.setLineCap(.butt)
                g.addArc(center: point(x, 39), radius: 19, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * w.used / 100, clockwise: false)
                g.strokePath()
            }
            let text = percent(w)
            c.text(text, x: x, baseline: 45, font: Self.fitted(text, 17, .bold, width: 28), align: .center)
        }
    }

    mutating func iconsLimit(_ l: ClaudeLimit) {
        if l.isOut {
            header("Limit hit", returnTime(l))
            c.draw { $0.fillEllipse(in: rect(6, 20, 30, 30)) }
            c.draw(false) { $0.fillEllipse(in: rect(16, 14, 28, 28)) }
            let text = l.window.map(left) ?? "Limit"
            c.text(text, x: 84, baseline: 45, font: Self.fitted(text, 31, .bold, width: 82), align: .center)
            if l.window == nil { footer(returns(l)) }
        } else {
            header("Almost out", returnTime(l))
            c.draw { g in
                for d in [CGFloat(1), -1] { g.move(to: point(29, 32)); g.addLine(to: point(18, 32 - 14 * d)); g.addLine(to: point(40, 32 - 14 * d)); g.closePath() }
                g.fillPath()
            }
            c.draw(false) { g in g.move(to: point(29, 29)); g.addLine(to: point(22, 20)); g.addLine(to: point(36, 20)); g.fillPath() }
            let text = percent(l.window) + "%"
            c.text(text, x: 88, baseline: 44, font: Self.fitted(text, 31, .bold, width: 72), align: .center)
            footer(resets(l.window))
        }
    }

    // MARK: Big eyes

    mutating func pupils(_ xs: [CGFloat], _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, look: CGFloat) {
        let blink = t.truncatingRemainder(dividingBy: 4) < 0.15
        for x in xs {
            if blink { c.roundedRect(rect(x, y + h / 2 - 2, w, 5), radius: 2.5); continue }
            c.roundedRect(rect(x, y, w, h), radius: 9)
            c.roundedRect(rect((x + w * look).rounded(), y + 4, 7, 8), radius: 3.5, false)
            c.fill(Int(x + w * (look - 0.25)), Int(y + h * 0.6), 3, 3, false)
        }
    }

    mutating func bigEyes(_ s: ClaudeScene) {
        switch s.state {
        case .waiting:
            pupils([20, 55], 17, 27, 31, look: 0.6)
            c.roundedRect(rect(96, 17, 26, 25), radius: 6)
            c.draw { g in g.move(to: point(98, 36)); g.addLine(to: point(90, 46)); g.addLine(to: point(107, 41)); g.fillPath() }
            c.fill(107, 21, 4, 10, false)
            c.fill(107, 34, 4, 4, false)
        case .working:
            pupils([34, 70], 18, 24, 26, look: Int(t / 1.5) % 2 == 0 ? 0.6 : 0.35)
            for i in 0..<3 { let on = Int(t * 3) % 3 == i; c.fill(102 + i * 7, on ? 39 : 40, on ? 3 : 1, on ? 3 : 1) }
        case .done:
            arcs([44, 84], 32, radius: 10, width: 4, smiling: true)
            arcs([64], 42, radius: 6, width: 2, smiling: false)
            c.draw { g in
                g.setLineWidth(2)
                for x in [CGFloat(22), 27, 98, 103] { g.move(to: point(x + 3, 40)); g.addLine(to: point(x, 45)) }
                g.strokePath()
            }
        case .failed:
            crosses([44, 84], 31, 8, width: 4)
            arcs([64], 49, radius: 6, width: 2, smiling: true)
        }
        header(s, [age(s), count(s)])
        name(s.name, baseline: 62)
    }

    mutating func bigEyesUsage() {
        let first = usage.fiveHour ?? usage.week, small = Fonts.small(for: "")
        header("Claude", turn([first.map(left), asOf.map { "@" + $0 }]))
        let text = percent(usage.fiveHour), font = Self.fitted(text, 33, .semibold, width: 46), x = 6 + Canvas.textWidth(text, font)
        c.text(text, x: 3, baseline: 44, font: font)
        c.text("5h", x: x, baseline: 31, font: small)
        c.text("%", x: x, baseline: 44, font: Fonts.label)
        c.fill(76, 21, 1, 24)
        c.text("Week", x: 84, baseline: 29, font: small)
        c.text(percent(usage.week) + "%", x: 84, baseline: 45, font: Fonts.rounded(16, .bold))
        for (y, h, w) in [(49, 7, usage.fiveHour), (59, 4, usage.week)] {
            let end = Int(128 * share(w))
            c.fill(0, y, end, h)
            for x in end..<128 where x % 2 == 0 { for q in stride(from: 0, to: h, by: 2) { c.fill(x, y + q, 1, 1) } }
        }
    }

    mutating func bigEyesLimit(_ l: ClaudeLimit) {
        if l.isOut {
            header("Limit hit", returnTime(l))
            arcs([40, 80], 24, radius: 11, width: 3, smiling: false)
            c.draw { g in g.setLineWidth(1.5); g.strokeEllipse(in: rect(57, 36, 7, 7)) }
            snore(100)
            footer(returns(l))
        } else {
            header(spentTitle(l), returnTime(l))
            for x in [CGFloat(32), 70] {
                c.roundedRect(rect(x, 20, 26, 30), radius: 9)
                c.fill(Int(x) - 1, 19, 28, 14, false)
                c.roundedRect(rect(x + 14, 34, 8, 8), radius: 4, false)
                c.fill(Int(x) + 8, 43, 3, 3, false)
            }
            sweat(110, 24)
            // Both limits at the bottom, in letters of 3 by 5.
            for (x, label, w) in [(1, "5H", usage.fiveHour), (67, "WK", usage.week)] {
                tiny(label, x, 58)
                tiny(w.map { "\(Int($0.used))%" } ?? "", x + 45, 58)
                for i in 0..<32 { if Double(i) < 32 * share(w) { c.fill(x + 10 + i, 59, 1, 3) } else if i % 2 == 0 { c.fill(x + 10 + i, 60, 1, 1) } }
            }
        }
    }

    private static let letters: [Character: [Int]] = [
        "0": [7, 5, 5, 5, 7], "1": [2, 6, 2, 2, 7], "2": [7, 1, 7, 4, 7], "3": [7, 1, 7, 1, 7], "4": [5, 5, 7, 1, 1],
        "5": [7, 4, 7, 1, 7], "6": [7, 4, 7, 5, 7], "7": [7, 1, 1, 1, 1], "8": [7, 5, 7, 5, 7], "9": [7, 5, 7, 1, 7],
        "H": [5, 5, 7, 5, 5], "W": [5, 5, 5, 7, 5], "K": [5, 5, 6, 5, 5], "%": [5, 1, 2, 4, 5],
    ]

    mutating func tiny(_ text: String, _ x: Int, _ y: Int) {
        for (i, letter) in text.enumerated() {
            for (row, bits) in (Self.letters[letter] ?? []).enumerated() {
                for k in 0..<3 where bits >> (2 - k) & 1 == 1 { c.fill(x + i * 4 + k, y + row, 1, 1) }
            }
        }
    }
}
