import CoreGraphics

/// Decides whether the app in front covers the screen (a full-screen app, video or game),
/// so the island can step aside.
public enum FullScreen {
    public struct Window: Equatable, Sendable {
        public var pid: Int32
        public var owner: String
        public var layer: Int
        public var bounds: CGRect

        public init(pid: Int32, owner: String = "", layer: Int, bounds: CGRect) {
            self.pid = pid; self.owner = owner; self.layer = layer; self.bounds = bounds
        }
    }

    /// The menu bar's own window (Window Server, main-menu level).
    static let menuBarLayer = 24

    /// True when a window of the front app spans the whole screen (borderless games, presentations), or,
    /// in a full-screen space, everything below the notch: there the menu bar is gone, which is what tells
    /// it apart from a maximised window of the same size.
    public static func covers(_ windows: [Window], frontPID: Int32, screen: CGRect) -> Bool {
        let menuBar = windows.contains {
            $0.owner == "Window Server" && $0.layer == menuBarLayer && $0.bounds.intersects(screen)
        }
        return windows.contains { window in
            guard window.pid == frontPID, window.layer >= 0 else { return false }
            if window.bounds.contains(screen) { return true }
            let b = window.bounds
            return !menuBar && b.minX <= screen.minX && b.maxX >= screen.maxX && b.maxY >= screen.maxY
                && b.minY <= screen.minY + 40 // the notch area (32 pt here) may be left black
        }
    }
}
