import Foundation

/// How much of the claude.ai usage limits is spent, as Claude Code last reported it.
public struct ClaudeUsage: Equatable, Codable, Sendable {
    public struct Window: Equatable, Codable, Sendable {
        /// 0 to 100.
        public var used: Double
        public var resets: Date
        var session: String

        public init(used: Double, resets: Date, session: String = "") {
            self.used = used
            self.resets = resets
            self.session = session
        }
    }

    public var fiveHour: Window?
    public var week: Window?
    public var updated: Date

    public init(fiveHour: Window? = nil, week: Window? = nil, updated: Date = .distantPast) {
        self.fiveHour = fiveHour
        self.week = week
        self.updated = updated
    }

    public var isEmpty: Bool { fiveHour == nil && week == nil }

    /// Takes the limits out of what Claude Code sends to a status line.
    public mutating func apply(_ status: [String: Any], at now: Date = Date()) {
        guard let limits = status["rate_limits"] as? [String: Any] else { return }
        let session = status["session_id"] as? String ?? ""
        func merge(_ old: Window?, _ key: String) -> Window? {
            guard let w = limits[key] as? [String: Any], let used = w["used_percentage"] as? Double, let resets = w["resets_at"] as? Double else { return old }
            let new = Window(used: min(100, max(0, used)), resets: Date(timeIntervalSince1970: resets), session: session)
            guard new.resets > now else { return old }
            guard let old, old.resets > now, old.session != session else { return new }
            // An idle session repeats the numbers it last saw, which can only be too low or too old.
            if abs(new.resets.timeIntervalSince(old.resets)) < 120 { return new.used >= old.used ? new : old }
            return new.resets > old.resets ? new : old
        }
        let before = (fiveHour, week)
        fiveHour = merge(fiveHour, "five_hour")
        week = merge(week, "seven_day")
        if fiveHour?.session == session || week?.session == session || before != (fiveHour, week) { updated = now }
    }

    /// Without the windows that have started over since.
    public func current(at now: Date) -> ClaudeUsage {
        var u = self
        if let w = fiveHour, w.resets <= now { u.fiveHour = nil }
        if let w = week, w.resets <= now { u.week = nil }
        return u
    }

    /// The limit worth warning about. `hit` tells that Claude Code stopped because of one.
    public func limit(at now: Date, hit: Bool = false) -> ClaudeLimit? {
        let u = current(at: now)
        let windows = [u.fiveHour.map { ("5h", $0) }, u.week.map { ("Week", $0) }].compactMap { $0 }
        // With several spent, the one that takes longest to come back is what counts.
        if let spent = windows.filter({ $0.1.used >= 100 }).max(by: { $0.1.resets < $1.1.resets }) {
            return ClaudeLimit(isOut: true, label: spent.0, window: spent.1)
        }
        let top = windows.filter { $0.1.used >= 90 }.max { $0.1.used < $1.1.used }
        if hit { return ClaudeLimit(isOut: true, label: top?.0, window: top?.1) }
        return top.map { ClaudeLimit(isOut: false, label: $0.0, window: $0.1) }
    }
}

public struct ClaudeLimit: Equatable, Sendable {
    public var isOut: Bool
    public var label: String?
    public var window: ClaudeUsage.Window?
}

/// What the Claude screens go through while a session is active.
public enum ClaudeContent: String, CaseIterable, Sendable { case status, usage, turns }

public enum ClaudeScreen: Equatable, Sendable {
    case status(ClaudeScene)
    case usage
    case limit(ClaudeLimit)

    /// What Claude has to show right now, or nil to leave the display to the other styles.
    public static func choose(_ scene: ClaudeScene?, limit: ClaudeLimit?, hasUsage: Bool, content: ClaudeContent, at now: Date) -> ClaudeScreen? {
        // Nothing may hide that Claude is waiting.
        if let scene, scene.state == .waiting { return .status(scene) }
        let t = now.timeIntervalSinceReferenceDate
        if let limit, t.truncatingRemainder(dividingBy: limit.isOut ? 30 : 60) < 15 { return .limit(limit) }
        guard let scene else { return nil }
        let usage = switch content {
        case .status: false
        case .usage: true
        case .turns: t.truncatingRemainder(dividingBy: 15) >= 10
        }
        return usage && hasUsage ? .usage : .status(scene)
    }
}
