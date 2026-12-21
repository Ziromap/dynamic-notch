import CoreGraphics

/// Pure geometry for placing the island. Kept free of AppKit so it can be unit-tested.
public enum NotchGeometry {
    /// Island size on screens without a notch (external monitors, Macs without one): a small pill floating
    /// just under the top edge, like the camera of the newest MacBook Pro. The height includes the gap above it:
    /// a 20 pt pill centred in the 24 pt menu bar, 2 pt clear above and below, shaped like the iPhone's
    /// Dynamic Island (126 × 37 pt, about 3.4 : 1).
    public static let fallbackSize = CGSize(width: 68, height: 22)
    /// The see-through band above the floating pill.
    public static let floatGap: CGFloat = 2

    /// The notch rect in screen coordinates, or nil if the screen has no notch.
    /// `leftWidth` / `rightWidth` are the widths of the usable menu-bar areas on each side of it
    /// (NSScreen.auxiliaryTopLeftArea / auxiliaryTopRightArea).
    public static func notchRect(screenFrame: CGRect, topInset: CGFloat,
                                 leftWidth: CGFloat?, rightWidth: CGFloat?) -> CGRect? {
        guard topInset > 0, let left = leftWidth, let right = rightWidth else { return nil }
        let width = screenFrame.width - left - right
        guard width > 0 else { return nil }
        return CGRect(x: screenFrame.minX + left, y: screenFrame.maxY - topInset,
                      width: width, height: topInset)
    }

    /// The hardware notch can sit a little lower than the menu bar macOS reports (scaled resolutions):
    /// Ajustes lets you add or remove a few points. Grows downwards; the top stays on the screen edge.
    public static let extraHeightRange: ClosedRange<CGFloat> = -2...6

    public static func adjusted(_ notch: CGRect, extraHeight: CGFloat) -> CGRect {
        let extra = min(max(extraHeight, extraHeightRange.lowerBound), extraHeightRange.upperBound)
        return CGRect(x: notch.minX, y: notch.minY - extra, width: notch.width, height: notch.height + extra)
    }

    /// Island rect for a screen without a notch: centered, touching the top edge.
    public static func fallbackRect(screenFrame: CGRect) -> CGRect {
        CGRect(x: screenFrame.midX - fallbackSize.width / 2, y: screenFrame.maxY - fallbackSize.height,
               width: fallbackSize.width, height: fallbackSize.height)
    }

    /// Window frame of `size`, centered on `island` and touching the top of the screen.
    /// Expanded island height: fits its content, between `min` and `max` (past that the content scrolls).
    public static func expandedHeight(content: CGFloat?, chrome: CGFloat, min: CGFloat, max: CGFloat) -> CGFloat {
        Swift.min(max, Swift.max(min, chrome + (content ?? 0)))
    }

    public static func panelFrame(around island: CGRect, size: CGSize, screenFrame: CGRect) -> CGRect {
        CGRect(x: island.midX - size.width / 2, y: screenFrame.maxY - size.height,
               width: size.width, height: size.height)
    }
}
