import AppKit

/// Whether the menu bar around the notch is dark. macOS tints the menu bar from the wallpaper, and draws
/// Isla's own menu bar icon light or dark to match: that icon's appearance says what's behind the island,
/// without screen recording.
@MainActor @Observable
final class MenuBarAppearance {
    private(set) var isDark = false
    @ObservationIgnored private var observation: NSKeyValueObservation?
    @ObservationIgnored private weak var observed: NSView?
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var tokens: [NSObjectProtocol] = []

    func start() {
        // Anything that can change what's behind the notch, or recreate the icon's window, reads again.
        let center = NotificationCenter.default, workspace = NSWorkspace.shared.notificationCenter
        tokens = [
            center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.attach() }
            },
            workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.attach() }
            },
            DistributedNotificationCenter.default().addObserver(forName: .init("AppleInterfaceThemeChangedNotification"),
                                                                object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.attach() }
            },
        ]
        attach()
    }

    /// Set by the app: the screen the island is on.
    @ObservationIgnored var islandScreen: () -> NSScreen? = { nil }

    /// Reads the icon on the island's screen (with several screens, each menu bar has its own tint).
    func attach() {
        let windows = NSApp.windows.filter { $0.className.contains("StatusBarWindow") }
        let display = islandScreen()?.displayID
        let icon = windows.first { $0.screen != nil && $0.screen?.displayID == display } ?? windows.first
        guard let view = icon?.contentView else {
            read(NSApp.effectiveAppearance)
            // The icon's window appears a moment after launch: look again a few times, then stop.
            retry?.cancel()
            retry = Task { [weak self] in
                for _ in 0..<10 {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled, let self else { return }
                    if NSApp.windows.contains(where: { $0.className.contains("StatusBarWindow") }) { self.attach(); return }
                }
            }
            return
        }
        retry?.cancel()
        if view !== observed {
            observed = view
            observation = view.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.attach() } // whichever thread it came from
            }
        }
        read(view.effectiveAppearance)
    }

    private func read(_ appearance: NSAppearance) {
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua, .vibrantDark, .vibrantLight]).map {
            $0 == .darkAqua || $0 == .vibrantDark
        } ?? false
        if dark != isDark { isDark = dark }
    }
}
