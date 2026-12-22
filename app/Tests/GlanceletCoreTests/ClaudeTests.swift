import Foundation
import Testing
@testable import GlanceletCore

private let start = Date(timeIntervalSinceReferenceDate: 0)

private func event(_ kind: String, _ session: String = "s1", _ more: [String: Any] = [:]) -> [String: Any] {
    ["hook_event_name": kind, "session_id": session, "cwd": "/tmp/\(session)"].merging(more) { $1 }
}

private func bash(_ command: String) -> [String: Any] { ["tool_name": "Bash", "tool_input": ["command": command]] }

@Suite struct ClaudeSessionTests {
    var c = ClaudeSessions()

    @Test mutating func followsATurn() {
        c.apply(event("SessionStart"), at: start)
        #expect(c.scene(at: start) == nil)
        c.apply(event("UserPromptSubmit"), at: start)
        #expect(c.scene(at: start) == ClaudeScene(state: .working, name: "s1", since: start, tally: [.working: 1]))
        c.apply(event("PermissionRequest", "s1", bash("rm x")), at: start)
        #expect(c.scene(at: start)?.state == .waiting)
        c.apply(event("PostToolUse", "s1", bash("rm x")), at: start)
        #expect(c.scene(at: start)?.state == .working)
        c.apply(event("Stop"), at: start)
        #expect(c.scene(at: start)?.state == .done)
        c.apply(event("SessionEnd"), at: start)
        #expect(c.scene(at: start) == nil)
    }

    @Test mutating func anotherToolFinishingDoesNotHideAPrompt() {
        c.apply(event("PermissionRequest", "s1", bash("deploy")), at: start)
        c.apply(event("PostToolUse", "s1", bash("ls")), at: start)
        #expect(c.scene(at: start)?.state == .waiting)
        c.apply(event("PostToolBatch", "s1", ["agent_id": "helper"]), at: start)
        #expect(c.scene(at: start)?.state == .waiting)
        c.apply(event("PostToolBatch"), at: start)
        #expect(c.scene(at: start)?.state == .working)
    }

    @Test mutating func questionsAndPlansCount() {
        c.apply(event("PreToolUse", "s1", ["tool_name": "AskUserQuestion", "tool_input": ["questions": []]]), at: start)
        #expect(c.scene(at: start)?.state == .waiting)
        c.apply(event("Interrupt"), at: start)
        #expect(c.scene(at: start) == nil)
    }

    @Test mutating func mostUrgentSessionWinsAndTakesTurns() {
        c.apply(event("UserPromptSubmit", "a"), at: start)
        c.apply(event("Stop", "b"), at: start)
        #expect(c.scene(at: start)?.name == "a")
        c.apply(event("PermissionRequest", "b", bash("x")), at: start)
        c.apply(event("PermissionRequest", "c", bash("x")), at: start)
        #expect(c.scene(at: start)?.count == 2)
        #expect(c.scene(at: start)?.name != c.scene(at: start + 4)?.name)
    }

    @Test mutating func backgroundAgentsKeepItWorking() {
        c.apply(event("Stop", "s1", ["background_tasks": [["type": "subagent"]]]), at: start)
        #expect(c.scene(at: start)?.state == .working)
        c.apply(event("Stop", "s1", ["background_tasks": [["type": "shell"]]]), at: start)
        #expect(c.scene(at: start)?.state == .done)
    }

    @Test mutating func doneExpiresButWaitingStays() {
        c.apply(event("Stop", "a"), at: start)
        c.apply(event("PermissionRequest", "b", bash("x")), at: start)
        c.expire(at: start + 601)
        #expect(c.scene(at: start) == ClaudeScene(state: .waiting, name: "b", since: start, tally: [.waiting: 1]))
    }
}

@Suite struct HookTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "glancelet-\(UUID().uuidString)")
    private var file: URL { folder.appending(path: "settings.json") }

    init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

    private static let mine = """
    {
      "zeta": 1.50,
      "path": "a\\/b \\u00e9 \\"q\\"",
      "hooks": {
        "Stop": [
          {
            "hooks": [
              {
                "type": "command",
                "command": "say done"
              }
            ]
          }
        ]
      },
      "alpha": []
    }

    """

    @Test func roundTripRestoresTheFileExactly() throws {
        try Self.mine.write(to: file, atomically: true, encoding: .utf8)
        let hooks = ClaudeHooks(settings: file)
        let backup = try #require(try hooks.install())
        #expect(try String(contentsOf: backup, encoding: .utf8) == Self.mine)
        #expect(hooks.isInstalled)
        let installed = try String(contentsOf: file, encoding: .utf8)
        #expect(installed.contains("say done") && installed.contains("1.50"))
        #expect(try hooks.install() == nil)
        try hooks.remove()
        #expect(!hooks.isInstalled)
        #expect(try String(contentsOf: file, encoding: .utf8) == Self.mine)
    }

    @Test func createsMissingSettings() throws {
        let hooks = ClaudeHooks(settings: file)
        try hooks.install()
        #expect(hooks.isInstalled)
        try hooks.remove()
        #expect(try String(contentsOf: file, encoding: .utf8) == "{}\n")
    }

    @Test func refusesFilesItCannotParse() throws {
        for bad in ["{ // comment\n}", "{\"a\": 1,}", "[]", "{\"hooks\": 3}"] {
            try bad.write(to: file, atomically: true, encoding: .utf8)
            #expect(throws: (any Error).self) { try ClaudeHooks(settings: file).install() }
            #expect(try String(contentsOf: file, encoding: .utf8) == bad)
        }
    }
}

@Suite struct EventServerTests {
    @Test func receivesEventsInOrderAndCleansUp() throws {
        let path = "/tmp/glancelet-\(UUID().uuidString.prefix(8))/e.sock"
        let lock = NSLock()
        nonisolated(unsafe) var got: [Int] = []
        let server = try EventServer(path: path) { e in lock.withLock { got.append(e["n"] as! Int) } }
        #expect(throws: EventServer.Failure.self) { _ = try EventServer(path: path) { _ in } }
        for n in 0..<10 {
            let p = Process(), input = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/nc")
            p.arguments = ["-U", "-w", "1", path]
            p.standardInput = input
            try p.run()
            input.fileHandleForWriting.write(Data("{\"n\":\(n),\"pad\":\"\(String(repeating: "x", count: 300_000))\"}".utf8))
            try input.fileHandleForWriting.close()
            p.waitUntilExit()
            #expect(p.terminationStatus == 0)
        }
        Thread.sleep(forTimeInterval: 0.1)
        #expect(lock.withLock { got } == Array(0..<10))
        server.stop()
        #expect(!FileManager.default.fileExists(atPath: path))
        try? FileManager.default.removeItem(atPath: (path as NSString).deletingLastPathComponent)
    }
}
