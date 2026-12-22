import Foundation

/// The one Claude Code situation worth showing right now.
public struct ClaudeScene: Equatable, Sendable {
    /// Most urgent first.
    public enum State: Int, Sendable { case waiting, failed, working, done }
    public var state: State
    public var name: String
    public var count: Int
    public var index: Int
    /// When the session got into this state.
    public var since: Date
    /// How many sessions are in each state.
    public var tally: [State: Int]

    public init(state: State, name: String, count: Int = 1, index: Int = 0, since: Date = .distantPast, tally: [State: Int] = [:]) {
        self.state = state
        self.name = name
        self.count = count
        self.index = index
        self.since = since
        self.tally = tally
    }
}

/// Follows every Claude Code session from its hook events.
public struct ClaudeSessions: Sendable {
    private struct Session: Sendable {
        var name: String
        var state: ClaudeScene.State?
        var changed: Date
        var seen: Date
        /// Prompts waiting for the user: what is asked, and by which agent.
        var prompts: [String: String] = [:]

        var shown: ClaudeScene.State? { prompts.isEmpty ? state : .waiting }
    }

    private var sessions: [String: Session] = [:]
    public var doneFor: TimeInterval = 600
    private var limited: Date?

    public init() {}

    public var isEmpty: Bool { sessions.isEmpty }

    public mutating func apply(_ event: [String: Any], at now: Date = Date()) {
        guard let id = event["session_id"] as? String, let kind = event["hook_event_name"] as? String else { return }
        if kind == "SessionEnd" { sessions[id] = nil; return }

        var s = sessions[id] ?? Session(name: "", state: nil, changed: now, seen: now)
        s.seen = now
        if let title = event["session_title"] as? String, !title.isEmpty { s.name = title }
        else if s.name.isEmpty, let cwd = event["cwd"] as? String { s.name = (cwd as NSString).lastPathComponent }

        let agent = event["agent_id"] as? String ?? ""
        let before = s.shown
        func finish(_ state: ClaudeScene.State?) { s.prompts = [:]; s.state = state }

        switch kind {
        case "UserPromptSubmit": finish(.working)
        case "PreToolUse":
            // Registered only for the tools that ask the user something.
            s.prompts[Self.key(event, agent)] = agent
        case "PermissionRequest": s.prompts[Self.key(event, agent)] = agent
        case "Notification":
            switch event["notification_type"] as? String {
            case "permission_prompt", "elicitation_dialog", "elicitation_url_dialog":
                if s.prompts.isEmpty { s.prompts["notification"] = agent }
            case "elicitation_complete", "elicitation_response": s.prompts["notification"] = nil
            default: break
            }
        case "PostToolUse", "PostToolUseFailure":
            s.prompts[Self.key(event, agent)] = nil
            if agent.isEmpty { s.state = .working }
        case "PostToolBatch":
            // Everything this agent asked has been answered, even if the input was edited on the way.
            s.prompts = s.prompts.filter { $0.value != agent }
            if agent.isEmpty { s.state = .working }
        case "SubagentStop": s.prompts = s.prompts.filter { $0.value != agent }
        case "Stop":
            let tasks = event["background_tasks"] as? [[String: Any]] ?? []
            finish(tasks.contains { ["subagent", "workflow"].contains($0["type"] as? String) } ? .working : .done)
        case "StopFailure":
            finish(.failed)
            if event["error"] as? String == "rate_limit" { limited = now }
        case "Interrupt": finish(nil)
        default: break
        }
        if !s.prompts.isEmpty { s.state = .working }  // what it goes back to once answered
        if s.shown != before { s.changed = now }
        // Claude answering again means the limit is over.
        if ["PostToolUse", "PostToolBatch", "Stop"].contains(kind) { limited = nil }
        sessions[id] = s
    }

    /// Drops sessions that finished a while ago or went silent without saying goodbye.
    public mutating func expire(at now: Date = Date()) {
        sessions = sessions.filter { _, s in
            let silent = now.timeIntervalSince(s.seen)
            if !s.prompts.isEmpty { return silent < 12 * 3600 }
            if s.state == .working { return silent < 2 * 3600 }
            return silent < doneFor
        }
    }

    /// Whether Claude Code stopped at a usage limit and has not worked since.
    public func hitLimit(at now: Date = Date()) -> Bool { limited.map { now.timeIntervalSince($0) < 5 * 3600 } ?? false }

    /// The most urgent situation, or the most urgent among `wanted` that began less than `age` seconds ago.
    public func scene(at now: Date = Date(), _ wanted: Set<ClaudeScene.State>? = nil, newerThan age: TimeInterval = .infinity) -> ClaudeScene? {
        let all = sessions.values.compactMap { s in s.shown.map { ($0, s) } }
        let states = all.filter { wanted?.contains($0.0) ?? true && now.timeIntervalSince($0.1.changed) < age }
        guard let top = states.map(\.0).min(by: { $0.rawValue < $1.rawValue }) else { return nil }
        let group = states.filter { $0.0 == top }.map(\.1).sorted { ($0.changed, $0.name) > ($1.changed, $1.name) }
        // Several sessions take turns, four seconds each.
        let index = Int(now.timeIntervalSinceReferenceDate / 4) % group.count
        return ClaudeScene(state: top, name: group[index].name, count: group.count, index: index, since: group[index].changed,
                           tally: Dictionary(all.map { ($0.0, 1) }, uniquingKeysWith: +))
    }

    private static func key(_ event: [String: Any], _ agent: String) -> String {
        let input = event["tool_input"].flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys, .fragmentsAllowed]) }
        return "\(agent)|\(event["tool_name"] as? String ?? "")|\(String(decoding: input ?? Data(), as: UTF8.self))"
    }
}
