import Foundation

/// Release versions as GitHub tags them ("v0.17", "0.17.1") compared number by number.
public enum AppVersion {
    /// Whether `latest` is a newer release than `current`. Anything that isn't a version ("dev") is never newer.
    public static func isNewer(_ latest: String, than current: String) -> Bool {
        guard let new = parts(latest), let old = parts(current) else { return false }
        for i in 0..<max(new.count, old.count) {
            let a = i < new.count ? new[i] : 0, b = i < old.count ? old[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    /// "v0.17" → "0.17", for showing.
    public static func clean(_ tag: String) -> String {
        tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
    }

    private static func parts(_ version: String) -> [Int]? {
        let numbers = clean(version).split(separator: ".").map { Int($0) }
        guard !numbers.isEmpty, !numbers.contains(nil) else { return nil }
        return numbers.compactMap { $0 }
    }
}
