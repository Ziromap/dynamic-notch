/// Tab order and how the tabs split around the notch, kept as raw names so they can be saved and tested.
public enum TabLayout {
    /// The saved order, minus tabs that no longer exist, plus new ones at the end.
    public static func order(saved: [String], all: [String]) -> [String] {
        var seen = Set<String>()
        let known = saved.filter { all.contains($0) && seen.insert($0).inserted } // a hand-edited list may repeat
        return known + all.filter { !known.contains($0) }
    }

    /// How many of `count` visible tabs sit left of the camera: as even as possible, but at most 6 there
    /// and 3 on the right (whose side also holds Ajustes, last, and the tab's tools). Both limits are what
    /// fits in the 187 pt beside a 179 pt notch.
    public static func leftCount(_ count: Int) -> Int {
        min(6, max((count + 1) / 2, count - 3))
    }
}

/// Which side of the camera each tab sits on, chosen in Ajustes by dragging.
extension TabLayout {
    /// Visible tabs left and right of the camera, in `order`. The right side holds at most `maxRight`
    /// (it also carries Ajustes and the tab's tools); any extra stays on the left.
    public static func sides(order: [String], right: Set<String>, maxRight: Int = 3,
                             maxLeft: Int = 6) -> (left: [String], right: [String]) {
        var onRight = Array(order.filter(right.contains).prefix(maxRight))
        var onLeft = order.filter { !onRight.contains($0) }
        // Safety net for saved layouts: past 6 the left column overflows, so its last ones cross over.
        while onLeft.count > maxLeft, onRight.count < maxRight { onRight.insert(onLeft.removeLast(), at: 0) }
        return (onLeft, onRight)
    }

    /// The right side before you chose: the even split `leftCount` gave the visible tabs.
    public static func defaultRight(visible: [String]) -> Set<String> {
        Set(visible.dropFirst(leftCount(visible.count)))
    }

    /// Moves `tab` to a side, just before `target` (or last on that side). nil when that side is
    /// already full of visible tabs (3 right, 6 left): refused rather than pushing another tab across.
    public static func move(_ tab: String, toRight: Bool, before target: String?, order: [String],
                            right: Set<String>, visible: Set<String>, maxRight: Int = 3,
                            maxLeft: Int = 6) -> (order: [String], right: Set<String>)? {
        let crossing = right.contains(tab) != toRight
        if crossing, visible.contains(tab) {
            let full = toRight ? right.intersection(visible).count >= maxRight
                               : visible.subtracting(right).count >= maxLeft
            if full { return nil }
        }
        // Dropped on itself: stays where it was (only its side changes, if that was the point).
        if target == tab {
            var right = right
            if toRight { right.insert(tab) } else { right.remove(tab) }
            return (order, right)
        }
        var order = order.filter { $0 != tab }
        if let target, target != tab, let index = order.firstIndex(of: target) {
            order.insert(tab, at: index)
        } else if let last = order.lastIndex(where: { right.contains($0) == toRight && $0 != tab }) {
            order.insert(tab, at: last + 1)
        } else {
            order.append(tab)
        }
        var right = right
        if toRight { right.insert(tab) } else { right.remove(tab) }
        return (order, right)
    }
}
