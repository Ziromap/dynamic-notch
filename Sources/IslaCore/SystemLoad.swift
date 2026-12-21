import Foundation

/// CPU and memory figures from the raw counters macOS gives, kept apart from Mach calls so they can be tested.
public enum SystemLoad {
    /// Share of CPU time spent working between two readings of the (user, system, idle, nice) tick counters.
    public static func cpuUsage(from old: [UInt32], to new: [UInt32]) -> Double? {
        guard old.count == 4, new.count == 4 else { return nil }
        // Counters wrap around at 2³²: the difference in wrapping arithmetic is still right.
        let delta = zip(old, new).map { Double($1 &- $0) }
        let total = delta.reduce(0, +)
        guard total > 0 else { return nil }
        return (delta[0] + delta[1] + delta[3]) / total
    }

    /// "Memory used" as Activity Monitor counts it: app memory (anonymous pages that can't be purged),
    /// wired memory and what the compressor holds. In pages.
    public static func usedPages(anonymous: UInt64, purgeable: UInt64, wired: UInt64, compressed: UInt64) -> UInt64 {
        (anonymous > purgeable ? anonymous - purgeable : 0) + wired + compressed
    }
}
