import Testing
@testable import IslaCore

@Test func savedOrderKeepsKnownTabsAndAppendsNewOnes() {
    #expect(TabLayout.order(saved: ["b", "gone", "a"], all: ["a", "b", "c"]) == ["b", "a", "c"])
    #expect(TabLayout.order(saved: [], all: ["a", "b"]) == ["a", "b"])
    #expect(TabLayout.order(saved: ["a", "a"], all: ["a", "b"]) == ["a", "b"])
}

@Test func tabsSplitEvenlyWithinWhatFitsBesideTheNotch() {
    #expect((1...9).map(TabLayout.leftCount) == [1, 1, 2, 2, 3, 3, 4, 5, 6])
    for count in 1...9 { #expect(count - TabLayout.leftCount(count) <= 3 && TabLayout.leftCount(count) <= 6) }
}

@Test func sidesKeepOrderAndCapTheRight() {
    let order = ["a", "b", "c", "d", "e"]
    let sides = TabLayout.sides(order: order, right: ["b", "c", "d", "e"])
    #expect(sides.right == ["b", "c", "d"] && sides.left == ["a", "e"])
    #expect(TabLayout.defaultRight(visible: ["a", "b", "c", "d"]) == ["c", "d"])
}

@Test func dragMovesBetweenSides() {
    let order = ["a", "b", "c", "d"]
    let all = Set(order)
    // b goes right, before d
    let moved = TabLayout.move("b", toRight: true, before: "d", order: order, right: ["d"], visible: all)
    #expect(moved?.order == ["a", "c", "b", "d"] && moved?.right == ["b", "d"])
    // d goes left, last on the left side (after b)
    let left = TabLayout.move("d", toRight: false, before: nil, order: order, right: ["c", "d"], visible: all)
    #expect(left?.order == ["a", "b", "d", "c"] && left?.right == ["c"])
    // right is full: refused
    #expect(TabLayout.move("a", toRight: true, before: nil, order: order, right: ["b", "c", "d"], visible: all) == nil)
    // a hidden tab may still be parked on the right
    #expect(TabLayout.move("a", toRight: true, before: nil, order: order, right: ["b", "c", "d"], visible: ["b", "c", "d"]) != nil)
}

@Test func leftSideHoldsSixAndSelfDropIsANoOp() {
    let order = ["a", "b", "c", "d", "e", "f", "g", "h", "i"]
    let all = Set(order)
    // 6 left, 3 right: nothing more fits on the left
    #expect(TabLayout.move("g", toRight: false, before: nil, order: order, right: ["g", "h", "i"], visible: all) == nil)
    #expect(TabLayout.move("b", toRight: false, before: "b", order: order, right: ["g", "h", "i"], visible: all)?.order == order)
    // a saved layout with 7 on the left shows 6 there
    #expect(TabLayout.sides(order: order, right: ["h", "i"]).left.count == 6)
}
