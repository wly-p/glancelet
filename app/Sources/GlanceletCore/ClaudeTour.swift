import Foundation

/// Sample data for seeing every Claude screen without waiting for the real thing.
public enum ClaudeTour {
    public static let count = 7

    public static func step(_ i: Int, now: Date) -> (screen: ClaudeScreen, usage: ClaudeUsage) {
        let resets = now + 2 * 3600 + 13 * 60
        func usage(_ used: Double) -> ClaudeUsage {
            ClaudeUsage(fiveHour: .init(used: used, resets: resets), week: .init(used: 68, resets: now + 3 * 86400), updated: now)
        }
        func status(_ state: ClaudeScene.State, _ name: String, _ minutes: Double, _ tally: [ClaudeScene.State: Int]) -> ClaudeScreen {
            .status(ClaudeScene(state: state, name: name, since: now - minutes * 60, tally: tally))
        }
        return switch i {
        case 0: (status(.waiting, "重構登入流程", 2, [.waiting: 1, .working: 3, .done: 2]), usage(42))
        case 1: (status(.working, "api-server", 14, [.working: 3, .done: 2]), usage(42))
        case 2: (status(.done, "Fix flaky checkout tests on CI", 5, [.done: 2]), usage(42))
        case 3: (status(.failed, "docs", 1, [.failed: 1, .working: 1, .done: 2]), usage(42))
        case 4: (.usage, usage(42))
        case 5: (.limit(usage(95).limit(at: now)!), usage(95))
        default: (.limit(usage(100).limit(at: now)!), usage(100))
        }
    }
}
