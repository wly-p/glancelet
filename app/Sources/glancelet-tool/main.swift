import AppKit
import Foundation
import GlanceletCore

// Developer tool: exercises a real device with the same link the app uses.
setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments.dropFirst()

func checker(_ seed: Int) -> Frame {
    var f = Frame()
    for y in 0..<64 { for x in 0..<128 where ((x + seed) / 8 + y / 8) % 2 == 0 { f[x, y] = true } }
    return f
}

func bench(seconds: Double) {
    let link = DeviceLink(), start = Date()
    link.onStatus = { print(String(format: "%6.1fs", Date().timeIntervalSince(start)), $0) }
    link.start()
    var i = 0, last = -1
    while Date().timeIntervalSince(start) < seconds {
        let s = link.stats
        if s.frames != last { last = s.frames; i += 1; link.show(checker(i)) }
        Thread.sleep(forTimeInterval: 0.002)
    }
    let s = link.stats
    print("frames \(s.frames)  resends \(s.resends)  connects \(s.connects)")
    link.stop()
}

/// Screen `i` of the sample tour, at a given moment.
func claude(_ look: ClaudeLook, _ i: Int, _ now: Date) -> Frame {
    let (screen, usage) = ClaudeTour.step(i, now: now)
    return look.draw(screen, usage: usage, now: now)
}

/// Writes every screen into one enlarged PNG, with the panel's yellow and blue zones.
func render(to path: String) {
    let sample = { (cpu: Double, gpu: Double?, ram: Double) -> SystemStats in
        var s = SystemStats()
        let wave = { (last: Double) in (0..<40).map { (i: Int) -> Double in
            let x = Double(39 - i)
            return min(1, max(0, last * (1 - x / 90) + 0.1 * sin(x * 0.6) * min(1, x / 4)))
        } }
        s.history = [.cpu: wave(cpu), .ram: wave(ram)]
        if let gpu { s.history[.gpu] = wave(gpu) }
        return s
    }
    let calm = sample(0.27, 0.15, 0.63), hot = sample(0.92, 0.74, 0.86), edge = sample(1, nil, 1)
    let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 10, minute: 28, second: 40))!
    let at = { (t: Double) in Date(timeIntervalSinceReferenceDate: t) }
    let noon = at(12.5)
    let sheet = { (name: String, columns: Int, cells: [(String?, Frame)]) in
        write(cells, columns: columns, to: path.replacingOccurrences(of: ".png", with: name + ".png"))
        // The same picture for the Chinese README, with the names the app uses.
        write(cells.map { ($0.0.map(chinese), $0.1) }, columns: columns, to: path.replacingOccurrences(of: ".png", with: name + ".zh-TW.png"))
    }
    sheet("", 2, [
        ("Clock", Style.clock.draw(Scene(now: day))), ("System", Style.system.draw(Scene(now: at(1.2), system: calm))),
        ("Claude status", claude(.eyes, 0, noon)), ("Claude usage", claude(.eyes, 4, noon)),
        ("Working", claude(.eyes, 1, at(10.8))), ("Usage nearly spent", claude(.eyes, 5, noon)),
    ])
    let claudeLooks: [ClaudeLook] = [.eyes, .bigEyes, .words, .cat, .score, .icons]
    let done = ClaudeScreen.status(ClaudeScene(state: .done, name: "Fix checkout", since: noon - 300, tally: [.done: 2]))
    sheet("-claude", 3, claudeLooks.flatMap { look in
        [(look.title(for: .status), claude(look, 0, noon)), (nil, claude(look, 1, noon)), (nil, look.draw(done, usage: ClaudeUsage(), now: noon))]
    })
    sheet("-usage", 3, claudeLooks.map { ($0.title(for: .usage), claude($0, 4, noon)) })
    sheet("-clock", 2, ClockLook.allCases.flatMap { look in
        [(look.title, look.draw(day)), (nil, look.draw(day.addingTimeInterval(12 * 3600 + 8 * 60 - 20)))]
    })
    sheet("-system", 3, SystemLook.allCases.flatMap { look in
        [(look.title, look.draw(calm, now: at(1.2))), (nil, look.draw(hot, now: at(1.2))), (nil, look.draw(edge, now: at(1.2)))]
    })
}

/// The app's own translation. Run from the app folder.
func chinese(_ key: String) -> String {
    let table = NSDictionary(contentsOfFile: "Resources/zh-Hant.lproj/Localizable.strings") as? [String: String]
    guard let text = table?[key] else { print("no translation: \(key)"); return key }
    return text
}

func write(_ cells: [(String?, Frame)], columns cols: Int, to path: String) {
    let s = 4, gap = 16, caption = 44, row = caption + 64 * s, rows = (cells.count + cols - 1) / cols
    let w = cols * (128 * s + gap) + gap, h = rows * (row + gap) + gap
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(gray: 0.25, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    for (i, (name, f)) in cells.enumerated() {
        let ox = gap + i % cols * (128 * s + gap), edge = h - gap - i / cols * (row + gap), top = edge - caption
        if let name {
            let text = NSAttributedString(string: name, attributes: [.font: NSFont.systemFont(ofSize: 28, weight: .semibold), .foregroundColor: NSColor.white])
            ctx.textPosition = CGPoint(x: ox + 2, y: top + 14)
            CTLineDraw(CTLineCreateWithAttributedString(text), ctx)
        }
        ctx.setFillColor(CGColor(gray: 0, alpha: 1)); ctx.fill(CGRect(x: ox, y: top - 64 * s, width: 128 * s, height: 64 * s))
        for y in 0..<64 {
            ctx.setFillColor(y < 16 ? CGColor(red: 1, green: 0.85, blue: 0.2, alpha: 1) : CGColor(red: 0.35, green: 0.8, blue: 1, alpha: 1))
            for x in 0..<128 where f[x, y] { ctx.fill(CGRect(x: ox + x * s, y: top - (y + 1) * s, width: s - 1, height: s - 1)) }
        }
    }
    let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: path))
}

/// Prints what the display would say as Claude Code events arrive. Quit the app first.
func listen() throws {
    let start = Date()
    nonisolated(unsafe) var sessions = ClaudeSessions()
    let server = try EventServer { event in
        sessions.apply(event)
        let scene = sessions.scene().map { "\($0.state) “\($0.name)” \($0.count)" } ?? "idle"
        let kind = event["hook_event_name"] ?? "?", tool = event["tool_name"] ?? ""
        print(String(format: "%6.1fs", Date().timeIntervalSince(start)), kind, tool, "->", scene)
    }
    withExtendedLifetime(server) { RunLoop.main.run() }
}

switch args.first {
case "listen": try listen()
case "hooks":
    guard let file = args.dropFirst().first else { print("usage: glancelet-tool hooks <settings.json>"); exit(2) }
    try ClaudeHooks(settings: URL(fileURLWithPath: file)).install()
case "render": render(to: args.dropFirst().first ?? "screens.png")
case "flash":
    guard let file = args.dropFirst().first, let port = args.dropFirst(2).first ?? PortFinder.candidates().first else { print("usage: glancelet-tool flash <file.hex> [port]"); exit(2) }
    let start = Date()
    try FirmwareInstaller.install(FirmwareImage(contentsOf: URL(fileURLWithPath: file)), port: port) { if $0 == 1 { print("verified") } }
    print(String(format: "%.1f s", Date().timeIntervalSince(start)))
case "ports": PortFinder.candidates().forEach { print($0) }
case "bench": bench(seconds: args.dropFirst().first.flatMap(Double.init) ?? 15)
default: print("usage: glancelet-tool ports | bench [seconds] | render [file.png] | listen | hooks <settings.json> | flash <file.hex> [port]")
}
