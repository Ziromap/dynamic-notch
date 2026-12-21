import Foundation

/// AI coding agents' usage, read from the logs they keep on this Mac. Only times, token counts and limits are
/// read: never prompts, answers or file names.
public enum AgentUsage {
    /// One answer from Claude Code: when, which message (answers are logged once per part), tokens.
    public struct Entry: Equatable, Sendable {
        public var time: Date
        public var id: String
        public var tokens: Int
    }

    /// A 5-hour usage block: Claude's limits reset 5 hours after the first message of a block.
    public struct Block: Equatable, Sendable {
        public var start: Date
        public var end: Date
        public var tokens: Int
        public init(start: Date, end: Date, tokens: Int) { self.start = start; self.end = end; self.tokens = tokens }
    }

    /// Codex's own figure for its limit: how much is used and when it resets.
    public struct Limit: Equatable, Sendable {
        public var usedPercent: Double
        public var resets: Date?
        public var windowMinutes: Int?
        public init(usedPercent: Double, resets: Date?, windowMinutes: Int?) {
            self.usedPercent = usedPercent; self.resets = resets; self.windowMinutes = windowMinutes
        }
    }

    nonisolated(unsafe) private static let iso: ISO8601DateFormatter = { // read-only after setup
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        return iso.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    /// Claude Code's answers in one session log (`~/.claude/projects/*/*.jsonl`). Tokens count what was read and
    /// written fresh (input, output, cache writes); cache reads are left out, as they're nearly free.
    public static func claudeEntries(_ log: String) -> [Entry] {
        var entries: [Entry] = []
        for line in log.split(separator: "\n") where line.contains(#""type":"assistant""#) {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let time = date(object["timestamp"] as? String),
                  let message = object["message"] as? [String: Any],
                  let usage = message["usage"] as? [String: Any] else { continue }
            let tokens = ["input_tokens", "output_tokens", "cache_creation_input_tokens"]
                .reduce(0) { $0 + ((usage[$1] as? Int) ?? 0) }
            // Parts of one answer share its message and request ids; a line with neither counts on its own.
            let id = message["id"] == nil && object["requestId"] == nil ? (object["uuid"] as? String ?? UUID().uuidString)
                : (message["id"] as? String ?? "") + "/" + (object["requestId"] as? String ?? "")
            entries.append(Entry(time: time, id: id, tokens: tokens))
        }
        return entries
    }

    /// Answers grouped in 5-hour blocks, oldest first. A block starts at the hour of its first answer and lasts
    /// 5 hours; the next answer after it starts a new one. Each answer counts once.
    public static func blocks(_ entries: [Entry]) -> [Block] {
        var seen = Set<String>(), blocks: [Block] = []
        for entry in entries.sorted(by: { $0.time < $1.time }) where seen.insert(entry.id).inserted {
            if let last = blocks.last, entry.time < last.end {
                blocks[blocks.count - 1].tokens += entry.tokens
            } else {
                let hour = Date(timeIntervalSince1970: (entry.time.timeIntervalSince1970 / 3600).rounded(.down) * 3600)
                blocks.append(Block(start: hour, end: hour + 5 * 3600, tokens: entry.tokens))
            }
        }
        return blocks
    }

    /// Codex's latest limits in one session log (`~/.codex/sessions/…/*.jsonl`): the 5-hour one and the weekly
    /// one, as its token-count events report them. nil when the log has none.
    public static func codexLimits(_ log: String) -> (primary: Limit?, secondary: Limit?)? {
        var latest: (primary: Limit?, secondary: Limit?)?
        for line in log.split(separator: "\n") where line.contains("rate_limits") {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let payload = object["payload"] as? [String: Any],
                  let limits = payload["rate_limits"] as? [String: Any] else { continue }
            let logged = date(object["timestamp"] as? String)
            func limit(_ key: String) -> Limit? {
                guard let raw = limits[key] as? [String: Any], let used = raw["used_percent"] as? Double else { return nil }
                // Newer logs say when it resets; older ones, in how many seconds from the line's time.
                let resets = (raw["resets_at"] as? Double).map { Date(timeIntervalSince1970: $0) }
                    ?? (raw["resets_in_seconds"] as? Double).flatMap { secs in logged.map { $0 + secs } }
                return Limit(usedPercent: used, resets: resets, windowMinutes: raw["window_minutes"] as? Int)
            }
            latest = (limit("primary"), limit("secondary"))
        }
        return latest
    }
}
