import AppKit
import Carbon.HIToolbox
import IslaCore
import Observation

enum IslandTab: String, CaseIterable {
    // Default order: time and media left of the notch, files and devices right. Users can change it.
    case music, clock, calendar, stopwatch, timer, clipboard, shelf, battery, mirror, notes, tools
    /// Ajustes: always last in the row, never hidden or moved, so it's always there to undo a change.
    case settings

    /// The tabs you can reorder and hide (everything but Ajustes).
    static let rowTabs = allCases.filter { $0 != .settings }

    var icon: String {
        switch self {
        case .clock: "clock.fill"
        case .settings: "gearshape.fill"
        case .mirror: "person.crop.square.fill"
        case .calendar: "calendar"
        case .music: "music.note"
        case .stopwatch: "stopwatch.fill"
        case .timer: "timer"
        case .clipboard: "doc.on.clipboard.fill"
        case .shelf: "tray.full.fill"
        case .battery: "gauge.with.dots.needle.33percent"
        case .notes: "note.text"
        case .tools: "wrench.and.screwdriver.fill"
        }
    }

    var title: String {
        switch self {
        case .clock: tr("Reloj", "Clock")
        case .settings: tr("Ajustes", "Settings")
        case .mirror: tr("Espejo", "Mirror")
        case .calendar: tr("Calendario", "Calendar")
        case .music: tr("Música", "Music")
        case .stopwatch: tr("Cronómetro", "Stopwatch")
        case .timer: tr("Temporizador", "Timer")
        case .clipboard: tr("Portapapeles", "Clipboard")
        case .shelf: tr("Estante", "Shelf")
        case .battery: tr("Sistema", "System") // battery + storage; the raw name stays "battery" for saved settings
        case .notes: tr("Notas rápidas", "Quick Notes")
        case .tools: tr("Herramientas", "Tools")
        }
    }
}

/// The Sistema tab's sections, in the order you choose with the tab's arrange button.
enum SystemSection: String, CaseIterable {
    case performance, agents, awake, batteries, storage

    var title: String {
        switch self {
        case .performance: tr("Rendimiento", "Performance")
        case .agents: tr("Agentes de IA", "AI agents")
        case .awake: tr("Mantener despierto", "Keep awake")
        case .batteries: tr("Baterías", "Batteries")
        case .storage: tr("Almacenamiento", "Storage")
        }
    }

    var icon: String {
        switch self {
        case .performance: "gauge.with.dots.needle.33percent"
        case .agents: "sparkles"
        case .awake: "cup.and.saucer.fill"
        case .batteries: "battery.75percent"
        case .storage: "internaldrive.fill"
        }
    }
}

/// Ajustes › Tema. Open, the island is solid black (classic) or translucent under a black gradient:
/// a blur of what's behind it, or Liquid Glass as set in System Settings › Appearance.
enum IslandTheme: String, CaseIterable {
    case classic, blur, glass
}

/// Short-lived compact activity beside the notch, like iOS's AirPods / charging indicators.
enum IslandNotice: Equatable {
    case connected(DeviceBattery)
    case charging(percent: Int)
    /// The volume changed with the island closed (keys, Control Center): 0…100, 0 when muted.
    case volume(Int)
    /// An app just started using the camera or the microphone.
    case inUse(camera: Bool, mic: Bool)
}

/// Takes over the expanded island for a few seconds.
enum IslandAlert: Equatable {
    case timerDone
    /// A focus phase ended; what comes next, and its minutes.
    case focus(Focus.Phase, minutes: Int)
    case cleanable(bytes: Int64)
    case lowBattery(name: String, symbol: String, percent: Int)
    /// A Calendar event starts in 5 minutes: countdown, and a way in if it's a video call.
    case meeting(AgendaEvent)
    /// A newer Dynamic Notch is on GitHub.
    case update(version: String)
}

@MainActor @Observable
final class IslandModel {
    var expanded = false {
        didSet {
            if !expanded { staysOpen = false }
            if !expanded, !exitWatch.isEmpty { stopExitWatch(); hovering = false } // its exit came before
            // Click to open: closed under the pointer, it waits a little bigger again; open, it isn't "peeking".
            if expanded, !oldValue { openedAt = NSEvent.mouseLocation; openedTime = .now } // see hoverTab
            if expanded { peeking = false } else { userOpened = false; peeking = hovering && openOnClick && !hiddenForFullScreen }
            if !expanded, oldValue { // closing, not an already-closed island told again
                mirrorChosen = false // reopening on Espejo shows "Verme", never the camera
                shelf.selected = [] // a selection lasts while the Shelf is open, not across openings
                tools.releaseIsland() // closed some other way (a shortcut, the menu): the hold is over
                endPick()
                if let previous = pickReturn, tab == .clipboard { tab = previous } // the shortcut brought you here
                pickReturn = nil
                // Ajustes is somewhere you go, not where the island should reopen as you sweep past the notch.
                if tab == .settings { tab = beforeSettings.flatMap { visibleTabs.contains($0) ? $0 : nil } ?? visibleTabs[0] }
                openOnLiveActivity()
            }
            updateCamera()
            menuBar.attach() // cheap; catches a wallpaper change the icon didn't report
        }
    }
    /// Instant feedback while the cursor rests on the island, before it expands.
    var peeking = false
    /// You clicked it open (click mode). An alert or a peek that opened it under a waiting pointer still closes.
    @ObservationIgnored private var userOpened = false
    /// The pointer is keeping the island open: in click mode only once you clicked it.
    private var held: Bool { hovering && (userOpened || !openOnClick) }
    var tab = IslandTab.clock { didSet { updateCamera(); if tab != oldValue { shelf.selected = []; pickReturn = nil; endPick() } } }
    /// You chose to see yourself since the island last opened ("Verme", or picking Espejo).
    private(set) var mirrorChosen = false { didSet { updateCamera() } }
    /// Set by the app while a full-screen app hides the island.
    var hiddenForFullScreen = false { didSet { updateCamera(); updateMeter() } }

    /// The one place that decides whether the camera is on. It follows the model, not the view's
    /// appear/disappear (which arrives late during transitions, or not at all in a window ordered out).
    private func updateCamera() {
        mirror.wanted = expanded && tab == .mirror && mirrorChosen && alert == nil && drop == nil && !hiddenForFullScreen
    }

    @ObservationIgnored private var beforeSettings: IslandTab?

    /// Opens the island on Ajustes (right-click › Ajustes…, the menu bar, or opening Isla again).
    func showSettings() { peek(.settings, for: 6) }

    /// Opens the island on `tab` without the cursor (menu bar, shortcut, a copy). The cursor may never come:
    /// unless you reach it in time, it closes again and goes back to the tab you had (`restore`).
    func peek(_ tab: IslandTab, for seconds: Double, restore: Bool = false) {
        guard !hiddenForFullScreen else { return } // the island is hidden: nothing would show
        // A peek over a peek goes back to the tab you had before the first one.
        let previous = peekReturn ?? pickReturn ?? self.tab
        peekReturn = previous
        select(tab)
        expanded = true
        peekTask?.cancel()
        peekTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            self.peekReturn = nil
            guard !self.held, self.alert == nil, self.drop == nil, !self.heldOpen else { return }
            self.expanded = false
            if restore, self.tab == tab { self.tab = previous }
        }
    }
    @ObservationIgnored private var peekTask: Task<Void, Never>?
    @ObservationIgnored private var peekReturn: IslandTab?
    /// Set by the app: whether the pointer is anywhere the open island could reach.
    @ObservationIgnored var cursorNearIsland: () -> Bool = { false }

    func showMirror() { mirrorChosen = true; mirror.requestAccess() }

    // MARK: Height settings (Ajustes)

    private(set) var heights = IslandHeights(min: UserDefaults.standard.object(forKey: "heightMin") as? Double ?? 130,
                                             max: UserDefaults.standard.object(forKey: "heightMax") as? Double ?? 300)

    /// Points added to the notch height reported by macOS, so the closed island is flush with the real one.
    /// 1 pt by default: measured by eye on a MacBook Air M3 at its default scaled resolution.
    private(set) var notchExtra = min(max(UserDefaults.standard.object(forKey: "notchExtra") as? Double ?? 1,
                                          Double(NotchGeometry.extraHeightRange.lowerBound)),
                                      Double(NotchGeometry.extraHeightRange.upperBound))
    /// The app re-lays out the island when it changes.
    @ObservationIgnored var onNotchExtraChange: (() -> Void)?

    func setNotchExtra(_ value: Double) {
        let range = NotchGeometry.extraHeightRange
        let new = min(max(value, Double(range.lowerBound)), Double(range.upperBound))
        guard new != notchExtra else { return }
        notchExtra = new
        UserDefaults.standard.set(new, forKey: "notchExtra")
        onNotchExtraChange?()
    }

    func setHeights(_ new: IslandHeights) {
        heights = new
        UserDefaults.standard.set(new.min, forKey: "heightMin")
        UserDefaults.standard.set(new.max, forKey: "heightMax")
    }

    // MARK: Tab settings (Ajustes): which tabs show in the top row, and in what order.

    private(set) var tabOrder: [IslandTab] = IslandTab.rowTabs
    private(set) var hiddenTabs: Set<IslandTab> = []
    /// The top row, left to right; also the arrow-key order.
    var visibleTabs: [IslandTab] { tabOrder.filter { !hiddenTabs.contains($0) } }

    /// Tabs you put right of the camera (Ajustes › Pestañas, by dragging). Hidden ones keep their side.
    private(set) var rightTabs: Set<IslandTab> = []

    /// The top row as drawn: visible tabs left and right of the camera (Ajustes always follows, last).
    var rowSides: (left: [IslandTab], right: [IslandTab]) {
        let sides = TabLayout.sides(order: visibleTabs.map(\.rawValue), right: Set(rightTabs.map(\.rawValue)))
        return (sides.left.compactMap(IslandTab.init(rawValue:)), sides.right.compactMap(IslandTab.init(rawValue:)))
    }

    /// Drops `tab` on a side, before `target` (or last there). False when the right side is full.
    @discardableResult
    func placeTab(_ tab: IslandTab, right: Bool, before target: IslandTab?) -> Bool {
        guard let moved = TabLayout.move(tab.rawValue, toRight: right, before: target?.rawValue,
                                         order: tabOrder.map(\.rawValue), right: Set(rightTabs.map(\.rawValue)),
                                         visible: Set(visibleTabs.map(\.rawValue))) else { return false }
        tabOrder = moved.order.compactMap(IslandTab.init(rawValue:))
        rightTabs = Set(moved.right.compactMap(IslandTab.init(rawValue:)))
        saveTabs()
        return true
    }

    /// One step up or down among the tabs on its own side (arrows, VoiceOver).
    func nudgeTab(_ tab: IslandTab, by step: Int) {
        let right = rightTabs.contains(tab)
        let side = tabOrder.filter { rightTabs.contains($0) == right }
        guard let i = side.firstIndex(of: tab), side.indices.contains(i + step) else { return }
        // Moving down means landing before the tab after the next one (or last on the side).
        let target: IslandTab? = step < 0 ? side[i + step] : (side.indices.contains(i + 2) ? side[i + 2] : nil)
        placeTab(tab, right: right, before: target)
    }

    static let maxVisibleTabs = 9
    /// 11 tabs, room for 9: Espejo (the camera) and Cronómetro (Temporizador stays) start hidden, one click
    /// away in Ajustes.
    static let defaultHidden: Set<IslandTab> = [.mirror, .stopwatch]

    func setTab(_ tab: IslandTab, visible: Bool) {
        if visible, hiddenTabs.contains(tab), visibleTabs.count >= Self.maxVisibleTabs { return } // no room in the row
        // Shown again on a full right side: it comes back on the left rather than pushing another tab off.
        // Shown again on a full left side: the other way round.
        if visible, rightTabs.contains(tab), rowSides.right.count >= 3 { rightTabs.remove(tab) }
        else if visible, !rightTabs.contains(tab), rowSides.left.count >= 6 { rightTabs.insert(tab) }
        if visible { hiddenTabs.remove(tab) }
        else if visibleTabs.count > 1 { hiddenTabs.insert(tab) } // one tab always stays
        if hiddenTabs.contains(.clipboard) { clearClipboard() } // hidden clipboard: only what you pinned is kept, nothing recorded
        saveTabs()
    }

    // MARK: Options (Ajustes › General)

    /// Pointing at a tab opens it (Espejo opens on "Verme", camera off).
    var hoverTabs = IslandModel.option("hoverTabs", default: true) { didSet { save(hoverTabs, "hoverTabs") } }
    /// The closed island grows under the pointer and opens on a click; off, it opens on hover alone.
    var openOnClick = IslandModel.option("openOnClick", default: true) { didSet { save(openOnClick, "openOnClick") } }
    /// A light tap on the trackpad as the island grows and opens.
    var haptics = IslandModel.option("haptics", default: true) { didSet { save(haptics, "haptics") } }

    /// Felt only while a finger is on the trackpad, which moving the pointer or clicking means it is.
    private func tap() {
        guard haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }
    /// The island shows the clipboard for a moment whenever you copy or cut something.
    var showClipboardOnCopy = IslandModel.option("showClipboardOnCopy", default: true) {
        didSet { save(showClipboardOnCopy, "showClipboardOnCopy") }
    }

    /// Choosing a copy with ⌃⌥V also pastes it. Off by default: it needs Accessibility permission.
    var pasteDirectly = IslandModel.option("pasteDirectly", default: false) {
        didSet { save(pasteDirectly, "pasteDirectly"); if pasteDirectly { PasteKey.ask() } }
    }
    /// The clipboard history is still there after quitting. Off by default: it's then written to disk.
    var rememberClipboard = IslandModel.option("rememberClipboard", default: false) {
        didSet { save(rememberClipboard, "rememberClipboard"); saveClipboard(now: true); if !rememberClipboard { ClipboardFile.forgetLeftovers() } }
    }

    /// The closed island never covers the menus of the app in front. Off by default: it needs Accessibility permission.
    var clearMenus = IslandModel.option("clearMenus", default: false) {
        didSet { save(clearMenus, "clearMenus"); if clearMenus { PasteKey.ask() }; onClearMenusChange?() }
    }
    @ObservationIgnored var onClearMenusChange: (() -> Void)?

    /// ⌃⌥V clipboard · ⌃⌥S Finder selection to the shelf · ⌃⌥A Finder selection by AirDrop.
    var globalShortcuts = IslandModel.option("globalShortcuts", default: true) {
        didSet { save(globalShortcuts, "globalShortcuts"); applyShortcuts() }
    }
    @ObservationIgnored private let hotKeys = HotKeys()

    /// ⌘X / ⌘V moves files in Finder. Off by default: it needs Accessibility permission.
    var finderCut = IslandModel.option("finderCut", default: false) {
        didSet { save(finderCut, "finderCut"); cutter.setEnabled(finderCut) }
    }
    @ObservationIgnored let cutter = FinderCut()

    func applyShortcuts() {
        guard globalShortcuts else { hotKeys.set([]); return }
        hotKeys.set([
            (kVK_ANSI_V, { [weak self] in self?.pickClipboard() }),
            (kVK_ANSI_S, { [weak self] in
                Task {
                    let files = await HotKeys.finderSelection()
                    guard let self, !files.isEmpty else { NSSound.beep(); return }
                    self.shelf.add(files)
                    self.peek(.shelf, for: 3, restore: true)
                }
            }),
            (kVK_ANSI_A, { [weak self] in
                Task {
                    let files = await HotKeys.finderSelection()
                    guard !files.isEmpty else { NSSound.beep(); return }
                    self?.shelf.airDrop(files)
                }
            }),
        ])
    }

    /// The visualizer follows the Mac's real sound (needs System Audio Recording permission).
    var realVisualizer = IslandModel.option("realVisualizer", default: false) {
        didSet {
            save(realVisualizer, "realVisualizer")
            if realVisualizer { AudioMeter.shared.resetDenied() } // maybe allowed since: try again
            updateMeter()
        }
    }

    /// Listens only while it can be seen moving: option on, music playing, motion allowed.
    func updateMeter() {
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        AudioMeter.shared.setActive(realVisualizer && media.isPlaying && !reduceMotion && !hiddenForFullScreen)
    }
    /// Shown in Ajustes when the meter never heard a sound (permission denied).
    private(set) var visualizerDenied = false

    /// The Música tab shows the playlist's covers in a row (landscape album view) instead of the compact player.
    var coverFlow = IslandModel.option("coverFlow", default: false) { didSet { save(coverFlow, "coverFlow") } }
    /// Synced lyrics in Música, off until you turn them on: they're looked up on LRCLIB.net.
    var lyrics = IslandModel.option("lyrics", default: false) { didSet { save(lyrics, "lyrics") } }
    /// Off until you ask: Sistema reads Claude Code's and Codex's logs on this Mac.
    var agentUsage = IslandModel.option("agentUsage", default: false) { didSet { save(agentUsage, "agentUsage") } }
    let lyricsStore = LyricsStore()
    /// The Reloj tab shows seconds too.
    var clockSeconds = IslandModel.option("clockSeconds", default: false) { didSet { save(clockSeconds, "clockSeconds") } }
    /// How the open island looks: solid black, or translucent under a black gradient.
    var theme: IslandTheme = UserDefaults.standard.string(forKey: "theme").flatMap(IslandTheme.init(rawValue:))
        ?? (UserDefaults.standard.bool(forKey: "liquidGlass") ? .glass : .classic) { // 0.6–0.10 had a glass switch
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "theme") }
    }

    static func option(_ key: String, default value: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }
    private func save(_ value: Bool, _ key: String) { UserDefaults.standard.set(value, forKey: key) }

    @ObservationIgnored private var tabHoverTask: Task<Void, Never>?
    @ObservationIgnored private var tabHoverTarget: IslandTab?
    /// Where the pointer was when the island opened; nil once it has moved away from there.
    @ObservationIgnored private var openedAt: CGPoint?
    @ObservationIgnored private var openedTime = Date.distantPast

    /// A short pause, so sweeping across the row to reach another tab doesn't flip through every one.
    /// Only a click asks for permissions (Música, Calendario): pointing never pops up a system dialog.
    func hoverTab(_ tab: IslandTab, _ inside: Bool) {
        guard inside else {
            // Leaving A and entering B can arrive in either order: only cancel A's own pending switch.
            if tabHoverTarget == tab { tabHoverTask?.cancel(); tabHoverTarget = nil }
            return
        }
        tabHoverTask?.cancel()
        tabHoverTarget = nil
        guard hoverTabs, tab != self.tab, !welcome, !picking else { return } // the welcome and a search stay until you click
        // The island opening with the pointer already over a tab isn't pointing at it: hover only counts once
        // the island has finished opening (the row slides in under a pointer still on its way down) and the
        // pointer has moved since, so reaching for the notch doesn't flip the tab you wanted.
        guard Date.now.timeIntervalSince(openedTime) > 0.35 else { return }
        if let start = openedAt {
            let now = NSEvent.mouseLocation
            guard hypot(now.x - start.x, now.y - start.y) > 8 else { return }
            openedAt = nil
        }
        tabHoverTarget = tab
        tabHoverTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, let self, self.expanded, self.alert == nil, self.drop == nil, !self.picking else { return }
            self.tabHoverTarget = nil
            // Pointing at Espejo shows its "Verme" button; only pressing it turns the camera on.
            if tab == .mirror { self.mirrorChosen = false }
            if tab == .settings, self.tab != .settings { self.beforeSettings = self.tab } // closing goes back here
            self.tab = tab
        }
    }

    /// The Sistema tab shows its sections as a list to drag into order (its tool button).
    var arrangingSections = false

    private(set) var systemOrder: [SystemSection] = TabLayout.order(
        saved: UserDefaults.standard.stringArray(forKey: "systemSections") ?? [],
        all: SystemSection.allCases.map(\.rawValue)).compactMap(SystemSection.init(rawValue:))

    /// The sections the Sistema tab shows: AI agents only when one is installed or you turned it on.
    var visibleSections: [SystemSection] {
        if QA.env["ISLA_PROMO"] != nil { return [.batteries, .performance, .awake, .storage] } // the video's own order
        return systemOrder.filter { $0 != .agents || AgentMeter.available || agentUsage }
    }

    /// Moves a Sistema section just before `target` (where the drop line shows), or last with nil.
    func moveSection(_ section: SystemSection, before target: SystemSection?) {
        guard section != target else { return }
        var order = systemOrder.filter { $0 != section }
        order.insert(section, at: target.flatMap(order.firstIndex(of:)) ?? order.endIndex)
        systemOrder = order
        UserDefaults.standard.set(order.map(\.rawValue), forKey: "systemSections")
    }

    /// One place up or down among the sections you can see (a hidden one is stepped over).
    func nudgeSection(_ section: SystemSection, by step: Int) {
        let shown = visibleSections
        guard let i = shown.firstIndex(of: section), shown.indices.contains(i + step) else { return }
        moveSection(section, before: step < 0 ? shown[i - 1] : (shown.indices.contains(i + 2) ? shown[i + 2] : nil))
    }

    func resetSections() {
        systemOrder = SystemSection.allCases
        UserDefaults.standard.removeObject(forKey: "systemSections")
    }

    func resetTabs() {
        tabOrder = IslandTab.rowTabs
        hiddenTabs = Self.defaultHidden
        rightTabs = Self.defaultRightTabs
        saveTabs()
    }

    private func loadTabs() {
        let defaults = UserDefaults.standard
        tabOrder = TabLayout.order(saved: defaults.stringArray(forKey: "tabOrder") ?? [],
                                   all: IslandTab.rowTabs.map(\.rawValue)).compactMap(IslandTab.init(rawValue:))
        hiddenTabs = defaults.stringArray(forKey: "hiddenTabs") == nil ? Self.defaultHidden
            : Set((defaults.stringArray(forKey: "hiddenTabs") ?? []).compactMap(IslandTab.init(rawValue:))
            .filter(IslandTab.rowTabs.contains)) // Ajustes can't be hidden, whatever is saved
        if visibleTabs.isEmpty { hiddenTabs = [] }
        // The row holds 9 (6 left, 3 right): a tab added in an update that doesn't fit starts hidden.
        while visibleTabs.count > Self.maxVisibleTabs, let last = visibleTabs.last { hiddenTabs.insert(last) }
        // Before sides could be chosen, they came from an even split of the visible tabs: start from that.
        rightTabs = defaults.stringArray(forKey: "rightTabs").map { Set($0.compactMap(IslandTab.init(rawValue:))) }
            ?? Self.defaultRight(visible: visibleTabs)
        if hiddenTabs.contains(tab) { tab = visibleTabs[0] }
    }

    /// The sides "Restablecer todo" puts back.
    static var defaultRightTabs: Set<IslandTab> { defaultRight(visible: IslandTab.rowTabs) }

    private static func defaultRight(visible: [IslandTab]) -> Set<IslandTab> {
        Set(TabLayout.defaultRight(visible: visible.map(\.rawValue)).compactMap(IslandTab.init(rawValue:)))
    }

    private func saveTabs() {
        UserDefaults.standard.set(tabOrder.map(\.rawValue), forKey: "tabOrder")
        UserDefaults.standard.set(hiddenTabs.map(\.rawValue), forKey: "hiddenTabs")
        UserDefaults.standard.set(rightTabs.map(\.rawValue), forKey: "rightTabs")
        if hiddenTabs.contains(tab) { tab = visibleTabs[0] } // the tab you were on was just hidden
    }

    /// Jumps to a tab on its own (a drop, a device) only if you can see it in the row.
    private func show(tab: IslandTab) { if !hiddenTabs.contains(tab) { self.tab = tab } }
    var stopwatch = Stopwatch()
    var countdown: Countdown?
    /// The focus session, if one is on; `countdown` is its clock.
    private(set) var focus: Focus?
    var alert: IslandAlert? { didSet { updateCamera(); if alert != nil { endPick() } } }
    var notice: IslandNotice?
    var clipboard = ClipboardHistory() {
        didSet { saveClipboard(); if picking { updatePick() } }
    }
    var justCopied: UUID?
    let power = PowerMonitor()
    let media = MediaMonitor()
    /// Dark menu bar (dark wallpaper): the island gets an outline so you can see where it is.
    let menuBar = MenuBarAppearance()
    let volume = SystemVolume()
    let inUse = InUseMonitor()
    let performance = Performance()
    let agents = AgentMeter()
    let awake = KeepAwake()
    /// The volume shows beside the notch when it changes (macOS still shows its own too).
    var volumeNotice = IslandModel.option("volumeNotice", default: true) { didSet { save(volumeNotice, "volumeNotice") } }
    let calendar = CalendarMonitor()
    let mirror = CameraMirror()
    let storage = Storage()
    /// Natural height of each expanded view (keyed by tab or alert), so the island fits what it shows.
    var contentHeights: [String: CGFloat] = [:]
    var contentID: String {
        if drop != nil { return "drop" }
        if welcome && alert == nil { return "welcome" }
        if case .meeting = alert { return "meeting" } // one height for every meeting, not one per event
        return alert.map { "\($0)" } ?? tab.rawValue
    }
    let shelf = ShelfModel()
    let notes = QuickNotes()
    let tools = ToolsModel()
    /// Kept open with the pointer away: a clean in progress, or a color being picked in Herramientas.
    var heldOpen: Bool { storage.holdsIsland || tools.holdsIsland || shelf.busy || picking } // a Shelf conversion: see its result
    let updates = UpdateChecker()
    /// Where a file being dragged over the island would land; nil when nothing is being dragged.
    var drop: DropZone? { didSet { updateCamera(); if drop != nil { endPick() } } }
    /// A shelf file is being dragged out: the island ignores it as a drop (it would flicker under the cursor).
    @ObservationIgnored var draggingOut = false
    /// A drop was accepted and its files are still loading: a late "exited" mustn't close the island.
    @ObservationIgnored private var dropPending = false
    /// Set by the app: whether the pointer is over the island right now (hover events don't arrive mid-drag).
    @ObservationIgnored var cursorInIsland: () -> Bool = { false }

    /// Downscaled previews of clipboard images, keyed by item id (decoding full images on every render is slow).
    private(set) var thumbnails: [UUID: NSImage] = [:]

    /// A live activity shows beside the notch while the island is collapsed.
    var hasActivity: Bool {
        notice != nil || !menusInTheWay && (countdown != nil || stopwatch.isRunning || calendar.soon != nil || media.isPlaying
            || showsShelfCount || awake.isOn)
    }

    /// Space between the menus of the app in front and the island, set by the app while `clearMenus` is on.
    var menuRoom = CGFloat.infinity
    /// The live activity would cover menus: it waits, and the island is just the notch. A notice still flashes by.
    var menusInTheWay: Bool { menuRoom.isFinite && menuRoom < CompactActivity.sideWidth(self) }

    /// Files waiting on the shelf show as a count beside the notch (an option: it keeps the island wider).
    var showsShelfCount: Bool { shelfBadge && !shelf.shelf.items.isEmpty && !hiddenTabs.contains(.shelf) }
    var shelfBadge = IslandModel.option("shelfBadge", default: true) { didSet { save(shelfBadge, "shelfBadge") } }

    /// Called when the island opens under the cursor (true) and when the cursor leaves (false),
    /// so the window can take the keyboard only while you're on it.
    @ObservationIgnored var onHoverExpandedChange: ((Bool) -> Void)?
    @ObservationIgnored private var hovering = false
    /// A menu (the language picker) is open: its window isn't the island's, so leaving the island for it
    /// mustn't close the island under it. Closes on `menuClosed()` if the pointer is gone by then.
    @ObservationIgnored private var menuOpen = false
    @ObservationIgnored private var hoverTask: Task<Void, Never>?
    @ObservationIgnored private var countdownTask: Task<Void, Never>?
    @ObservationIgnored private var alertTask: Task<Void, Never>?
    /// QA hooks: drop the alert and its timer, which would otherwise close the island later.
    func clearAlert() { alertTask?.cancel(); alert = nil }
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var copiedTask: Task<Void, Never>?
    @ObservationIgnored var lastChangeCount = NSPasteboard.general.changeCount

    init() {
        loadTabs()
        let saved = ClipboardFile.load()
        savedClipboard = saved.map(Self.clipKey)
        clipboard = ClipboardHistory(restoring: rememberClipboard ? saved : saved.filter(\.pinned))
        saveClipboard(now: true) // the file still held history you no longer keep (the app died before clearing it)
        Task { [weak self] in // one at a time: many big images at once would take a lot of memory
            for item in saved { await self?.loadThumbnail(item) }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveClipboard(now: true); ClipboardFile.flush() }
        }
        // shortcut: polls the pasteboard every second (macOS has no change notification); cost is one integer read.
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                self.readPasteboard()
            }
        }
        power.onEvent = { [weak self] in self?.handle($0) }
        power.start()
        menuBar.start()
        media.onPlayingChange = { [weak self] in self?.updateMeter() }
        AudioMeter.shared.onDeniedChange = { [weak self] in self?.visualizerDenied = AudioMeter.shared.seemsDenied }
        // Reduce Motion turned on mid-song stops the meter; off, it starts it again.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.updateMeter() } }
        if QA.env["ISLA_PROMO"] == nil { media.start() } // nor the music you have on
        volume.onChange = { [weak self] in
            guard let self, self.volumeNotice, !self.expanded, !self.hiddenForFullScreen, let level = self.volume.level else { return }
            // A device or privacy notice up now matters more than a volume step.
            if let notice = self.notice, case .volume = notice {} else if self.notice != nil { return }
            self.show(.volume(Int((level * 100).rounded())), for: 1.5)
        }
        volume.start()
        inUse.onStart = { [weak self] camera, mic, cameraStarted in
            // The camera mirror is ours: not news, and not shown as someone else's camera.
            guard let self, !self.hiddenForFullScreen else { return }
            let camera = camera && !self.mirror.wanted
            guard (cameraStarted && camera) || !cameraStarted else { return }
            self.show(.inUse(camera: camera, mic: mic))
            AccessibilityNotification.Announcement(camera
                ? tr("Una app está usando la cámara", "An app is using the camera")
                : tr("Una app está usando el micrófono", "An app is using the microphone")).post()
        }
        inUse.start()
        calendar.onSoon = { [weak self] event in
            // Long enough to reach for "Unirse"; it stays while you're on it. Hidden in full screen: the
            // meeting still shows beside the notch when you're back.
            guard let self, !self.hiddenForFullScreen else { return }
            self.present(.meeting(event), sound: "Glass", for: 12)
        }
        if QA.env["ISLA_PROMO"] == nil { calendar.start() }
        updates.onNew = { [weak self] version in
            // Hidden in full screen: not marked as told, so the next check tries again.
            guard let self, !self.hiddenForFullScreen else { return }
            UserDefaults.standard.set(version, forKey: "updateNotified")
            self.present(.update(version: version), sound: "Tink", for: 8)
        }
        updates.start()
        if QA.env["ISLA_PROMO"] == nil { applyShortcuts() }
        if finderCut, QA.env["ISLA_PROMO"] == nil { cutter.setEnabled(true, ask: false) }
        storage.onCleaningFinished = { [weak self] in
            // Leave the result up a moment, then close if you've moved away.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(2.5))
                guard let self, !self.hovering, self.alert == nil, !self.heldOpen else { return }
                self.expanded = false
            }
        }
        // Only the installed app: the bare binary (QA, swift run) never scans your disk by itself.
        // It waits while you're using the island (or a clean runs), so it never covers what you're looking at.
        if Bundle.main.bundleIdentifier != nil { storage.startWeeklyReminder(busy: { [weak self] in
            self.map { $0.expanded || $0.storage.phase != .idle } ?? true
        }) { [weak self] bytes in
            guard let self else { return }
            self.present(.cleanable(bytes: bytes), sound: "Tink")
            self.show(tab: .battery) // the next time you open the island, it's on Sistema
        } }
    }

    // MARK: Hover

    /// Like iPhone: the island opens on what its closed shape shows (the stopwatch over the music playing
    /// behind it), whatever tab you left. The Shelf's count isn't something running.
    private func openOnLiveActivity() {
        if let live = CompactActivity.running(self).first(where: { $0 != "shelf" && $0 != "awake" }),
           visibleTabs.contains(CompactActivity.tab(for: live)) {
            tab = CompactActivity.tab(for: live)
        }
    }

    /// Only a menu opened from the open island under the pointer counts (not the menu bar's own menu).
    func menuOpened() { menuOpen = expanded && hovering; menuToken += 1; menuHeight = openHeight() }
    @ObservationIgnored private var menuHeight: CGFloat = 0
    @ObservationIgnored var openHeight: () -> CGFloat = { 0 }
    /// Open with the pointer away: no exit closes it until the pointer has come back.
    @ObservationIgnored private var staysOpen = false

    /// While it's open the pointer counts as still over the island, so the peek and alert timers wait too.
    /// Closed: if the pointer ended up outside, close, unless a peek (Ajustes… from the island's own menu) runs.
    /// Not at once: the item you picked runs just after the menu closes, and closing first would drop it (a Shelf
    /// conversion of the selection, which closing clears). A conversion it starts then keeps the island open.
    func menuClosed() {
        guard menuOpen else { return }
        menuToken += 1
        let token = menuToken
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard let self, self.menuOpen, self.menuToken == token else { return } // another menu opened meanwhile
            self.menuOpen = false
            guard !self.cursorInIsland() else { return }
            // What you picked made the island shorter and left the pointer outside: that isn't leaving. It stays
            // open until you come back and leave, as after picking a color.
            if self.peekReturn != nil {
                self.hovering = false
            } else if self.openHeight() < self.menuHeight - 0.5 {
                self.hovering = false
                self.staysOpen = true
                if self.calendar.draft.isEmpty { self.onHoverExpandedChange?(false) } // the keyboard goes back to your app
            } else { self.hover(false) }
        }
    }
    @ObservationIgnored private var menuToken = 0

    /// The Shelf finished converting: kept open only for that, it closes now if the pointer is away.
    func shelfIdle() {
        guard expanded, !hovering, !menuOpen, !cursorInIsland() else { return }
        hover(false)
    }

    /// A Herramientas pick ended. Closed meanwhile: nothing to hold. Pointer on the island: it closes as
    /// usual when you leave. Pointer away: it stays open until you come back and leave.
    func colorPickEnded() {
        guard expanded else { return tools.releaseIsland() }
        if cursorInIsland() { hover(true) } else { hovering = false } // hover(true) also ends the hold
    }

    func hover(_ inside: Bool, force: Bool = false) {
        if !inside && menuOpen { return } // the pointer went into the menu, not away
        if !inside && staysOpen && !force { return } // a late exit from the menu's own shrink
        staysOpen = false
        stopExitWatch()
        // An exit with the pointer still on the island isn't one: typing hides the cursor and the island
        // resizes as you type (Herramientas), and either can end SwiftUI's hover. No exit comes later
        // for a pointer it already thinks left, so the next mouse moves say when it really goes.
        if !inside, !force, expanded, hovering, cursorInIsland() { return watchForExit() }
        hovering = inside
        if !inside, picking, !force { return } // you're typing: it closes on ↩, ⎋ or a click elsewhere
        hoverTask?.cancel()
        if inside { tools.pointerEntered() }
        guard inside else {
            onHoverExpandedChange?(false)
            peeking = false
            storage.cancel()
            mirrorChosen = false // the camera never stays on for nobody, even while a clean holds the island open
            expanded = heldOpen // a clean in progress, or a color being picked, stays on screen
            return
        }
        guard !expanded else { onHoverExpandedChange?(true); return }
        peeking = true
        tap()
        guard !openOnClick else { return } // it waits, a little bigger, for the click
        // Short dwell so sweeping across the menu bar doesn't open it; the peek answers instantly meanwhile.
        hoverTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled, let self else { return }
            self.peeking = false
            self.openOnLiveActivity() // what started while it was closed counts too
            self.expanded = true
            self.onHoverExpandedChange?(true)
        }
    }

    /// The island was put under the pointer. If it leaves before the new view sees it, no exit would come.
    func pointerArrived() { hover(true); watchForExit() }

    @ObservationIgnored private var exitWatch: [Any] = []

    /// Mouse-move monitors, only from a swallowed exit until the pointer leaves: nothing runs while it rests.
    private func watchForExit() {
        let check = { [weak self] in
            guard let self, !self.exitWatch.isEmpty, !self.cursorInIsland() else { return }
            self.hover(false)
        }
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        exitWatch = [NSEvent.addGlobalMonitorForEvents(matching: moves) { _ in MainActor.assumeIsolated { check() } },
                     NSEvent.addLocalMonitorForEvents(matching: moves) { event in check(); return event }]
            .compactMap { $0 }
        onExitWatch?(true) // the key island then gets every move over it, not only inside its hover area
    }

    private func stopExitWatch() {
        guard !exitWatch.isEmpty else { return }
        exitWatch.forEach(NSEvent.removeMonitor)
        exitWatch = []
        onExitWatch?(false)
    }
    @ObservationIgnored var onExitWatch: ((Bool) -> Void)?

    /// A click on the closed island: opens it, with a tap on the trackpad.
    func click() {
        guard !expanded else { return }
        hoverTask?.cancel()
        tap()
        openOnLiveActivity()
        // No pointer on it (VoiceOver, Voice Control): it closes by itself, like a peek.
        guard hovering else { return peek(tab, for: 6) }
        expanded = true
        userOpened = true
        onHoverExpandedChange?(true)
    }

    /// A two-finger swipe on the closed island: sideways skips the song, down opens it.
    func swipe(_ direction: SwipeDirection) {
        guard !expanded else { return }
        switch direction {
        case .down: click()
        case .left, .right:
            guard media.nowPlaying != nil else { return }
            tap()
            media.send(direction == .left ? .next : .previous)
        }
    }
    enum SwipeDirection { case left, right, down }

    // MARK: Dropping files

    /// A file drag reached the island. Hover events don't arrive during a drag, so it opens by itself.
    func dragEntered() {
        guard !draggingOut else { return }
        hoverTask?.cancel()
        drop = .shelf
        peeking = false
        expanded = true
    }

    func dragExited() {
        drop = nil
        if !hovering, !dropPending { expanded = false }
    }

    func dropAccepted() { dropPending = true }

    /// A shelf file was dropped somewhere (or the drag was cancelled). No hover events arrived meanwhile,
    /// so check where the pointer is now and close if it left, which also returns the keyboard.
    func dragOutEnded() {
        draggingOut = false
        if hovering, !cursorInIsland() { hover(false) }
    }

    func dropFiles(_ urls: [URL], on zone: DropZone) {
        drop = nil
        dropPending = false
        guard !urls.isEmpty else { return dragExited() }
        switch zone {
        case .shelf:
            shelf.add(urls)
            show(tab: .shelf)
            // Show where they went, then get out of the way.
            hoverTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1.2))
                guard let self, !Task.isCancelled, !self.hovering else { return }
                self.expanded = false
            }
        case .airdrop:
            expanded = hovering
            shelf.airDrop(urls)
        }
    }

    /// ← / → move between tabs, stopping at the ends like a segmented control.
    func selectTab(offset: Int) {
        let tabs = rowSides.left + rowSides.right + [IslandTab.settings] // the row as drawn, Ajustes last
        guard expanded, alert == nil, let index = tabs.firstIndex(of: tab) else { return }
        let next = index + offset
        guard tabs.indices.contains(next) else { return }
        // Stepping through with the arrows passes Espejo the way pointing does: "Verme", camera off.
        if tabs[next] == .mirror { mirrorChosen = false; tab = .mirror } else { select(tabs[next]) }
    }

    /// A tab you chose (click or arrow). Choosing Música is the moment to ask for Automation, once:
    /// not when the island merely reopens on it as you sweep past the notch.
    /// The first-launch welcome is showing (until "Empezar", or until you pick a tab to explore).
    private(set) var welcome = false

    func showWelcome() {
        welcome = true
        expanded = true
    }

    func finishWelcome() {
        guard welcome else { return }
        welcome = false
        UserDefaults.standard.set(true, forKey: "welcomeShown")
    }

    func select(_ tab: IslandTab) {
        if hovering { finishWelcome() } // you picked a tab; a peek (copying, a shortcut) isn't you exploring
        if tab == .settings, self.tab != .settings { beforeSettings = self.tab }
        self.tab = tab
        if tab == .music { media.requestAccess() }
        if tab == .calendar { calendar.requestAccess() }
        if tab == .mirror { showMirror() }
    }

    /// The view was replaced (screen change) without an exit event; reset hover so nothing stays stuck open.
    func resetHover() { if hovering { hover(false, force: true) } }

    // MARK: Alerts and notices

    /// Shows an alert; one already up isn't covered: the new one waits its turn, so none is lost.
    /// An alert stays while the pointer is on it (you may be reaching for its button).
    private func present(_ alert: IslandAlert, sound: String, for seconds: Double = 5) {
        guard QA.env["ISLA_PROMO"] == nil else { return } // nor your devices or meetings
        if let current = self.alert {
            if current != alert, !queuedAlerts.contains(where: { $0.alert == alert }) {
                queuedAlerts.append((alert, sound, seconds))
            }
            return
        }
        self.alert = alert
        expanded = true
        NSSound(named: sound)?.play()
        alertTask?.cancel()
        alertTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            while let self, self.hovering, !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) }
            guard !Task.isCancelled, let self else { return }
            self.alert = nil
            if !self.queuedAlerts.isEmpty {
                let next = self.queuedAlerts.removeFirst()
                self.present(next.alert, sound: next.sound, for: next.seconds)
            } else if !self.held, !self.heldOpen, !self.welcome {
                self.expanded = false
            }
        }
    }
    @ObservationIgnored private var queuedAlerts: [(alert: IslandAlert, sound: String, seconds: Double)] = []

    func show(_ notice: IslandNotice, for seconds: Double = 4) {
        guard QA.env["ISLA_PROMO"] == nil else { return }
        self.notice = notice
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    func handle(_ event: BatteryEvent) {
        switch event {
        case .chargerConnected(let percent):
            show(.charging(percent: percent))
        case .deviceConnected(let device):
            if !expanded { show(tab: .battery) }
            show(.connected(device))
        case .macLow(let percent):
            present(.lowBattery(name: "MacBook", symbol: "laptopcomputer", percent: percent), sound: "Funk")
        case .deviceLow(let device, let percent):
            present(.lowBattery(name: device.name, symbol: device.symbol, percent: percent), sound: "Funk")
        }
    }

    // MARK: Stopwatch

    func toggleStopwatch() {
        stopwatch.isRunning ? stopwatch.pause(at: .now) : stopwatch.start(at: .now)
    }

    func resetStopwatch() { stopwatch.reset() }

    // MARK: Timer

    func startTimer(minutes: Int) {
        if alert == .timerDone { alert = nil }
        dropFocusAlerts()
        focus = nil
        run(Countdown(duration: TimeInterval(minutes * 60), from: .now)) { [weak self] in
            self?.show(tab: .timer)
            self?.present(.timerDone, sound: "Glass")
        }
    }

    private func run(_ countdown: Countdown, done: @escaping @MainActor () -> Void) {
        self.countdown = countdown
        countdownTask?.cancel()
        countdownTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(countdown.remaining(at: .now)))
            guard !Task.isCancelled, let self else { return }
            self.countdown = nil
            done()
        }
    }

    /// Ends the timer, or the whole focus session.
    func cancelTimer() {
        countdownTask?.cancel()
        countdown = nil
        focus = nil
        dropFocusAlerts()
    }

    // MARK: Focus (Pomodoro)

    func startFocus(_ plan: Focus.Plan) {
        focus = Focus(plan)
        resumeFocus()
    }

    /// Starts the phase that's waiting, or goes on from the pause.
    func resumeFocus() {
        dropFocusAlerts()
        guard let focus, countdown == nil else { return }
        let countdown = focus.countdown(at: .now)
        self.focus?.paused = nil
        run(countdown) { [weak self] in self?.focusPhaseEnded(late: Date.now.timeIntervalSince(countdown.endsAt)) }
    }

    func pauseFocus() {
        guard focus != nil, let countdown else { return }
        focus?.paused = countdown.remaining(at: .now)
        countdownTask?.cancel()
        self.countdown = nil
    }

    /// The session moved on: its last alert, on screen or waiting its turn, no longer holds.
    private func dropFocusAlerts() {
        queuedAlerts.removeAll { if case .focus = $0.alert { true } else { false } }
        if case .focus = alert { alert = nil }
    }

    /// Ends the rest early; the next round starts now.
    func skipRest() {
        guard let phase = focus?.phase, phase != .work else { return }
        countdownTask?.cancel()
        countdown = nil
        _ = focus?.finish()
        resumeFocus()
    }

    /// A rest starts by itself; work waits for you, so nothing runs (or counts) while you're away.
    private func focusPhaseEnded(late: TimeInterval) {
        guard var focus else { return }
        let wasWork = focus.phase == .work
        let completed = focus.finish(late: late)
        self.focus = focus
        if completed {
            refreshFocuses() // the day may have changed since the tab showed
            let count = focusesToday + 1
            if !focusDemo { UserDefaults.standard.set([Self.focusDay: count], forKey: "focusesToday") } // only today's is kept
            focusesToday = count
            resumeFocus()
        }
        guard completed || !wasWork else { return } // slept through: it just waits in the tab
        dropFocusAlerts() // the pointer left on the last one would keep this one waiting
        show(tab: .timer)
        present(.focus(focus.phase, minutes: focus.plan.minutes(focus.phase)), sound: "Glass", for: 8)
    }

    private(set) var focusesToday = 0
    /// Read when the tab shows: the day may have changed since.
    func refreshFocuses() {
        focusesToday = (UserDefaults.standard.dictionary(forKey: "focusesToday")?[Self.focusDay] as? Int) ?? 0
    }
    /// Your day, not UTC's (what .iso8601 uses on its own).
    private static var focusDay: String { Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()) }
    @ObservationIgnored private var focusDemo = false

    /// QA: a session in a given state, nothing saved: work, rest, paused, waiting, alert.
    func demoFocus(_ state: String) {
        focusDemo = true
        var demo = Focus(.classic)
        _ = demo.finish()
        if state != "rest" { _ = demo.finish() }
        if state == "rest" { demo.paused = 200 } else if state != "waiting" { demo.paused = 1122 }
        focus = demo
        focusesToday = 3
        if state == "work" || state == "rest" { resumeFocus() }
        if state == "alert" { present(.focus(.rest, minutes: 5), sound: "", for: 60) }
    }

    // MARK: Clipboard

    private func readPasteboard() {
        guard QA.env["ISLA_PROMO"] == nil else { return } // the video never shows what you copy
        let board = NSPasteboard.general
        guard board.changeCount != lastChangeCount else { return }
        lastChangeCount = board.changeCount
        guard !hiddenTabs.contains(.clipboard) else { return } // tab hidden: nothing is recorded
        let types = board.types ?? []
        guard ClipboardHistory.shouldRecord(types: types.map(\.rawValue)) else { return }

        // Text wins: Office/iWork and copied files also put a picture (of the cells, of the file icon) on the
        // pasteboard, but what people mean to copy there is the text. Images are only kept when there is no text.
        let content: ClipContent? =
            if let text = board.string(forType: .string) { .text(text) }
            else if let png = board.data(forType: .png) { .image(png, type: NSPasteboard.PasteboardType.png.rawValue) }
            else if let tiff = board.data(forType: .tiff) { .image(tiff, type: NSPasteboard.PasteboardType.tiff.rawValue) }
            else { nil }
        guard let content, record(content) else { return }
        // You copied or cut something: show it landing in the history, unless you're busy with the island.
        // Not with the pointer up there: the island would open under it and take the keyboard you're typing with.
        if showClipboardOnCopy, !expanded, alert == nil, drop == nil, !hiddenTabs.contains(.clipboard),
           !cursorNearIsland() {
            peek(.clipboard, for: 2.5, restore: true)
        }
    }

    /// Adds to the history; false when there was nothing worth keeping (blank text, a huge image).
    @discardableResult
    func record(_ content: ClipContent) -> Bool {
        guard let item = clipboard.add(content) else { return false }
        Task { [weak self] in await self?.loadThumbnail(item) }
        dropThumbnails()
        return true
    }

    private func loadThumbnail(_ item: ClipItem) async {
        guard case .image(let data, _) = item.content, thumbnails[item.id] == nil else { return }
        // Decoding a big image takes a moment: do it off the main thread.
        let image = await Task.detached(priority: .userInitiated) { Self.thumbnail(of: data) }.value
        guard let image, clipboard.items.contains(where: { $0.id == item.id }) else { return }
        thumbnails[item.id] = NSImage(cgImage: image, size: .zero)
    }

    private func dropThumbnails() {
        let ids = Set(clipboard.items.map(\.id))
        thumbnails = thumbnails.filter { ids.contains($0.key) }
    }

    func clearClipboard() {
        clipboard.clear()
        saveClipboard(now: true)
        ClipboardFile.forgetLeftovers()
        dropThumbnails()
    }

    func togglePin(_ item: ClipItem) { if !clipboard.togglePin(item.id) { NSSound.beep() } }

    func remove(_ item: ClipItem) {
        clipboard.remove(item.id)
        saveClipboard(now: true)
        dropThumbnails()
    }

    private var clipboardToSave: [ClipItem] { rememberClipboard ? clipboard.items : clipboard.items.filter(\.pinned) }
    /// What's in the file, so a copy that doesn't change it (nothing pinned, not remembering) writes nothing.
    @ObservationIgnored private var savedClipboard: [String] = []
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    private static func clipKey(_ item: ClipItem) -> String { "\(item.id) \(item.pinned)" }

    /// A second after the last change; at once when something is to be forgotten, or when quitting.
    private func saveClipboard(now: Bool = false) {
        saveTask?.cancel()
        let write = { [weak self] in
            guard let self else { return }
            let items = self.clipboardToSave, keys = items.map(Self.clipKey)
            guard keys != self.savedClipboard else { return }
            self.savedClipboard = keys
            ClipboardFile.save(items) { [weak self] in self?.savedClipboard = ["failed"] } // tried again at the next change
        }
        guard !now else { return write() }
        saveTask = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { write() }
        }
    }

    // MARK: Picking a copy (⌃⌥V)

    /// Searching the clipboard with the keyboard: type to filter, ↑ ↓ to choose, ↩ to copy (or paste), ⎋ to leave.
    private(set) var picking = false
    var pickQuery = "" { didSet { if picking, pickQuery != oldValue { pickIndex = 0; updatePick() } } }
    private(set) var pickResults: [ClipItem] = []
    private(set) var pickIndex = 0
    /// The tab to go back to, when picking opened the island.
    @ObservationIgnored private var pickReturn: IslandTab?

    /// ⌃⌥V, or Buscar in the tab. Again, it closes.
    func pickClipboard() {
        guard !picking else { return cancelPick() }
        guard !hiddenForFullScreen, drop == nil, !welcome, !hiddenTabs.contains(.clipboard) else { return NSSound.beep() }
        alert = nil // you asked for this; one waiting its turn still comes
        let previous = expanded ? peekReturn ?? pickReturn : tab
        peekTask?.cancel()
        hoverTask?.cancel() // a file just dropped on the Shelf would close the island in a moment
        peekReturn = nil
        select(.clipboard)
        expanded = true
        pickReturn = previous
        picking = true
        pickIndex = 0
        updatePick()
        onHoverExpandedChange?(true)
    }

    private func updatePick() {
        pickResults = clipboard.search(pickQuery, imageName: tr("Imagen", "Image"))
        pickIndex = max(0, min(pickIndex, pickResults.count - 1))
    }

    func movePick(_ offset: Int) {
        pickIndex = max(0, min(pickIndex + offset, pickResults.count - 1))
        // The keyboard stays in the search field, so VoiceOver has to be told.
        if pickResults.indices.contains(pickIndex) { AccessibilityNotification.Announcement(pickResults[pickIndex].accessibilityText).post() }
    }

    func choosePicked() { if pickResults.indices.contains(pickIndex) { choose(pickResults[pickIndex]) } }

    /// Copies it and gives the keyboard back; with "paste directly" on, also pastes it where you were typing.
    func choose(_ item: ClipItem) {
        copy(item)
        guard pasteDirectly, PasteKey.allowed else {
            endPick()
            onHoverExpandedChange?(false) // ready for your ⌘V, even with the pointer up here
            return peek(.clipboard, for: 0.9) // "Copiado", then it closes and goes back to the tab you had
        }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        expanded = false
        Task {
            try? await Task.sleep(for: .milliseconds(150)) // your app's window has to be key again
            // Switched apps meanwhile: it's copied, but not pasted where you didn't mean.
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == front { PasteKey.press() }
        }
    }

    /// ⎋, ⌃⌥V again, or the keyboard went elsewhere. Open under the pointer because you clicked it, it stays.
    func cancelPick() {
        guard picking else { return }
        if held { endPick() } else { expanded = false }
    }

    private func endPick() {
        guard picking else { return }
        picking = false
        pickQuery = ""
        pickResults = []
        if !hovering || !expanded { onHoverExpandedChange?(false) }
        // Still open with no pointer on it (VoiceOver chose another tab): nothing else would close it.
        guard expanded, !hovering, alert == nil, drop == nil else { return }
        peekTask?.cancel()
        peekTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, let self, !self.hovering, self.alert == nil, self.drop == nil, !self.heldOpen else { return }
            self.expanded = false
        }
    }

    /// QA: the picker as it looks, without taking the keyboard.
    func demoPick(_ query: String) {
        select(.clipboard)
        picking = true
        pickQuery = query
        updatePick()
        expanded = true
    }

    func copy(_ item: ClipItem) {
        let board = NSPasteboard.general
        board.clearContents()
        switch item.content {
        case .text(let text): board.setString(text, forType: .string)
        case .image(let data, let type): board.setData(data, forType: NSPasteboard.PasteboardType(type))
        }
        lastChangeCount = board.changeCount
        record(item.content)
        justCopied = item.id
        copiedTask?.cancel()
        copiedTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            self?.justCopied = nil
        }
    }

    private nonisolated static func thumbnail(of data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 320,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ] as CFDictionary)
    }
}
