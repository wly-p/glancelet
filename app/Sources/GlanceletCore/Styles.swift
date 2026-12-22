import AppKit

/// Everything a style may show. Styles are pure functions of this.
public struct Scene: Sendable {
    public var now: Date
    public var system: SystemStats
    public var clock: ClockLook
    public var look: SystemLook
    public var metrics: [Metric]
    public var claude: ClaudeLook
    public var usage: ClaudeUsage

    public init(now: Date = Date(), system: SystemStats = SystemStats(), clock: ClockLook = .numbers, look: SystemLook = .numbers, metrics: [Metric] = Metric.allCases, claude: ClaudeLook = .eyes, usage: ClaudeUsage = ClaudeUsage()) {
        self.now = now
        self.system = system
        self.clock = clock
        self.look = look
        self.metrics = metrics
        self.claude = claude
        self.usage = usage
    }
}

public enum Style: String, CaseIterable, Sendable {
    case clock, system, usage

    public func draw(_ scene: Scene) -> Frame {
        switch self {
        case .clock: scene.clock.draw(scene.now)
        case .system: scene.look.draw(scene.system, metrics: scene.metrics, now: scene.now)
        case .usage: scene.claude.draw(.usage, usage: scene.usage, now: scene.now)
        }
    }

    /// Seconds until the picture is worth drawing again.
    public func interval(_ scene: Scene) -> TimeInterval {
        switch self {
        case .clock: scene.clock.interval(at: scene.now)
        case .system: scene.look.isAnimated ? 0.08 : 0.5
        case .usage: ClaudeLook.interval(.usage)
        }
    }
}

// Rows 0-15 are yellow and 16-63 blue on common panels, so nothing crosses row 16.
