import Foundation
import Testing
@testable import GlanceletCore

private let start = Date(timeIntervalSinceReferenceDate: 60_000_000)

private func report(_ session: String, _ used: Double, resets: Date = start + 3600, week: Double? = nil) -> [String: Any] {
    var limits: [String: Any] = ["five_hour": ["used_percentage": used, "resets_at": resets.timeIntervalSince1970]]
    if let week { limits["seven_day"] = ["used_percentage": week, "resets_at": (start + 86400).timeIntervalSince1970] }
    return ["session_id": session, "rate_limits": limits]
}

@Suite struct UsageTests {
    var u = ClaudeUsage()

    @Test mutating func idleSessionsDoNotTurnTheNumbersBack() {
        u.apply(report("a", 40, week: 60), at: start)
        u.apply(report("b", 20), at: start)
        #expect(u.fiveHour?.used == 40 && u.week?.used == 60)
        u.apply(report("b", 55), at: start)
        #expect(u.fiveHour?.used == 55)
        u.apply(report("a", 3, resets: start + 9000), at: start)
        #expect(u.fiveHour?.used == 3)
    }

    @Test mutating func readsRealJSONAndIgnoresHooks() throws {
        let text = #"{"session_id":"x","rate_limits":{"five_hour":{"used_percentage":8,"resets_at":\#(Int((start + 60).timeIntervalSince1970))}}}"#
        u.apply(try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]), at: start)
        #expect(u.fiveHour?.used == 8 && u.week == nil)
        let before = u
        u.apply(["session_id": "x", "hook_event_name": "Stop"], at: start + 5)
        #expect(u == before)
        #expect(u.current(at: start + 61).isEmpty)
    }

    @Test mutating func warnsNearTheLimit() {
        u.apply(report("a", 89), at: start)
        #expect(u.limit(at: start) == nil)
        #expect(u.limit(at: start, hit: true) == ClaudeLimit(isOut: true))
        u.apply(report("a", 95), at: start)
        #expect(u.limit(at: start)?.isOut == false)
        u.apply(report("a", 100, week: 100), at: start)
        #expect(u.limit(at: start)?.label == "Week")
        #expect(u.limit(at: start + 100_000) == nil)
    }

    private func sessions(_ events: [(String, String)]) -> ClaudeSessions {
        var c = ClaudeSessions()
        for (id, kind) in events { c.apply(["session_id": id, "hook_event_name": kind, "cwd": "/x/\(id)", "tool_name": "Bash"], at: start) }
        return c
    }

    private func shown(_ c: ClaudeSessions, _ alerts: Set<ClaudeAlert>, limit: ClaudeLimit? = nil, after s: Double) -> String {
        switch ClaudeScreen.interruption(c, limit: limit, alerts: alerts, at: start + s) {
        case .status(let scene): "\(scene.state) \(scene.name)"
        case .limit: "limit"
        case .idle, .usage: "?"
        case nil: "-"
        }
    }

    @Test func alertsInterruptOneByOne() {
        let all = Set(ClaudeAlert.allCases), limit = ClaudeLimit(isOut: false)
        let busy = sessions([("a", "UserPromptSubmit"), ("b", "Stop")])
        // A session that finishes is seen even while another one works.
        #expect(shown(busy, ClaudeAlert.usual, after: 14) == "done b")
        #expect(shown(busy, ClaudeAlert.usual, after: 16) == "-")
        #expect(shown(busy, all, after: 16) == "working a")
        #expect(shown(busy, [.failed], after: 1) == "-")
        #expect(shown(sessions([("c", "StopFailure")]), [.failed], after: 1) == "failed c")
        let waiting = sessions([("a", "PermissionRequest"), ("b", "Stop")])
        for s in 0..<60 { #expect(shown(waiting, all, limit: limit, after: Double(s)) == "waiting a") }
        #expect(shown(waiting, [.limit], after: 1) == "-")
        #expect((0..<60).filter { shown(busy, [.limit], limit: limit, after: Double($0)) == "limit" }.count == 15)
        #expect((0..<60).filter { shown(busy, [.limit], limit: ClaudeLimit(isOut: true), after: Double($0)) == "limit" }.count == 30)
        #expect(shown(busy, [], limit: limit, after: 0) == "-")
    }

    @Test func claudeStyleGoesThroughItsParts() {
        let both = Set(ClaudePart.allCases), working = ClaudeScene(state: .working, name: "a"), waiting = ClaudeScene(state: .waiting, name: "a")
        func seconds(_ parts: Set<ClaudePart>, _ scene: ClaudeScene?, _ hasUsage: Bool) -> Int {
            (0..<15).filter { ClaudeScreen.turn(parts, scene: scene, hasUsage: hasUsage, at: start + Double($0)) == .usage }.count
        }
        #expect(seconds(both, working, true) == 5)
        #expect(seconds(both, waiting, true) == 0)
        #expect(seconds(both, nil, true) == 15)
        #expect(seconds(both, working, false) == 0)
        #expect(seconds([.status], working, true) == 0)
        #expect(seconds([.usage], waiting, false) == 15)
        #expect(ClaudeScreen.turn(both, scene: nil, hasUsage: false, at: start) == .idle)
        #expect(!ClaudeScreen.hasNews([.status], scene: nil, hasUsage: true) && ClaudeScreen.hasNews(both, scene: nil, hasUsage: true))
    }

    @Test func statusAndUsageHaveTheirOwnLooks() {
        let looks = ClaudeLooks(status: .cat, usage: .icons)
        for i in 0..<ClaudeTour.count {
            let (screen, usage) = ClaudeTour.step(i, now: start)
            #expect(looks.draw(screen, usage: usage, now: start) == (i < 4 ? ClaudeLook.cat : .icons).draw(screen, usage: usage, now: start))
        }
        #expect(looks.draw(.idle, usage: ClaudeUsage(), now: start) == ClaudeLook.cat.draw(.idle, usage: ClaudeUsage(), now: start))
    }

    @Test func everyLookDrawsEveryScreen() {
        for look in ClaudeLook.allCases {
            var frames: [Frame] = []
            for i in 0..<ClaudeTour.count { let (screen, usage) = ClaudeTour.step(i, now: start + 2); frames.append(look.draw(screen, usage: usage, now: start + 2)) }
            for (i, f) in frames.enumerated() { #expect(!frames[..<i].contains(f)) }
            // Must cope with whatever is missing, very large or very old.
            let odd = [ClaudeUsage(), ClaudeUsage(week: .init(used: 100, resets: start + 6 * 86400), updated: start - 86400), ClaudeUsage(fiveHour: .init(used: 0, resets: start + 1))]
            for u in odd { for t in 0..<20 {
                let now = start + Double(t)
                _ = look.draw(.usage, usage: u, now: now)
                _ = look.draw(.limit(u.limit(at: now, hit: true) ?? ClaudeLimit(isOut: true)), usage: u, now: now)
                _ = look.draw(.status(ClaudeScene(state: .working, name: "", count: 12, tally: [.working: 12])), usage: u, now: now)
            } }
        }
    }

    @Test func rateLimitEndsWhenClaudeWorksAgain() {
        var c = ClaudeSessions()
        c.apply(["session_id": "a", "hook_event_name": "StopFailure", "error": "server_error"], at: start)
        #expect(!c.hitLimit(at: start))
        c.apply(["session_id": "a", "hook_event_name": "StopFailure", "error": "rate_limit"], at: start)
        #expect(c.hitLimit(at: start) && !c.hitLimit(at: start + 5 * 3600))
        c.apply(["session_id": "a", "hook_event_name": "Stop"], at: start)
        #expect(!c.hitLimit(at: start))
    }

    @Test func statusLineNeverReplacesAnother() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "glancelet-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let hooks = ClaudeHooks(settings: file)
        let mine = "{\n  \"statusLine\": {\n    \"type\": \"command\",\n    \"command\": \"mine\"\n  }\n}\n"
        try mine.write(to: file, atomically: true, encoding: .utf8)
        #expect(hooks.statusLine == .other)
        try hooks.installStatusLine(); try hooks.remove()
        #expect(try String(contentsOf: file, encoding: .utf8) == mine)
        try "{}".write(to: file, atomically: true, encoding: .utf8)
        try hooks.install(); try hooks.installStatusLine()
        #expect(hooks.statusLine == .ours && hooks.isInstalled)
        try hooks.remove()
        #expect(hooks.statusLine == .none && !hooks.isInstalled)
    }
}
