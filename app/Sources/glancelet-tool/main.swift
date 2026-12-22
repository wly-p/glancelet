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
    let frames = [
        Style.clock.draw(Scene(now: day)),
        Style.system.draw(Scene(now: at(1.2), system: calm)),
        claude(.eyes, 0, at(12.5)), claude(.eyes, 4, at(12.5)), claude(.eyes, 1, at(10.8)), claude(.eyes, 6, at(12.5)),
    ]
    let full = ClaudeLook.allCases.flatMap { look in (0..<7).map { claude(look, $0, at(12.5)) } }
    let brief = ClaudeLook.allCases.flatMap { look in [0, 1, 4].map { claude(look, $0, at(12.5)) } }
    let looks = SystemLook.allCases.flatMap { look in [calm, hot, edge].map { look.draw($0, now: at(1.2)) } }
    let clocks = ClockLook.allCases.flatMap { look in [day, day.addingTimeInterval(12 * 3600 + 8 * 60 - 20)].map { look.draw($0) } }
    let turn = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 11))!
    let flips = [0.0, 0.2, 0.38, 0.45, 0.6, 0.79].map { ClockLook.flip.draw(turn.addingTimeInterval($0)) }
    write(frames, columns: 2, to: path)
    write(brief, columns: 3, to: path.replacingOccurrences(of: ".png", with: "-claude.png"))
    if ProcessInfo.processInfo.environment["FULL"] != nil { write(full, columns: 7, to: path.replacingOccurrences(of: ".png", with: "-claude-full.png")) }
    write(clocks, columns: 2, to: path.replacingOccurrences(of: ".png", with: "-clock.png"))
    if ProcessInfo.processInfo.environment["FLIP"] != nil { write(flips, columns: 3, to: path.replacingOccurrences(of: ".png", with: "-flip.png")) }
    write(looks, columns: 3, to: path.replacingOccurrences(of: ".png", with: "-system.png"))
}

func write(_ frames: [Frame], columns cols: Int, to path: String) {
    let s = 4, gap = 16, rows = (frames.count + cols - 1) / cols
    let w = cols * (128 * s + gap) + gap, h = rows * (64 * s + gap) + gap
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(gray: 0.25, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    for (i, f) in frames.enumerated() {
        let ox = gap + i % cols * (128 * s + gap), top = h - gap - i / cols * (64 * s + gap)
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
case "ports": PortFinder.candidates().forEach { print($0) }
case "bench": bench(seconds: args.dropFirst().first.flatMap(Double.init) ?? 15)
default: print("usage: glancelet-tool ports | bench [seconds] | render [file.png] | listen | hooks <settings.json>")
}
