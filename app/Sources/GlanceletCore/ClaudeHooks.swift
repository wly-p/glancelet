import Foundation

/// Adds and removes Glancelet's hooks in Claude Code's settings, leaving the rest untouched.
public struct ClaudeHooks {
    public enum Failure: Error { case unreadable, changedMeanwhile }

    private static let marker = "Glancelet/events.sock"

    /// Hands the event to the app if it is running. Prints nothing and always succeeds.
    static let command = #"s="$HOME/Library/Application Support/Glancelet/events.sock"; [ -S "$s" ] && /usr/bin/nc -U -w 1 "$s" >/dev/null 2>&1; exit 0"#

    static let events: [(name: String, matcher: String?)] = [
        ("SessionStart", nil), ("UserPromptSubmit", nil),
        ("PreToolUse", "AskUserQuestion|ExitPlanMode"), ("PermissionRequest", nil), ("Notification", nil),
        ("PostToolUse", nil), ("PostToolUseFailure", nil), ("PostToolBatch", nil), ("SubagentStop", nil),
        ("Stop", nil), ("StopFailure", nil), ("Interrupt", nil), ("SessionEnd", nil),
    ]

    public static var eventNames: [String] { events.map(\.name) }

    private let url: URL

    public init(settings: URL? = nil) {
        let folder = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude")
        url = (settings ?? folder.appending(path: "settings.json")).resolvingSymlinksInPath()
    }

    public var path: String { url.path }

    public var isInstalled: Bool {
        guard let json = try? OrderedJSON(parsing: read()) else { return false }
        return Self.hasHooks(json)
    }

    /// Returns where the previous settings were saved, or nil if nothing had to change.
    @discardableResult public func install() throws -> URL? { try edit { Self.hasHooks($0) ? $0 : Self.adding(to: $0) } }
    @discardableResult public func remove() throws -> URL? { try edit { Self.removingStatusLine(from: Self.removing(from: $0)) } }

    // MARK: Usage limits

    public enum StatusLine: Sendable { case none, ours, other }

    /// Claude Code reports usage limits only to a status line, and there can be just one.
    public var statusLine: StatusLine {
        guard let json = try? OrderedJSON(parsing: read()), let line = json["statusLine"] else { return .none }
        return Self.isOurs(line) ? .ours : .other
    }

    /// Does nothing when another status line is in place.
    @discardableResult public func installStatusLine() throws -> URL? {
        try edit { json in
            guard json["statusLine"] == nil else { return json }
            var json = json
            json["statusLine"] = .object([("type", .string("command")), ("command", .string(Self.command))])
            return json
        }
    }

    @discardableResult public func removeStatusLine() throws -> URL? { try edit(Self.removingStatusLine) }

    private static func isOurs(_ line: OrderedJSON) -> Bool { line["command"]?.text().contains(marker) ?? false }

    private static func removingStatusLine(from json: OrderedJSON) -> OrderedJSON {
        guard let line = json["statusLine"], isOurs(line) else { return json }
        var json = json
        json["statusLine"] = nil
        return json
    }

    /// Other settings may come before or after the hooks.
    private static func hasHooks(_ json: OrderedJSON) -> Bool { json["hooks"] != nil && json["hooks"] == adding(to: json)["hooks"] }

    private func read() throws -> String {
        guard FileManager.default.fileExists(atPath: url.path) else { return "{}" }
        let text = try String(contentsOf: url, encoding: .utf8)
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "{}" : text
    }

    private func edit(_ change: (OrderedJSON) -> OrderedJSON) throws -> URL? {
        let old = try read()
        // Never rewrite a file that is not plain JSON, such as one with comments.
        guard let json = try? OrderedJSON(parsing: old), case .object = json, Self.isValid(old) else { throw Failure.unreadable }
        if let hooks = json["hooks"] { guard case .object = hooks else { throw Failure.unreadable } }
        let new = change(json)
        guard new != json else { return nil }
        let text = new.text() + "\n"
        guard Self.isValid(text) else { throw Failure.unreadable }

        let files = FileManager.default
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var backup: URL?
        var permissions: Any = 0o600
        if files.fileExists(atPath: url.path) {
            permissions = try files.attributesOfItem(atPath: url.path)[.posixPermissions] ?? permissions
            let stamp = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate, .withTime])
            let copy = url.appendingPathExtension("glancelet-backup-\(stamp)-\(UUID().uuidString.prefix(4))")
            try files.copyItem(at: url, to: copy)
            backup = copy
        }
        guard try read() == old else { throw Failure.changedMeanwhile }
        try Data(text.utf8).write(to: url, options: .atomic)
        try files.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
        return backup
    }

    private static func isValid(_ text: String) -> Bool {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) is [String: Any]
    }

    static func adding(to json: OrderedJSON) -> OrderedJSON {
        var json = removing(from: json)
        var hooks = json["hooks"] ?? .object([])
        for event in events {
            let hook = OrderedJSON.object([("type", .string("command")), ("command", .string(command)), ("timeout", .raw("5"))])
            var group: [(key: String, value: OrderedJSON)] = [("hooks", .array([hook]))]
            if let matcher = event.matcher { group.insert(("matcher", .string(matcher)), at: 0) }
            hooks[event.name] = .array((hooks[event.name]?.items ?? []) + [.object(group)])
        }
        json["hooks"] = hooks
        return json
    }

    static func removing(from json: OrderedJSON) -> OrderedJSON {
        guard case let .object(events)? = json["hooks"] else { return json }
        var json = json
        var touched = false
        let kept = events.compactMap { name, value -> (key: String, value: OrderedJSON)? in
            guard let groups = value.items else { return (name, value) }
            let rest = groups.compactMap { group -> OrderedJSON? in
                guard let hooks = group["hooks"]?.items else { return group }
                let others = hooks.filter { !($0["command"]?.text().contains(marker) ?? false) }
                if others.count == hooks.count { return group }
                touched = true
                guard !others.isEmpty else { return nil }
                var group = group
                group["hooks"] = .array(others)
                return group
            }
            return rest.isEmpty && !groups.isEmpty ? nil : (name, .array(rest))
        }
        guard touched else { return json }
        json["hooks"] = kept.isEmpty ? nil : .object(kept)
        return json
    }
}
