import Foundation

/// Something limpieza-mac.sh can delete: caches and leftovers that apps recreate on their own.
public struct CleanupItem: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var bytes: Int64
    public var detail: String
    /// Its app is open: the script skips it until you close the app.
    public var appOpen: Bool

    public init(id: String, name: String, bytes: Int64, detail: String, appOpen: Bool) {
        self.id = id; self.name = name; self.bytes = bytes; self.detail = detail; self.appOpen = appOpen
    }
}

public enum Cleanup {
    /// The weekly reminder only speaks up for at least this much.
    public static let worthIt: Int64 = 100 * 1_048_576
    public static let week: TimeInterval = 7 * 86400

    /// `limpieza-mac.sh scan` prints one `id|name|bytes|detail|app_open(0/1)` line per item.
    public static func parse(scan output: String) -> [CleanupItem] {
        output.split(separator: "\n").compactMap { line in
            let f = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard f.count == 5, !f[0].isEmpty, let bytes = Int64(f[2]) else { return nil }
            return CleanupItem(id: f[0], name: f[1], bytes: bytes, detail: f[3], appOpen: f[4] == "1")
        }
    }

    /// What a clean would free now: items whose app is closed.
    public static func cleanable(_ items: [CleanupItem]) -> Int64 {
        items.filter { !$0.appOpen }.reduce(0) { $0 + $1.bytes }
    }

    /// When the weekly check is next due (now if it never ran).
    public static func nextCheck(after last: Date?, now: Date) -> Date {
        guard let last else { return now }
        return Swift.max(now, last.addingTimeInterval(week))
    }
}
