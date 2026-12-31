import AppKit
import Carbon.HIToolbox
import IslaCore
import ServiceManagement
import SwiftUI

@main
struct IslaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            Button(tr("Ajustes…", "Settings…")) { delegate.showSettings() }
                .keyboardShortcut(",")
            LoginItemToggle(notes: false)
            Divider()
            Button(tr("Salir de Dynamic Notch", "Quit Dynamic Notch")) { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(nsImage: menuBarIcon).accessibilityLabel("Dynamic Notch")
        }
    }
}

/// The app icon reduced to a menu bar glyph: a screen with the island hanging from its top edge.
/// A template image, so macOS tints it for light, dark and Liquid Glass menu bars.
private let menuBarIcon: NSImage = {
    let image = NSImage(size: NSSize(width: 16, height: 16), flipped: true) { _ in // square, like the app icon
        NSColor.black.set()
        let screen = NSBezierPath(roundedRect: NSRect(x: 0.75, y: 0.75, width: 14.5, height: 14.5), xRadius: 4.5, yRadius: 4.5)
        screen.lineWidth = 1.5
        screen.stroke()
        NSBezierPath(roundedRect: NSRect(x: 4.5, y: 0, width: 7, height: 4.5), xRadius: 2, yRadius: 2).fill()
        NSRect(x: 4.5, y: 0, width: 7, height: 2).fill() // flat top, flush with the edge
        return true
    }
    image.isTemplate = true
    return image
}()

/// "Abrir al iniciar sesión": macOS's own login items (System Settings › General › Login Items).
/// Only for the packaged app: a bare `swift run` binary has nothing for macOS to launch.
enum LoginItem {
    /// Fallback when macOS refuses SMAppService (see `enable`): a classic per-user launch agent that opens the
    /// app by its bundle id at login. Removed when you turn the switch off.
    static let agent = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/LaunchAgents/local.isla.login.plist")
    /// shortcut: the file existing is taken as on; turning off its entry in System Settings › Allow in the
    /// Background isn't visible to the app. Upgrade if BTM ever offers a way to read it.
    static var usesAgent: Bool { FileManager.default.fileExists(atPath: agent.path) }
    static var isOn: Bool { SMAppService.mainApp.status == .enabled || usesAgent }
    static var needsApproval: Bool { !usesAgent && SMAppService.mainApp.status == .requiresApproval }

    /// A record left by an older copy (Isla.app, before the rename) keeps the same identifier pointing at an
    /// app that no longer exists; macOS answers "Operation not permitted" to this copy and won't let it clear
    /// that record either. Then the launch agent does the job.
    /// `respectingUser` (first launch, nobody asked): only register; never clear a record or add the agent,
    /// since that could undo turning it off in System Settings.
    static func enable(respectingUser: Bool = false) throws {
        if respectingUser {
            guard !usesAgent else { return try writeAgent() } // already on the agent: keep it pointing at this copy
            return try SMAppService.mainApp.register()
        }
        if registered() { return }
        // Don't throw away an approval the user already gave: only clear a record that isn't waiting on them.
        if SMAppService.mainApp.status != .requiresApproval { try? SMAppService.mainApp.unregister() }
        if registered() { return }
        try writeAgent()
    }

    /// Registered the normal way; then the agent goes, or both would open the app at login.
    private static func registered() -> Bool {
        guard (try? SMAppService.mainApp.register()) != nil else { return false }
        let status = SMAppService.mainApp.status
        guard status == .enabled || status == .requiresApproval else { return false }
        try? FileManager.default.removeItem(at: agent)
        return true
    }

    static func disable() throws {
        if usesAgent { try FileManager.default.removeItem(at: agent) }
        if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
            try SMAppService.mainApp.unregister()
        }
    }

    private static func writeAgent() throws {
        let plist: [String: Any] = ["Label": "local.isla.login",
                                    // This copy, not whichever LaunchServices picks (a build or DMG copy).
                                    "ProgramArguments": ["/usr/bin/open", Bundle.main.bundlePath],
                                    // Shown as Dynamic Notch (not "open") in System Settings and the notification.
                                    "AssociatedBundleIdentifiers": ["local.isla"],
                                    "RunAtLoad": true]
        try FileManager.default.createDirectory(at: agent.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: agent, options: .atomic)
    }
}

/// The switch, in Ajustes and in the menu bar menu. `notes`: explain approval or failure (not in the menu,
/// where a long line has no room).
struct LoginItemToggle: View {
    var notes = true
    @State private var enabled = LoginItem.isOn
    @State private var approval = LoginItem.needsApproval
    @State private var failed = false
    /// macOS's own reason, shown under the note so a failure can be diagnosed.
    @State private var reason = ""

    var body: some View {
        let toggle = Toggle(isOn: Binding(get: { notes ? enabled || approval : LoginItem.isOn || LoginItem.needsApproval },
                                          set: { wanted in
            // The menu's check mark can be stale: flip what macOS really has, not what the menu showed.
            let on = notes ? wanted : !(LoginItem.isOn || LoginItem.needsApproval)
            var ok = true
            reason = ""
            do { try on ? LoginItem.enable() : LoginItem.disable() } catch { ok = false; reason = error.localizedDescription }
            refresh()
            ok = ok && (on ? (enabled || approval) : !enabled)
            if ok { UserDefaults.standard.set(!on, forKey: "loginItemOff") }
            failed = !ok
            if failed && reason.isEmpty { reason = "status \(SMAppService.mainApp.status.rawValue)" }
            if approval && on { SMAppService.openSystemSettingsLoginItems() }
        })) { Text(tr("Abrir al iniciar sesión", "Open at login")).frame(maxWidth: .infinity, alignment: .leading) }
        .disabled(Bundle.main.bundleIdentifier == nil)
        if notes {
            VStack(alignment: .leading, spacing: 6) {
                toggle
                if approval || failed {
                    Text(approval
                         ? tr("Falta tu aprobación: activa Dynamic Notch en Ajustes del Sistema › General › Ítems de inicio.",
                              "Needs your approval: turn on Dynamic Notch in System Settings › General › Login Items.")
                         : tr("macOS no dejó cambiarlo. Prueba de nuevo o cámbialo en Ajustes del Sistema › General › Ítems de inicio (Abrir al iniciar sesión o Permitir en segundo plano).",
                              "macOS didn’t allow the change. Try again, or change it in System Settings › General › Login Items (Open at Login or Allow in the Background).")
                         + (approval || reason.isEmpty ? "" : " (\(reason))"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.orange.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .onAppear(perform: refresh) // it can change in System Settings while the app runs
        } else {
            toggle.onAppear(perform: refresh)
        }
    }

    private func refresh() {
        enabled = LoginItem.isOn
        approval = LoginItem.needsApproval
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let panel = IslandPanel()
    private let keys = KeyPanel()
    /// No notch: the floating pill's see-through band above it (0 under a notch). Set by layout().
    private var gap: CGFloat = 0
    /// The notch (or fallback pill) in screen coordinates, set by layout().
    private var notch = NSRect.zero
    private let model = IslandModel()
    func showSettings() { model.showSettings() }

    /// Opening Isla again (Spotlight, Launchpad, Applications) while it runs shows Ajustes: the usual way
    /// back into a menu bar app whose icon macOS hid behind the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory) // no Dock icon; set before launch finishes so it never flashes
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // swift run has no bundle, so no icon: borrow the repo's, so Acerca de shows it in QA captures.
        if Bundle.main.bundleIdentifier == nil, let icon = NSImage(contentsOfFile: "Resources/AppIcon.icns") {
            NSApp.applicationIconImage = icon
        }
        // The language menu opens in its own window: keep the island open under it.
        let center = NotificationCenter.default
        center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [model] _ in
            MainActor.assumeIsolated { model.menuOpened() }
        }
        center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [model] _ in
            MainActor.assumeIsolated { model.menuClosed() }
        }
        // A Herramientas copy (a picked HEX, a result) is ours: it doesn't land in Portapapeles as if you copied it.
        model.tools.didCopy = { [weak model] count in model?.lastChangeCount = count }
        model.tools.pickEnded = { [weak model] in model?.colorPickEnded() }
        model.shelf.onIdle = { [weak model] in model?.shelfIdle() }
        // QA hooks: open the island in a given state for screenshots.
        let env = QA.env
        if env["ISLA_EXPANDED"] != nil { model.expanded = true }
        if let tab = env["ISLA_TAB"].flatMap(IslandTab.init(rawValue:)), model.visibleTabs.contains(tab) || tab == .settings {
            model.tab = tab
            // Again once launch settles: music already playing on the Mac would otherwise take the island.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.model.tab = tab }
        }
        if env["ISLA_STOPWATCH"] != nil { model.toggleStopwatch() }
        if env["ISLA_TIMER"] != nil { model.startTimer(minutes: 5) }
        if let state = env["ISLA_FOCUS"] { model.demoFocus(state) }
        if env["ISLA_MUSIC"] != nil { model.media.demo() }
        if env["ISLA_OTHER"] != nil { model.media.other.demo() } // Música with an app that isn't Music or Spotify
        if let minutes = env["ISLA_AWAKE"].flatMap(Double.init) { model.awake.start(for: minutes * 60) }
        if env["ISLA_AI"] != nil { model.agents.demo() } // with ISLA_PERF; turn the section on with defaults
        if env["ISLA_PERF"] != nil { model.performance.demo() } // made-up apps: captures never show what's running
        if env["ISLA_ARRANGE"] != nil, env["ISLA_TAB"] == "battery" { model.arrangingSections = true } // Sistema as a list to drag into order
        if env["ISLA_LYRICS"] != nil { model.lyrics = true } // saved in "lyrics": delete it afterwards
        if env["ISLA_LYRICS"] != nil, let now = model.media.nowPlaying { model.lyricsStore.demo(for: now) } // with ISLA_MUSIC
        if let theme = env["ISLA_THEME"].flatMap(IslandTheme.init(rawValue:)) { // QA: a theme, for this run only
            let saved = UserDefaults.standard.object(forKey: "theme")
            model.theme = theme
            UserDefaults.standard.set(saved, forKey: "theme") // the saved choice stays as it was
        }
        if env["ISLA_COVERS"] != nil { // QA: the album view, for this run only
            let saved = UserDefaults.standard.object(forKey: "coverFlow")
            model.coverFlow = true
            UserDefaults.standard.set(saved, forKey: "coverFlow")
        }
        if env["ISLA_CLIPBOARD"] != nil { // QA: sample copies, without reading the real clipboard
            for text in [tr("Nota de la reunión", "Meeting notes"), "https://forum.example/notch-tips",
                         tr("Hola equipo,\nos comparto el resumen de la semana.\nRevisen los puntos pendientes.",
                            "Hi team,\nhere is this week's summary.\nPlease review the open items.")] {
                _ = model.clipboard.add(.text(text))
            }
            if let pick = env["ISLA_CLIPBOARD"], pick.hasPrefix("pick") { // "pick" or "pick:query": the search, without the keyboard
                for text in ["#1D4ED8", tr("Factura 2026-118", "Invoice 2026-118"), "npm run build",
                             tr("Gracias, quedo atento a tus comentarios.", "Thanks, looking forward to your comments.")] {
                    if let item = model.clipboard.add(.text(text)), text.hasPrefix("#") { model.togglePin(item) }
                }
                model.demoPick(String(pick.dropFirst(5)))
            }
        }
        if let tools = env["ISLA_TOOLS"] { // QA, nothing saved: calculator (examples), result, colors
            // calculator, result, number, colors, palette, dates, dates-result, qr
            let mode: ToolsModel.Mode = tools.hasPrefix("dates") ? .dates : tools == "qr" ? .qr
                : ["colors", "palette"].contains(tools) ? .colors : .calculator
            model.tools.demo(mode, result: ["result", "palette", "dates-result"].contains(tools))
        }
        if let note = env["ISLA_NOTE"] { model.notes.draft = note } // QA: saved under "quickNote"; delete it after
        if let mode = env["ISLA_CALENDAR"] { model.calendar.demo(filtered: mode == "filter", writing: mode.contains("add")) }
        if env["ISLA_STORAGE"] != nil { model.storage.demo() } // QA: a sample cleanup list, no script run
        if let files = env["ISLA_SHELF"] { // QA: shelve these paths (":"-separated) for screenshots
            model.shelf.add(files.split(separator: ":").map { URL(fileURLWithPath: String($0)) })
        }
        // QA: the first n shelved files selected, to capture the selection bar.
        if let n = env["ISLA_SHELF_SELECT"].flatMap(Int.init) { model.shelf.selected = Set(model.shelf.shelf.items.prefix(n)) }
        // QA: converts the selection to that format, as the Convertir menu does (copies go to the app's Conversions folder).
        if let ext = env["ISLA_SHELF_CONVERT"], let kind = ext == "pdf" ? .images : FileConversion.kind(of: ext) {
            Task { try? await Task.sleep(for: .seconds(3)); model.shelf.convertSelected(kind, to: ext) } // after the island is up
        }
        if env["ISLA_SETTINGS"] != nil { showSettings() } // QA: the island open on Ajustes
        // First launch: a short welcome. Never under the QA hooks (they set up their own scene), except
        // ISLA_WELCOME, which forces it.
        if env["ISLA_WELCOME"] != nil || (!UserDefaults.standard.bool(forKey: "welcomeShown")
                                          && !env.keys.contains(where: { $0.hasPrefix("ISLA_") })) {
            model.showWelcome()
        }
        if env["ISLA_PEEK"] != nil { model.peeking = true } // QA: the closed island grown, as under the pointer
        if let at = env["ISLA_CLICK"].flatMap(Double.init) { // promo video: grows under a pointer, then a click opens it
            Task { [model] in
                try? await Task.sleep(for: .seconds(0.3))
                if model.alert != nil { model.clearAlert(); model.expanded = false } // the demo meeting's alert: start closed
                try? await Task.sleep(for: .seconds(max(0, at - 0.3)))
                model.clearAlert()
                model.peeking = true
                try? await Task.sleep(for: .seconds(0.8))
                model.clearAlert()
                // With ISLA_TAB it opens that tab, not the live activity's, and closes after ISLA_CLICK_HOLD seconds.
                if let tab = env["ISLA_TAB"].flatMap(IslandTab.init(rawValue:)) {
                    model.peek(tab, for: env["ISLA_CLICK_HOLD"].flatMap(Double.init) ?? 6)
                } else { model.click() }
                try? await Task.sleep(for: .seconds(1))
                model.peeking = false // the pointer moves away, so the closed island is back to its size
            }
        }
        if env["ISLA_DROP"] != nil { model.drop = .airdrop } // QA: the drop zones, as while dragging
        if let at = env["ISLA_COPIED"].flatMap(Double.init) { // promo video: "Copiado" on a card, clipboard untouched
            Task { [model] in
                try? await Task.sleep(for: .seconds(at))
                model.justCopied = model.clipboard.items.dropFirst().first?.id
                try? await Task.sleep(for: .seconds(1.6))
                model.justCopied = nil
            }
        }
        if let at = env["ISLA_DRAG"].flatMap(Double.init), let file = env["ISLA_DRAG_FILE"] { // promo video: a file dragged in
            Task { [model] in
                try? await Task.sleep(for: .seconds(at))
                model.clearAlert()
                model.dragEntered()
                model.drop = .airdrop // over AirDrop first, then onto the shelf
                try? await Task.sleep(for: .seconds(1.0))
                model.drop = .shelf
                try? await Task.sleep(for: .seconds(0.9))
                model.drop = nil
                model.shelf.add([URL(fileURLWithPath: file)])
                model.select(.shelf)
                guard let hold = env["ISLA_DRAG_HOLD"].flatMap(Double.init) else { return }
                try? await Task.sleep(for: .seconds(hold))
                model.expanded = false
                try? await Task.sleep(for: .seconds(0.4)) // closed: off the shelf again, so a looped video ends as it began
                model.shelf.remove(URL(fileURLWithPath: file).standardizedFileURL) // the shelf keeps standardized URLs
            }
        }
        if let scene = env["ISLA_PROMO"] { model.playPromo(scene) } // promo video: one scripted scene
        if env["ISLA_CYCLE"] != nil { // QA: opens and closes every 2 s to check the animation
            Task { [model] in
                while true { try? await Task.sleep(for: .seconds(2)); model.expanded.toggle() }
            }
        }
        if let seconds = env["ISLA_TOUR"].flatMap(Double.init) { // README: every tab in turn (never Espejo: camera)
            // ISLA_TOUR_TABS: these tabs only, in this order; "shelf:2" stays two turns.
            let order = env["ISLA_TOUR_TABS"]?.split(separator: ",").flatMap { item -> [IslandTab] in
                let part = item.split(separator: ":")
                guard let tab = IslandTab(rawValue: String(part[0])) else { return [] }
                return Array(repeating: tab, count: part.count > 1 ? Int(part[1]) ?? 1 : 1)
            }
            Task { [model] in
                var step = -1
                while true {
                    try? await Task.sleep(for: .seconds(seconds))
                    let row = (model.rowSides.left + model.rowSides.right).filter { $0 != .mirror }
                    let next: IslandTab
                    if let order, !order.isEmpty { step = (step + 1) % order.count; next = order[step] }
                    else { next = row.firstIndex(of: model.tab).map { row[($0 + 1) % row.count] } ?? row[0] }
                    model.clearAlert() // the demo meeting's alert would cover every tab
                    model.expanded = true
                    model.select(next)
                }
            }
        }
        let pods = DeviceBattery(id: "demo", name: "AirPods Pro", kind: "Headphones", left: 100, right: 95, caseLevel: 56)
        let demoDelay = env["ISLA_DEMO_DELAY"].flatMap(Double.init) ?? 0 // README: time to start recording first
        DispatchQueue.main.asyncAfter(deadline: .now() + demoDelay) { [model] in
            switch env["ISLA_DEMO"] {
            case "airpods": model.handle(.deviceConnected(pods))
            case "charging": model.handle(.chargerConnected(percent: 97))
            case "battery":
                // ISLA_CHARGE=seconds: starts unplugged, then the chargers go in (promo video).
                guard let at = env["ISLA_CHARGE"].flatMap(Double.init) else { model.power.demo(); break }
                model.power.demo(charging: false)
                Task { [model] in
                    try? await Task.sleep(for: .seconds(at))
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { model.power.demo(charging: true) }
                }
            case "low": model.handle(.deviceLow(pods, percent: 15))
            case "volume": // the volume keys pressed a few times, without touching the Mac's volume
                Task { [model] in
                    for level in [50, 56, 62, 69, 75, 81, 75, 69] {
                        try? await Task.sleep(for: .seconds(0.25))
                        model.show(.volume(level), for: 1.5)
                    }
                }
            case "camera": model.show(.inUse(camera: true, mic: true), for: 30)
            case "mic": model.show(.inUse(camera: false, mic: true), for: 30)
            default: break
            }
        }
        model.onHoverExpandedChange = { [weak self] open in self?.setKeyboardFocus(open) }
        model.onExitWatch = { [weak self] on in self?.panel.acceptsMouseMovedEvents = on }
        panel.allowsKey = { [weak model] in
            guard let model, env["ISLA_CLIPBOARD"]?.hasPrefix("pick") != true,
                  env["ISLA_PROMO"] == nil else { return false }
            return model.expanded && !model.hiddenForFullScreen
        }
        if let seconds = env["ISLA_TOOLS_TOUR"].flatMap(Double.init) { // README: the four tools in turn, demo data
            panel.allowsKey = { false } // never takes the keyboard, so nothing typed elsewhere lands in a recording
            Task { [model] in
                let steps: [(ToolsModel.Mode, Bool)] = [(.colors, true), (.dates, true), (.qr, false), (.calculator, false)]
                var shown: Set<ToolsModel.Mode> = [.calculator]
                for step in 0... {
                    try? await Task.sleep(for: .seconds(seconds))
                    let (mode, result) = steps[step % steps.count]
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
                        if shown.insert(mode).inserted { model.tools.demo(mode, result: result) } else { model.tools.mode = mode }
                    }
                }
            }
        }
        panel.onSwipe = { [model] direction in model.swipe(direction) }
        model.cursorNearIsland = { [weak self] in self?.panel.frame.contains(NSEvent.mouseLocation) ?? false }
        model.openHeight = { [weak self] in
            guard let self else { return 0 }
            return IslandView.expandedSize(for: self.notch.size, content: self.model.contentHeights[self.model.contentID], heights: self.model.heights).height
        }
        model.cursorInIsland = { [weak self] in
            guard let self, let model = self.model as IslandModel? else { return false }
            var size = model.expanded ? IslandView.expandedSize(for: self.notch.size, content: model.contentHeights[model.contentID],
                                                                   heights: model.heights)
                                      : self.notch.size
            if model.expanded { size.height += IslandView.floatDrop(gap: self.gap) }
            else if self.gap > 0 { size = IslandView.pillArea(model, pill: size) }
            let rect = NSRect(x: self.notch.midX - size.width / 2, y: self.notch.maxY - size.height,
                              width: size.width, height: size.height)
            return NSMouseInRect(NSEvent.mouseLocation, rect, false) // counts the screen's very top edge, `contains` doesn't
        }
        panel.picking = { [weak model] in model?.picking ?? false }
        panel.onPickKey = { [weak model] key in
            guard let model else { return false }
            switch Int(key) {
            case kVK_DownArrow: model.movePick(1)
            case kVK_UpArrow: model.movePick(-1)
            case kVK_Return, kVK_ANSI_KeypadEnter: model.choosePicked()
            case kVK_Escape: model.cancelPick()
            default: return false
            }
            return true
        }
        panel.onResignKey = { [weak model] in model?.cancelPick() }
        panel.onArrow = { [weak model] offset in model?.selectTab(offset: offset) }
        panel.onOtherKey = { [weak self] in self?.setKeyboardFocus(false) }
        panel.onSelectAll = { [weak model] in
            guard let model, model.expanded, model.tab == .shelf, model.drop == nil, model.alert == nil,
                  !model.shelf.shelf.items.isEmpty else { return false }
            model.shelf.selectAll(); return true
        }
        // First launch from Applications (or from a new place there, like Isla.app becoming Dynamic Notch.app):
        // open at login by default, so the login item points to this copy. Turning it off in the menu sticks.
        // Not when opened straight from the DMG: that copy is gone once it's ejected.
        let path = Bundle.main.bundlePath
        if Bundle.main.bundleIdentifier != nil, path.hasPrefix("/Applications/"),
           UserDefaults.standard.string(forKey: "loginItemPath") != path {
            // Remembered only once it worked: a failed try (macOS busy) is tried again next launch.
            if UserDefaults.standard.bool(forKey: "loginItemOff") || (try? LoginItem.enable(respectingUser: true)) != nil {
                UserDefaults.standard.set(path, forKey: "loginItemPath")
            }
        }
        model.menuBar.islandScreen = { [weak self] in self?.islandScreen }
        model.onClearMenusChange = { [weak self] in self?.watchFullScreen() }
        model.onNotchExtraChange = { [weak self] in self?.place(keepState: true) }
        layout()
        NotificationCenter.default.addObserver(self, selector: #selector(layout),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // Full screen comes and goes with a space change (native full screen) or with the app in front
        // (games that just cover the screen). Checked then, never polled.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            workspace.addObserver(self, selector: #selector(watchFullScreen), name: name, object: nil)
        }
    }

    private var hiddenForFullScreen = false { didSet { model.hiddenForFullScreen = hiddenForFullScreen } }
    private var fullScreenTask: Task<Void, Never>?

    /// Checks now and again shortly after (apps and games size their windows after activating). While
    /// hidden it keeps checking every few seconds, so leaving full screen inside the same app is caught too;
    /// with the island visible nothing runs.
    @objc private func watchFullScreen() {
        fullScreenTask?.cancel()
        fullScreenTask = Task { [weak self] in
            for delay in [0.0, 1, 3] {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let self else { return }
                self.checkFullScreen()
                await self.readMenus()
            }
            if let self, self.model.clearMenus, self.menus == nil, !self.hiddenForFullScreen { // still launching: once more
                try? await Task.sleep(for: .seconds(8))
                guard !Task.isCancelled else { return }
                await self.readMenus()
            }
            while let self, self.hiddenForFullScreen, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                self.checkFullScreen()
            }
        }
    }

    /// The front app's menus: where the row starts (from its screen's left edge) and each one's width. nil: unknown.
    private var menus: (start: CGFloat, widths: [CGFloat])?

    /// Reads them when an app comes to the front, never polled. They're the same on every screen's menu bar.
    private func readMenus() async {
        let pid = NSWorkspace.shared.menuBarOwningApplication?.processIdentifier
        if let fake = QA.env["ISLA_MENUS"].flatMap(Double.init) { menus = (0, [fake]) } // QA: menus this wide
        else if model.clearMenus, PasteKey.allowed, let pid, pid != getpid() {
            // Off the main thread: a busy app can take its time to answer.
            let frames = await Task.detached { Self.menuFrames(of: pid) }.value
            guard !Task.isCancelled else { return } // another app came forward meanwhile
            let screen = frames.first.flatMap { first in
                NSScreen.screens.compactMap(\.displayID).map(CGDisplayBounds).first { $0.contains(CGPoint(x: first.midX, y: first.midY)) }
            }
            menus = screen.map { screen in (frames[0].minX - screen.minX, frames.map(\.width)) }
        } else { menus = nil }
        guard let screen = islandScreen else { return }
        let room = menuRoom(for: notch, on: screen)
        if model.menuRoom != room { model.menuRoom = room }
        for door in doors { if let screen = door.screen(in: NSScreen.screens) { door.setFrame(doorArea(on: screen), display: false) } }
    }

    private func menuRoom(for island: NSRect, on screen: NSScreen) -> CGFloat {
        menus.map { NotchGeometry.menuRoom(start: $0.start, menus: $0.widths, island: island.minX - screen.frame.minX) } ?? .infinity
    }

    private nonisolated static func menuFrames(of pid: pid_t) -> [CGRect] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var bar: CFTypeRef?, items: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &bar) == .success,
              let bar, CFGetTypeID(bar) == AXUIElementGetTypeID(),
              AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &items) == .success,
              let items = items as? [AXUIElement] else { return [] }
        return items.compactMap { item in
            var origin: CFTypeRef?, extent: CFTypeRef?
            guard AXUIElementCopyAttributeValue(item, kAXPositionAttribute as CFString, &origin) == .success,
                  AXUIElementCopyAttributeValue(item, kAXSizeAttribute as CFString, &extent) == .success,
                  let origin, let extent, CFGetTypeID(origin) == AXValueGetTypeID(), CFGetTypeID(extent) == AXValueGetTypeID() else { return nil }
            var rect = CGRect.zero
            guard AXValueGetValue(origin as! AXValue, .cgPoint, &rect.origin), AXValueGetValue(extent as! AXValue, .cgSize, &rect.size) else { return nil }
            return rect
        }
    }

    /// Hides the island while the app in front fills the notch's screen, and brings it back after.
    @objc private func checkFullScreen() {
        for door in doors { // off a screen a full-screen app fills, so it never takes a click there
            let covered = door.screen(in: NSScreen.screens).map { isCovered($0, byAnyApp: true) } ?? true
            if covered { door.orderOut(nil) } else if !door.isVisible { door.orderFrontRegardless() }
        }
        guard let screen = islandScreen else { return }
        let hide = isCovered(screen)
        guard hide != hiddenForFullScreen else { return }
        hiddenForFullScreen = hide
        if hide {
            model.resetHover()
            setKeyboardFocus(false)
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
        if hide { watchFullScreen() } // keep an eye out for the way back
    }

    /// Whether the app in front fills that screen, or any app (you can work on one screen with a video filling another).
    private func isCovered(_ screen: NSScreen, byAnyApp: Bool = false) -> Bool {
        guard let display = screen.displayID, let front = NSWorkspace.shared.frontmostApplication else { return false }
        let info = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
            as? [[String: Any]] ?? []
        let windows = info.compactMap { window -> FullScreen.Window? in
            guard let pid = window[kCGWindowOwnerPID as String] as? Int32,
                  let owner = window[kCGWindowOwnerName as String] as? String,
                  let layer = window[kCGWindowLayer as String] as? Int,
                  let bounds = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) })
            else { return nil }
            return FullScreen.Window(pid: pid, owner: owner, layer: layer, bounds: bounds)
        }
        var apps: Set = [front.processIdentifier]
        if byAnyApp { // ordinary windows of ordinary apps: not the Dock's or an overlay's
            apps.formUnion(windows.filter { $0.layer == 0 }.map(\.pid)
                .filter { NSRunningApplication(processIdentifier: $0)?.activationPolicy == .regular })
        }
        return apps.contains { FullScreen.covers(windows, frontPID: $0, screen: CGDisplayBounds(display)) }
    }

    /// The screen you last called the island to; nil until then, or once that screen is gone.
    private var chosenDisplay: CGDirectDisplayID?
    private var doors: [ScreenDoor] = []

    /// The screen the island is on. Remembered: NSScreen.main follows the keyboard from screen to screen.
    private var shownDisplay: CGDirectDisplayID?
    private var islandScreen: NSScreen? { NSScreen.screens.first { $0.displayID == shownDisplay } }

    /// The one you called it to, or the one with the notch, or the main screen if none has a notch.
    private var preferredScreen: NSScreen? {
        NSScreen.screens.first { $0.displayID == chosenDisplay }
            ?? NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    /// The pointer (or a dragged file) rests at the top centre of another screen: the island goes there.
    private func call(to door: ScreenDoor) {
        guard doors.contains(door), !model.heldOpen, !model.draggingOut,
              let screen = door.screen(in: NSScreen.screens) else { return }
        guard !isCovered(screen, byAnyApp: true) else { return door.orderOut(nil) }
        chosenDisplay = door.display
        hiddenForFullScreen = false
        place(keepState: false)
        // The pointer is already there: no "entered" is sure to come for it. A drag opens it by itself.
        if NSEvent.pressedMouseButtons == 0, model.cursorInIsland() { model.pointerArrived() }
    }

    /// Puts the island on its screen (`islandScreen`): over the notch, or as a pill at the top.
    @objc private func layout() {
        if !NSScreen.screens.contains(where: { $0.displayID == chosenDisplay }) { chosenDisplay = nil }
        place(keepState: false)
    }

    /// Where the island goes on a screen, and the gap above it (0 over a notch).
    private func spot(on screen: NSScreen) -> (island: NSRect, gap: CGFloat) {
        // QA: ISLA_FLOAT draws the floating pill of a screen without a notch, here on one with it.
        let notchRect = QA.env["ISLA_FLOAT"] != nil ? nil
            : NotchGeometry.notchRect(screenFrame: screen.frame, topInset: screen.safeAreaInsets.top,
                                      leftWidth: screen.auxiliaryTopLeftArea?.width,
                                      rightWidth: screen.auxiliaryTopRightArea?.width)
        return notchRect.map { (NotchGeometry.adjusted($0, extraHeight: model.notchExtra), 0) }
            ?? (NotchGeometry.fallbackRect(screenFrame: screen.frame), NotchGeometry.floatGap)
    }

    /// What calls the island to a screen it isn't on: its notch, or a pill's area clear of the menus.
    private func doorArea(on screen: NSScreen) -> NSRect {
        let (area, gap) = spot(on: screen)
        guard gap > 0 else { return area }
        let size = NotchGeometry.reach(pill: area.size, menuRoom: menuRoom(for: area, on: screen))
        return NSRect(x: area.midX - size.width / 2, y: area.maxY - size.height, width: size.width, height: size.height)
    }

    /// `keepState`: a tweak from Ajustes while you're in it: keep the island open under the cursor.
    private func place(keepState: Bool) {
        guard let screen = (keepState ? islandScreen : nil) ?? preferredScreen else { return }
        shownDisplay = screen.displayID
        let island: NSRect
        (island, gap) = spot(on: screen)
        doors.forEach { $0.orderOut(nil) }
        doors = NSScreen.screens.filter { $0.displayID != screen.displayID }.compactMap { other in
            other.displayID.map { ScreenDoor(display: $0, frame: doorArea(on: other)) { [weak self] in self?.call(to: $0) } }
        }
        notch = island
        model.menuRoom = menuRoom(for: island, on: screen)
        let size = IslandView.panelSize(for: island.size)
        panel.setFrame(NotchGeometry.panelFrame(around: island, size: size, screenFrame: screen.frame), display: true)
        if keepState, let host = panel.contentView as? FirstClickHostingView<IslandView> {
            host.rootView = IslandView(model: model, notch: island.size, gap: gap)
            doors.forEach { $0.orderFrontRegardless() }
            return
        }
        model.resetHover()
        panel.contentView = FirstClickHostingView(rootView: IslandView(model: model, notch: island.size, gap: gap))
        if !hiddenForFullScreen { panel.orderFrontRegardless() }
        model.menuBar.attach() // each screen's menu bar has its own tint
        watchFullScreen() // a resolution change often comes with a game going full screen
    }

    /// Takes the keyboard only while the island is open under the cursor; never on its own (alerts, timers).
    /// An invisible 1-pt window holds the keyboard, so handing it back (ordering that window out) never
    /// touches the island's window: reordering the island ended its animations and could leave it unresponsive.
    /// Notas: the island's own window takes the keyboard (a non-activating panel: the app you were in stays
    /// in front). Done, the 1-pt window takes it for a moment and orders out, which hands it back.
    /// While the island is open under the cursor, its own window holds the keyboard (← / → switch tabs,
    /// any other key hands it back; in a note you type). Being the key window the whole time also keeps
    /// glass looking the same in every tab: macOS draws glass differently in key and other windows.
    private func setKeyboardFocus(_ open: Bool) {
        if open {
            panel.makeKey()
        } else if panel.isKeyWindow {
            panel.handingBack = true // or AppKit may pick the island again as the next key window
            defer { panel.handingBack = false }
            // Handing it back: the 1-pt window takes it for a moment, and ordering that out returns it
            // to the app you were using (the island's own window can't be ordered out).
            keys.setFrameOrigin(NSPoint(x: panel.frame.midX, y: panel.frame.maxY - 1))
            keys.orderFrontRegardless()
            keys.makeKey()
            keys.orderOut(nil)
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
}

/// The island's place on a screen it isn't on: an all but invisible spot that calls it there when the
/// pointer, or a dragged file, rests on it. Nothing runs meanwhile.
final class ScreenDoor: NSPanel {
    let display: CGDirectDisplayID

    init(display: CGDirectDisplayID, frame: NSRect, onCall: @escaping (ScreenDoor) -> Void) {
        self.display = display
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .black.withAlphaComponent(0.005) // the least macOS still sends events to (see IslandView)
        hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let spot = Spot(frame: NSRect(origin: .zero, size: frame.size))
        spot.onRest = { [weak self] in if let self { onCall(self) } }
        contentView = spot
    }

    override var canBecomeKey: Bool { false }
    func screen(in screens: [NSScreen]) -> NSScreen? { screens.first { $0.displayID == display } }

    private final class Spot: NSView {
        var onRest: () -> Void = {}
        private var rest: Task<Void, Never>?

        override init(frame: NSRect) {
            super.init(frame: frame)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
            registerForDraggedTypes([.fileURL])
        }
        required init?(coder: NSCoder) { nil }

        /// A short rest, so crossing from one screen to another above or below it doesn't call the island.
        private func wait() {
            rest?.cancel()
            rest = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                self?.onRest()
            }
        }
        override func mouseEntered(with event: NSEvent) { wait() }
        override func mouseExited(with event: NSEvent) { rest?.cancel() }
        override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { wait(); return [] }
        override func draggingExited(_ sender: (any NSDraggingInfo)?) { rest?.cancel() }
    }
}

/// Transparent, borderless window above the menu bar. Clicks on its transparent parts pass through.
final class IslandPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3) // above the menu bar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    /// Only while open (read from the model, not from view events that can arrive late).
    var allowsKey: () -> Bool = { false }
    override var canBecomeKey: Bool { !handingBack && allowsKey() }
    var handingBack = false

    var onArrow: ((Int) -> Void)?
    /// A key that isn't for the island means you meant to type elsewhere: give the keyboard back.
    var onOtherKey: (() -> Void)?
    /// Searching the clipboard: its keys (↑ ↓ ↩ ⎋) come first, the rest go to the search field.
    var picking: () -> Bool = { false }
    var onPickKey: ((UInt16) -> Bool)?
    var onResignKey: (() -> Void)?
    override func resignKey() { super.resignKey(); onResignKey?() }
    /// ⌘A: true when it was used (the Shelf is open with files), so it isn't handed back to your app.
    var onSelectAll: (() -> Bool)?

    /// Two-finger swipes, only while it's closed: open it scrolls its own content.
    var onSwipe: ((IslandModel.SwipeDirection) -> Void)?
    private var swipe = CGVector.zero
    private var swiped = false

    /// One action per swipe, once the fingers have moved far enough one way. Trackpad only: a mouse wheel
    /// has no gesture phases, and a wheel click by click would skip songs by accident.
    private func track(_ event: NSEvent) {
        guard let onSwipe, event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else { return }
        if event.phase.contains(.began) { swipe = .zero; swiped = false }
        guard !swiped, event.phase.contains(.began) || event.phase.contains(.changed) else { return }
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1 // finger direction, whatever "natural" is
        swipe.dx += event.scrollingDeltaX * sign
        swipe.dy += event.scrollingDeltaY * sign
        let reach: CGFloat = 40
        if abs(swipe.dx) > reach, abs(swipe.dx) > 2 * abs(swipe.dy) {
            swiped = true; onSwipe(swipe.dx < 0 ? .left : .right)
        } else if swipe.dy > reach, swipe.dy > 2 * abs(swipe.dx) {
            swiped = true; onSwipe(.down)
        }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel { track(event) }
        // Opened without the cursor (a peek), the island isn't key yet: a click on the note's text makes it
        // key first, so that same click puts the cursor there.
        if event.type == .leftMouseDown, !isKeyWindow, allowsKey(),
           [contentView?.hitTest(event.locationInWindow)].contains(where: { $0 is NSTextView || $0 is NSTextField }) { makeKey() }
        // Not while an input method is composing (Japanese, accents): ↩ and the arrows are its own then.
        if event.type == .keyDown, picking(), (firstResponder as? NSTextView)?.hasMarkedText() != true,
           event.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty,
           onPickKey?(event.keyCode) == true { return }
        // Typing in a note: every key goes to it.
        guard event.type == .keyDown || event.type == .flagsChanged, !(firstResponder is NSTextView), !picking() else {
            return super.sendEvent(event)
        }
        let bare = event.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty
        if event.type == .keyDown, bare, event.keyCode == 123 || event.keyCode == 124 {
            onArrow?(event.keyCode == 123 ? -1 : 1) // ← / →
        } else if event.type == .keyDown || !bare {
            // shortcut: that one keystroke is dropped (forwarding it needs Accessibility permission),
            // but nothing after it is, and shortcuts like ⌘Q never reach Isla's own menu.
            onOtherKey?()
        }
    }

    /// Shortcuts are matched before `sendEvent`. In a note, ⌘H / ⌘Q / ⌘W / ⌘M would hide or quit the island
    /// (no Dock icon to bring it back): stopped. Outside a note, a shortcut was meant for your app.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard firstResponder is NSTextView || picking() else {
            if event.modifierFlags.intersection([.command, .option, .shift, .control]) == .command,
               event.charactersIgnoringModifiers?.lowercased() == "a", onSelectAll?() == true { return true } // ⌘A in the Shelf
            let bare = event.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty
            if bare, event.keyCode == 123 || event.keyCode == 124 { return false } // ← / →: on to sendEvent
            onOtherKey?(); return true
        }
        if event.modifierFlags.contains(.command), let key = event.charactersIgnoringModifiers?.lowercased(),
           ["h", "q", "w", "m"].contains(key) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

/// Invisible, click-through 1-pt window, ordered in and out to hand the keyboard back to your app.
final class KeyPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        alphaValue = 0
        ignoresMouseEvents = true
        hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }

    /// Only key for an instant, while handing the keyboard back: nothing typed then is for Isla.
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown || event.type == .keyUp || event.type == .flagsChanged else {
            return super.sendEvent(event)
        }
    }
}

/// The panel is rarely key, so buttons must react to the very first click.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// QA hooks (ISLA_*) only work in the unbundled `swift run` binary: the shipped app ignores its environment,
/// so nothing set from outside can open the island, add files to the Shelf or fake an update.
enum QA {
    static let env = Bundle.main.bundleIdentifier == nil ? ProcessInfo.processInfo.environment : [:]
}
