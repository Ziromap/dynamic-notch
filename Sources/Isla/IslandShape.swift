import SwiftUI

/// The island's outline. Corner radii are derived from the *current* (animated) height, so the shape is
/// round at every frame of the spring instead of only once the radius animation catches up.
/// Grown out of the notch it also gets small concave "ears" at the top, like the MacBook's notch.
struct IslandShape: Shape {
    /// Height of the collapsed island (the notch). At this height the outline matches the notch exactly.
    let baseHeight: CGFloat
    /// Leaves out the top edge (along the screen's edge): for drawing the outline.
    var open = false
    /// Floating pill (no notch): this see-through band at the top, then a capsule that grows into a
    /// rounded card with every corner round, nothing joined to the screen's edge.
    var gap: CGFloat = 0

    static let maxEar: CGFloat = 10

    /// Reaches full size after a few points of growth, so the 10 % hover already blends into the bezel.
    static func ear(height: CGFloat, base: CGFloat) -> CGFloat {
        min(maxEar, max(0, (height - base) * 1.2))
    }

    func path(in rect: CGRect) -> Path {
        if gap > 0 {
            let body = CGRect(x: rect.minX, y: rect.minY + gap, width: rect.width, height: max(0, rect.height - gap))
            let grown = max(0, rect.height - baseHeight)
            let radius = min(body.height / 2, (baseHeight - gap) / 2 + grown * 0.35, 34)
            return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: body)
        }
        let grown = max(0, rect.height - baseHeight)
        let ear = Self.ear(height: rect.height, base: baseHeight)
        let bottom = min(10 + grown * 0.35, 34, (rect.width - 2 * ear) / 2, rect.height / 2)
        let left = rect.minX + ear, right = rect.maxX - ear

        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: left, y: rect.minY + ear), control: CGPoint(x: left, y: rect.minY))
        p.addLine(to: CGPoint(x: left, y: rect.maxY - bottom))
        p.addCurve(to: CGPoint(x: left + bottom, y: rect.maxY),
                   control1: CGPoint(x: left, y: rect.maxY - bottom * 0.45),
                   control2: CGPoint(x: left + bottom * 0.45, y: rect.maxY))
        p.addLine(to: CGPoint(x: right - bottom, y: rect.maxY))
        p.addCurve(to: CGPoint(x: right, y: rect.maxY - bottom),
                   control1: CGPoint(x: right - bottom * 0.45, y: rect.maxY),
                   control2: CGPoint(x: right, y: rect.maxY - bottom * 0.45))
        p.addLine(to: CGPoint(x: right, y: rect.minY + ear))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: right, y: rect.minY))
        if !open { p.closeSubpath() }
        return p
    }
}
