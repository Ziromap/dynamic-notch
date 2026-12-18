import Testing
@testable import IslaCore

@Test func heightsStayInRangeAndApart() {
    let h = IslandHeights.standard
    #expect(h.with(min: 200) == IslandHeights(min: 200, max: 300))
    #expect(h.with(min: 290).min == 200) // clamped to its range
    #expect(h.with(max: 200).min == 130 && h.with(max: 160).max == 200)
    let pushed = h.with(max: 300).with(min: 200).with(max: 210) // max down pushes min below it
    #expect(pushed.max == 210 && pushed.min == 170)
    let up = IslandHeights(min: 110, max: 200).with(min: 180) // min up pushes max
    #expect(up.min == 180 && up.max == 220)
}

@Test func garbageFromDefaultsBecomesValid() {
    let h = IslandHeights(min: .nan, max: 9999)
    #expect(IslandHeights.minRange.contains(h.min) && h.max == 450 && h.max - h.min >= IslandHeights.gap)
    #expect(IslandHeights(min: 0, max: 0) == IslandHeights(min: 110, max: 200))
}
