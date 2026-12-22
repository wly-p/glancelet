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

/// The two things Claude can show.
public enum ClaudePart: String, CaseIterable, Sendable { case status, usage }

/// What may take over the display while another style is on.
public enum ClaudeAlert: String, CaseIterable, Sendable {
    case waiting, done, failed, working, limit

    /// Working is left out: it goes on for so long that little else would be seen.
    public static let usual: Set<ClaudeAlert> = [.waiting, .done, .failed, .limit]
}

/// Status and usage each have their own look.
public struct ClaudeLooks: Equatable, Sendable {
    public var status: ClaudeLook
    public var usage: ClaudeLook

    public init(status: ClaudeLook = .eyes, usage: ClaudeLook = .eyes) {
        self.status = status
        self.usage = usage
    }

    public func draw(_ screen: ClaudeScreen, usage numbers: ClaudeUsage, now: Date) -> Frame {
        let look = switch screen {
        case .status, .idle: status
        case .usage, .limit: usage
        }
        return look.draw(screen, usage: numbers, now: now)
    }
}

public enum ClaudeScreen: Equatable, Sendable {
    case status(ClaudeScene)
    case idle
    case usage
    case limit(ClaudeLimit)

    /// What the Claude style shows: ten seconds of status, then five of usage.
    public static func turn(_ parts: Set<ClaudePart>, scene: ClaudeScene?, hasUsage: Bool, at now: Date) -> ClaudeScreen {
        guard parts.contains(.status) else { return .usage }
        let status = scene.map { ClaudeScreen.status($0) } ?? .idle
        guard parts.contains(.usage), hasUsage, scene?.state != .waiting else { return status }
        let late = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 15) >= 10
        return scene == nil || late ? .usage : status
    }

    /// Whether the Claude style has anything to say, so that it can sit out a rotation.
    public static func hasNews(_ parts: Set<ClaudePart>, scene: ClaudeScene?, hasUsage: Bool) -> Bool {
        parts.contains(.status) && scene != nil || parts.contains(.usage) && hasUsage
    }

    /// What takes over from the chosen style right now, most urgent first.
    public static func interruption(_ sessions: ClaudeSessions, limit: ClaudeLimit?, alerts: Set<ClaudeAlert>, at now: Date) -> ClaudeScreen? {
        if alerts.contains(.waiting), let scene = sessions.scene(at: now, [.waiting]) { return .status(scene) }
        var finished: Set<ClaudeScene.State> = []
        if alerts.contains(.done) { finished.insert(.done) }
        if alerts.contains(.failed) { finished.insert(.failed) }
        if let scene = sessions.scene(at: now, finished, newerThan: 15) { return .status(scene) }
        if alerts.contains(.limit), let limit {
            let slot = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: limit.isOut ? 30 : 60)
            if slot < 15 { return .limit(limit) }
        }
        if alerts.contains(.working), let scene = sessions.scene(at: now, [.working]) { return .status(scene) }
        return nil
    }
}
