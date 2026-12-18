/// The expanded island's height limits, chosen in Ajustes. Content shorter than `min` gets that height;
/// taller than `max` scrolls.
public struct IslandHeights: Equatable, Sendable {
    public static let minRange: ClosedRange<Double> = 110...200
    public static let maxRange: ClosedRange<Double> = 200...450
    /// So "mínima" and "máxima" never meet: the island always has some room to adapt.
    public static let gap = 40.0
    public static let standard = IslandHeights(exactly: 130, 300)

    public let min: Double
    public let max: Double

    private init(exactly min: Double, _ max: Double) {
        self.min = min
        self.max = max
    }

    /// Any pair (e.g. read from defaults) made valid.
    public init(min: Double, max: Double) {
        self = IslandHeights.standard.with(max: max).with(min: min)
    }

    private static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return range.lowerBound }
        return Swift.min(range.upperBound, Swift.max(range.lowerBound, value))
    }

    /// Moving the minimum up pushes the maximum along when they'd get closer than `gap`.
    public func with(min value: Double) -> IslandHeights {
        let min = Self.clamp(value, Self.minRange)
        return IslandHeights(exactly: min, Self.clamp(Swift.max(max, min + Self.gap), Self.maxRange))
    }

    /// Moving the maximum down pushes the minimum along the same way.
    public func with(max value: Double) -> IslandHeights {
        let max = Self.clamp(value, Self.maxRange)
        return IslandHeights(exactly: Self.clamp(Swift.min(min, max - Self.gap), Self.minRange), max)
    }
}
