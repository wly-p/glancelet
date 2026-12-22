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

/// Writes every screen into one enlarged PNG, with the panel's yellow and blue zones.
func render(to path: String) {
    var system = SystemStats()
    system.cpu = 0.42; system.memory = 0.63
    system.history = (0..<32).map { (i: Int) -> Double in
        let x = Double(i)
        return 0.35 + 0.3 * sin(x / 3) * cos(x / 7)
    }
    let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 10, minute: 28, second: 40))!
    let at = { (t: Double) in Date(timeIntervalSinceReferenceDate: t) }
    let frames = [
        Style.clock.draw(Scene(now: day)), Style.system.draw(Scene(system: system)),
        ClaudeFace.draw(ClaudeScene(state: .waiting, name: "glancelet"), now: at(12.5)),
        ClaudeFace.draw(ClaudeScene(state: .waiting, name: "重構登入流程", count: 2, index: 0), now: at(13.1)),
        ClaudeFace.draw(ClaudeScene(state: .working, name: "api-server", count: 3), now: at(10.8)),
        ClaudeFace.draw(ClaudeScene(state: .done, name: "Fix flaky checkout tests on CI"), now: at(12)),
        ClaudeFace.draw(ClaudeScene(state: .failed, name: "docs"), now: at(12)),
    ]
    let s = 4, gap = 16, cols = 2, rows = (frames.count + 1) / 2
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
