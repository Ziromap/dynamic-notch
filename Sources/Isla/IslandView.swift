import IslaCore
import SwiftUI

/// Motion tuning. Apple doesn't publish the Dynamic Island's values; these are tuned by eye to match it.
/// `response` is roughly how long the move takes; lower damping = more bounce.
enum IslandMotion {
    /// Opening carries momentum, so it overshoots a little.
    static let expand = Animation.spring(response: 0.32, dampingFraction: 0.7)
    /// Closing settles with barely any bounce.
    static let collapse = Animation.spring(response: 0.26, dampingFraction: 0.88)
    static let peek = Animation.spring(response: 0.2, dampingFraction: 0.6)
    /// Content: shape leads, content follows right behind.
    static let contentIn = Animation.spring(response: 0.28, dampingFraction: 0.86).delay(0.04)
    static let contentOut = Animation.easeIn(duration: 0.1)
    /// Reduce Motion: a short, non-bouncy ease instead of springs.
    static let reduced = Animation.easeInOut(duration: 0.18)
}

struct IslandView: View {
    let model: IslandModel
    let notch: CGSize
    /// No notch: the island is a pill floating this far under the top edge (`NotchGeometry.floatGap`).
    var gap: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Expanded height range: IslandHeights, set in Ajustes (130–300 by default; longer content scrolls).
    /// Body insets below the tab row. 20 = outer corner radius (34) − card radius (14): concentric corners,
    /// and the same as the side inset.
    static let bodyTop: CGFloat = 6
    static let bodyInset: CGFloat = 20

    static func expandedSize(for notch: CGSize, content: CGFloat? = nil,
                             heights: IslandHeights = .standard) -> CGSize {
        let height = NotchGeometry.expandedHeight(content: content, chrome: notch.height + bodyTop + bodyInset,
                                                  min: heights.min, max: heights.max)
        // 570: room for 4 tabs plus the tab's tools right of the camera (see TabLayout.leftCount).
        return CGSize(width: max(notch.width + 390, 570) + 2 * IslandShape.maxEar, height: height)
    }

    /// The window is sized for the tallest island Ajustes allows plus room for the spring's overshoot, so it
    /// never resizes while animating or while you change the heights, and the bounce is never clipped
    /// (clipping it made the corners look square). Its empty area lets clicks through.
    /// Space between the island and the second activity's circle.
    static let bubbleGap: CGFloat = 6

    static func panelSize(for notch: CGSize) -> CGSize {
        let tallest = IslandHeights(min: IslandHeights.minRange.lowerBound, max: IslandHeights.maxRange.upperBound)
        let size = expandedSize(for: notch, content: .infinity, heights: tallest)
        return CGSize(width: size.width + 40, height: size.height + 24) // + the floating card's drop (floatDrop)
    }

    /// The floating card's tab row sits this much lower, clear of its rounded top (it has no notch to flank).
    static func floatDrop(gap: CGFloat) -> CGFloat { gap > 0 ? 8 : 0 }

    private var expanded: CGSize {
        var size = Self.expandedSize(for: notch, content: model.contentHeights[model.contentID], heights: model.heights)
        size.height += Self.floatDrop(gap: gap)
        return size
    }

    private var size: CGSize {
        if model.expanded { return expanded }
        var size = notch
        if model.hasActivity { size.width += CompactActivity.sideWidth(model) * 2 * compactScale }
        if model.peeking {
            // Click to open: 10 % bigger, a clear "you can click this". Hover to open: a short nudge.
            // Measured on the notch, so a wide island with activities grows as much as a bare one.
            if model.openOnClick { size.width += notch.width * 0.1; size.height += notch.height * 0.1 } else { size.width += 14; size.height += 5 }
        }
        size.width += 2 * IslandShape.ear(height: size.height, base: notch.height)
        return size
    }

    /// The floating pill is lower than a notch (26 pt, not 32): its live activity is drawn at 90 %.
    private var compactScale: CGFloat { gap > 0 ? Self.pillScale : 1 }
    private static let pillScale: CGFloat = 0.9

    /// The sensitive area's least width: wide around a pill with nothing on it (tucked away, it's hard to hit).
    /// With an activity it's in view and wide already, and a second one's circle sits right beside it.
    private var reach: CGFloat? { gap > 0 && !model.hasActivity ? NotchGeometry.reach(pill: notch, menuRoom: model.menuRoom).width : nil }
    /// Tucked away over the app's menus: only the screen's top edge calls it, so they can be clicked.
    private var edgeOnly: Bool { tucked && model.menuRoom < 0 }
    private var reachMargin: CGFloat { max(0, ((reach ?? 0) - size.width) / 2) }

    /// The closed pill's sensitive area as the app checks it, grown under the pointer (see `size`).
    static func pillArea(_ model: IslandModel, pill: CGSize) -> CGSize {
        let activity = pill.width + CompactActivity.sideWidth(model) * 2 * pillScale + 14
        let idle = max(pill.width + 14, NotchGeometry.reach(pill: pill, menuRoom: model.menuRoom).width)
        return CGSize(width: model.hasActivity ? activity : idle, height: pill.height + 5)
    }

    /// No notch and nothing going on: the pill tucks up out of sight, so no fake notch sits in the menu bar.
    /// Its place still answers the pointer (`contentShape` below): coming close, it drops down.
    private var tucked: Bool { gap > 0 && !model.expanded && !model.hasActivity && !model.peeking }

    private var tuckMotion: Animation {
        let motion = reduceMotion ? IslandMotion.reduced : .spring(response: 0.32, dampingFraction: 0.8)
        return tucked ? motion.delay(0.35) : motion
    }

    /// Only around something to see: the bare notch needs no outline.
    private var showsOutline: Bool { model.menuBar.isDark && (model.expanded || model.hasActivity || model.peeking) }

    private var outline: Color {
        // Increase Contrast: a clearly visible edge, as iOS does.
        let contrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        guard model.media.isPlaying, model.media.artwork != nil else { return .white.opacity(contrast ? 0.4 : 0.18) }
        return MusicWidget.glow(model.media.tint).opacity(contrast ? 0.7 : 0.4)
    }

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// The translucent theme in use: none with Reduce Transparency, and glass needs macOS 26.
    private var backdrop: IslandTheme? {
        guard model.theme != .classic, !reduceTransparency else { return nil }
        if #unavailable(macOS 26) { return nil } // both are Liquid Glass, new in macOS 26
        return model.theme
    }
    private var glassTheme: Bool { backdrop != nil }
    /// Cristal lets more through, so its gradient fades further: the lens at the edges is the point.
    private var clearGlass: Bool { backdrop == .glass }

    /// Glass only shows while open: closed, the island must stay black to blend with the notch.
    private var glass: Bool { glassTheme && model.expanded }

    private var animation: Animation {
        if reduceMotion { return IslandMotion.reduced }
        return model.expanded ? IslandMotion.expand : IslandMotion.collapse
    }

    var body: some View {
        let shape = IslandShape(baseHeight: notch.height, gap: gap)
        // The shape alone sets the size; content is an overlay, so its fixed expanded size can't hold
        // the island open while it shrinks (that made closing a dissolve instead of a shrink).
        // Glass under a black gradient, as on iOS 27: solid around the camera, clearer towards the bottom.
        // The gradient is never fully clear: macOS sends clicks and scrolls on see-through pixels to the
        // window behind, which let them fall through the open glass island.
        // One fill (two would harden the closed island's edge against the notch).
        shape.fill(LinearGradient(stops: [.init(color: .black, location: 0),
                                          // Cristal, as on iOS: solid black over the top ~60%, glass only in the bottom ~38%.
                                          .init(color: .black.opacity(glass && !clearGlass ? 0.85 : 1), location: clearGlass ? 0.62 : 0.3),
                                          .init(color: .black.opacity(glass ? (clearGlass ? 0.55 : 0.54) : 1), location: clearGlass ? 0.82 : 0.7),
                                          .init(color: .black.opacity(glass ? (clearGlass ? 0.15 : 0.3) : 1), location: 1)],
                                  startPoint: .top, endPoint: .bottom))
            // Only while open (kept mounted when closed, it cost ~3% CPU recomposing behind the notch).
            // It arrives under still-opaque black that eases off, so its colour never pops in mid-opening.
            // Its view is as big as the whole panel (past the tallest island and its bounce); inside it, the
            // glass takes the island's size on every frame, so its edge is always the outline's.
            .background(alignment: .top) {
                if #available(macOS 26, *) {
                    let panel = Self.panelSize(for: notch)
                    GrowingGlass(themed: glassTheme, shown: glass, clear: clearGlass, island: size, notchHeight: notch.height)
                        .frame(width: panel.width, height: panel.height)
                }
            }
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .top) {
            if model.expanded {
                ExpandedContent(model: model, notch: notch, floatDrop: Self.floatDrop(gap: gap),
                                viewport: expanded.height - Self.floatDrop(gap: gap) - notch.height - Self.bodyTop - Self.bodyInset,
                                shortest: Self.expandedSize(for: notch, content: 0, heights: model.heights).height
                                    - notch.height - Self.bodyTop - Self.bodyInset)
                    .padding(.horizontal, IslandShape.maxEar)
                    .padding(.top, Self.floatDrop(gap: gap))
                    // Fixed size: while the island shrinks the content is clipped, not re-laid out
                    // (re-layout changed its height mid-animation and cut the close short).
                    .frame(width: expanded.width, height: expanded.height, alignment: .top)
                    .transition(.island(reduceMotion: reduceMotion))
            } else if model.hasActivity {
                // Scaled for the pill, with the centre gap widened so it comes back to the pill's width.
                // A notch keeps its activity in the menu bar's row beside the camera; the pill, with no row
                // to line up with, keeps it centred as it grows under the pointer.
                CompactActivity(model: model, notchWidth: notch.width / compactScale, side: CompactActivity.sideWidth(model),
                                artwork: min(22, (notch.height - gap - 4) / compactScale))
                    .scaleEffect(compactScale)
                    .frame(width: size.width, height: gap > 0 ? size.height - gap : notch.height - gap)
                    .padding(.top, gap)
                    .transition(.island(reduceMotion: reduceMotion))
            }
            }
        .clipShape(shape)
        // On a dark menu bar a black island disappears: a faint edge shows where it is, like iOS in dark
        // mode, tinted with the cover while music plays. Drawn on the inner side, so it never spills out.
        .overlay {
            // The colour is a plain fill cut out by the stroke: its ease can't reach the stroke's path, which
            // follows the island's own spring. (An .animation(value:) on the stroke took over its size when
            // opening flips `glass`, so the outline grew on a different curve than the fill.)
            outline
                .animation(.easeInOut(duration: 0.35), value: outline)
                .padding(-4) // a step ahead of the stroke, even if a colour change lands mid-resize
                .mask { IslandShape(baseHeight: notch.height, open: gap == 0, gap: gap).stroke(lineWidth: 2) }
                .clipShape(shape)
                // Open glass always gets the edge, like iOS, whatever the menu bar behind it.
                // No ease of its own: it appears and goes with the island's spring, so it rides the bounce
                // (a 0.35 s fade had it show up only once the overshoot was over).
                .opacity(showsOutline || glass ? 1 : 0)
                .allowsHitTesting(false)
        }
        // Tucked away: up above the screen's edge (a fade with Reduce Motion), dropping down when the pointer comes.
        // Its own curve for these two only (the size keeps the island's spring), and it waits for a closing
        // island to finish shrinking before it goes up, so closing still reads as a shrink, not a dissolve.
        .animation(tuckMotion) { $0.offset(y: tucked && !reduceMotion ? -(size.height + 2) : 0).opacity(tucked ? 0 : 1) }
        // Floating pill: the see-through band above it counts too (the pointer rests on the screen's top edge),
        // with an all but invisible fill so macOS sends its events here and not to the menu bar. Closed, the
        // pill's whole place and, idle, some way to each side get it: an area that brings it down, and stays the
        // same once it's down (shrinking under the pointer, it would send the pill back up).
        .frame(minWidth: reach, alignment: .top)
        .background(alignment: .top) {
            // 0.005 rounds to 1/255: the least macOS still counts as "something here", too faint to see
            // even over a light menu bar (0.02 showed as a faint shadow).
            if gap > 0 { Rectangle().fill(.black.opacity(0.005)).frame(height: model.expanded ? gap + 1 : edgeOnly ? NotchGeometry.edgeHeight : size.height) }
        }
        .contentShape(gap > 0 ? AnyShape(TopStrip(height: edgeOnly ? NotchGeometry.edgeHeight : nil)) : AnyShape(shape))
        .onHover { model.hover($0) }
        // Only while closed: open, every click belongs to what's inside.
        .gesture(TapGesture().onEnded { model.click() }, including: model.expanded ? .subviews : .all)
        .accessibilityAddTraits(model.expanded ? [] : .isButton)
        .accessibilityAction(named: tr("Abrir Dynamic Notch", "Open Dynamic Notch")) { model.click() }
        // A second activity: its own small circle to the right, like the iPhone's split island.
        .overlay(alignment: .topTrailing) {
            let extras = CompactActivity.extras(model)
            HStack(spacing: Self.bubbleGap) {
                ForEach(extras, id: \.self) { extra in
                    // Its own edge colour: the cover's only when it is the music.
                    // On the pill: as high as its body (below the gap) and drawn at its scale.
                    ActivityBubble(model: model, activity: extra, size: (notch.height - gap) / compactScale,
                                   outline: showsOutline ? (extra == "music" ? outline : .white.opacity(0.18)) : nil)
                        .scaleEffect(compactScale)
                        .frame(width: notch.height - gap, height: notch.height - gap)
                        // Fades in once the island has settled, out at once when it opens: never rides its spring.
                        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.25).delay(reduceMotion ? 0 : 0.3)),
                                                removal: .opacity.animation(.easeOut(duration: 0.1))))
                }
            }
            .fixedSize()
            .padding(.top, gap)
            .offset(x: CGFloat(extras.count) * (notch.height - gap + Self.bubbleGap) - reachMargin)
            .animation(animation, value: extras)
        }
        // The way in when macOS hides Isla's menu bar icon behind the notch (it does when the bar is full).
        .contextMenu {
            Button(tr("Ajustes…", "Settings…")) { model.showSettings() }
            Divider()
            Button(tr("Salir de Dynamic Notch", "Quit Dynamic Notch")) { NSApp.terminate(nil) }
        }
        .onDrop(of: [.fileURL], delegate: IslandDrop(model: model, width: Self.expandedSize(for: notch).width))
        .animation(animation, value: model.expanded)
        .animation(animation, value: model.hasActivity)
        .animation(animation, value: model.expanded ? 0 : CompactActivity.sideWidth(model)) // music → AirPods notice…
        .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.34, dampingFraction: 0.82),
                   value: expanded.height)
        // Click to open: it grows with the same bounce as opening, so the 10 % reads as alive.
        .animation(reduceMotion ? IslandMotion.reduced : model.openOnClick ? IslandMotion.expand : IslandMotion.peek, value: model.peeking)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// The top of a rectangle, or all of it with nil.
private struct TopStrip: Shape {
    var height: CGFloat?
    func path(in rect: CGRect) -> Path { Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: height ?? rect.height)) }
}

// MARK: - Content materializing from blur, like the Dynamic Island

private struct Materialize: ViewModifier {
    let hidden: Bool
    let blur: Bool

    func body(content: Content) -> some View {
        content
            .blur(radius: hidden && blur ? 10 : 0)
            .scaleEffect(hidden && blur ? 0.85 : 1, anchor: .top)
            .opacity(hidden ? 0 : 1)
    }
}

extension AnyTransition {
    /// Enters right after the shape starts growing (so the shape leads) and leaves quickly ahead of it.
    static func island(reduceMotion: Bool) -> AnyTransition {
        let modifier = AnyTransition.modifier(active: Materialize(hidden: true, blur: !reduceMotion),
                                              identity: Materialize(hidden: false, blur: !reduceMotion))
        return .asymmetric(insertion: modifier.animation(reduceMotion ? IslandMotion.reduced : IslandMotion.contentIn),
                           removal: modifier.animation(IslandMotion.contentOut))
    }

    @MainActor static func blurSwap(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : AnyTransition(.blurReplace)
    }
}

// MARK: - Expanded

private struct ExpandedContent: View {
    /// The Shelf as a list: whole names and kinds, where the icons cut long names short.
    @AppStorage("shelfList") private var shelfList = false
    let model: IslandModel
    let notch: CGSize
    /// The floating card's lower tab row (IslandView.floatDrop): less room for what grows to the maximum.
    var floatDrop: CGFloat = 0
    /// Height available to the tab's content.
    let viewport: CGFloat
    /// The viewport at the minimum height. Short content centers in this, not in `viewport`: that one
    /// animates with the island, and centering in it slid the content along with the shape.
    let shortest: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The colour of what's running in `tab`, as the closed island shows it; nil when nothing runs there.
    private func liveColor(_ tab: IslandTab) -> Color? {
        switch tab {
        case .timer: model.countdown != nil ? model.timerColor : nil
        case .stopwatch: model.stopwatch.isRunning ? .orange : nil
        case .music: model.media.isPlaying ? MusicWidget.glow(model.media.tint) : nil
        case .calendar: model.calendar.soon?.tint
        default: nil
        }
    }

    private func tabs(_ group: [IslandTab]) -> some View {
        HStack(spacing: 3) {
            ForEach(group, id: \.self) { tab in
                Button { model.select(tab) } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 27, height: 24)
                        // Something running there (stopwatch going, music playing…) tints its icon.
                        .foregroundStyle(liveColor(tab) ?? (model.tab == tab ? .white : .white.opacity(0.38)))
                        .background(model.tab == tab ? .white.opacity(0.14) : .clear, in: Capsule())
                }
                .buttonStyle(PressScale())
                .onHover { model.hoverTab(tab, $0) }
                .help(tab.title)
                .accessibilityLabel(tab.title)
                .accessibilityValue(liveColor(tab) != nil ? tr("En curso", "Running") : "")
                .accessibilityAddTraits(model.tab == tab ? .isSelected : [])
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top row shares the notch's height; tabs on the left, title/tools on the right, nothing under the camera.
            // The side columns are sized from the notch, so nothing can slide under the camera.
            let side = (IslandView.expandedSize(for: notch).width - 2 * IslandShape.maxEar - notch.width) / 2 - 8
            HStack(spacing: 0) {
                // The tabs you chose, on the side you chose (TabLayout.sides), then Ajustes last: at
                // most 6 × 27 + gaps = 177 pt left, (3 + Ajustes) × 27 + gaps + 6 + tools (50) + 10 = 183 pt
                // right; both fit in `side` (187.5).
                // Both groups sit the same distance from the camera, so the row reads as one set around it.
                let sides = model.rowSides
                tabs(sides.left)
                    .frame(width: side, alignment: .trailing)
                Spacer(minLength: notch.width + 16)
                HStack(spacing: 0) {
                    tabs(sides.right + [.settings])
                    Spacer(minLength: 6)
                    if model.alert == nil, model.drop == nil {
                        switch model.tab {
                        case .clipboard: ClipboardTools(model: model)
                        case .shelf where !model.shelf.shelf.items.isEmpty:
                            ToolButton(icon: shelfList ? "square.grid.2x2" : "list.bullet",
                                       label: shelfList ? tr("Ver como iconos", "View as Icons") : tr("Ver como lista", "View as List")) {
                                withAnimation(.spring(response: 0.35, dampingFraction: 1)) { shelfList.toggle() }
                            }
                        case .battery:
                            ToolButton(icon: model.arrangingSections ? "checkmark" : "arrow.up.arrow.down",
                                       label: model.arrangingSections ? tr("Listo", "Done") : tr("Ordenar secciones", "Arrange sections")) {
                                withAnimation(.spring(response: 0.35, dampingFraction: 1)) { model.arrangingSections.toggle() }
                            }
                        case .music where model.media.nowPlaying != nil:
                            // Lyrics show in the classic player: asking for the covers puts the lyrics away.
                            let covers = model.coverFlow && !model.lyrics
                            ToolButton(icon: covers ? "music.note" : "square.stack.fill",
                                       label: covers ? tr("Reproductor clásico", "Classic player") : tr("Ver carátulas", "Show covers")) {
                                withAnimation(.spring(response: 0.4, dampingFraction: 1)) {
                                    if covers { model.coverFlow = false } else { model.lyrics = false; model.coverFlow = true }
                                }
                            }
                        default: EmptyView()
                        }
                    }
                }
                .padding(.trailing, 10)
                .frame(width: side)
            }
            .frame(height: notch.height)
            .zIndex(1) // above the content, so a glow reaching up passes behind the tab icons

            let id = model.contentID
            let overflows = (model.contentHeights[id] ?? 0) > viewport + 0.5
            ScrollView(.vertical, showsIndicators: false) {
                Group {
                    if let zone = model.drop {
                        DropZones(target: zone)
                    } else if let alert = model.alert {
                    AlertView(alert: alert, startFocus: { model.resumeFocus() })
                } else if model.welcome {
                    WelcomeView(model: model)
                } else {
                    switch model.tab {
                    case .clock: ClockWidget(seconds: model.clockSeconds)
                    case .settings: SettingsWidget(model: model)
                    case .mirror: MirrorWidget(model: model)
                    case .calendar: CalendarWidget(calendar: model.calendar)
                    case .music: MusicWidget(media: model.media, volume: model.volume, coverFlow: model.coverFlow,
                                            lyrics: model.lyrics ? model.lyricsStore : nil, toggleLyrics: { model.lyrics.toggle() },
                                            // The island's maximum less the player row, the controls and their gaps.
                                            lyricsHeight: max(60, model.heights.max - notch.height - IslandView.bodyTop
                                                                  - IslandView.bodyInset - 46 - 30 - 20 - floatDrop))
                    case .stopwatch: StopwatchWidget(model: model)
                    case .timer: TimerWidget(model: model)
                    case .clipboard: ClipboardWidget(model: model, room: model.heights.max - notch.height - IslandView.bodyTop - IslandView.bodyInset - floatDrop)
                    case .shelf: ShelfWidget(model: model, room: model.heights.max - notch.height - IslandView.bodyTop - IslandView.bodyInset - floatDrop)
                    case .notes: QuickNotesWidget(model: model, room: model.heights.max - notch.height - IslandView.bodyTop - IslandView.bodyInset)
                    case .tools: ToolsWidget(tools: model.tools)
                    case .battery:
                        // The sections in your order (the tab's arrange button), a line between each.
                        let sections = model.visibleSections
                        Group {
                        if model.arrangingSections {
                            VStack(alignment: .leading, spacing: 6) {
                                SectionTitle(tr("Arrastra para ordenar", "Drag to arrange"))
                                ForEach(sections, id: \.self) { SystemSectionRow(model: model, section: $0) }
                                SystemSectionEnd(model: model)
                            }
                        } else {
                        VStack(spacing: 6) {
                            ForEach(Array(sections.enumerated()), id: \.element) { index, section in
                                if index > 0 { SectionDivider() }
                                switch section {
                                case .performance: PerformanceSection(performance: model.performance)
                                case .agents: AgentSection(meter: model.agents, model: model)
                                case .awake: KeepAwakeSection(awake: model.awake)
                                case .batteries: BatteryWidget(power: model.power)
                                case .storage: StorageSection(storage: model.storage)
                                }
                            }
                        }
                        }
                        }
                        .onDisappear { model.arrangingSections = false } // closing the island or the tab ends it
                    }
                    }
                }
                .frame(maxWidth: .infinity)
                // Natural height, measured before the min-height frame below.
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if model.expanded { model.contentHeights[id] = $0 } }
                // Short content sits centered in the minimum height.
                .frame(minHeight: shortest)
                // Room for the bottom fade: scrolled to the end, the last row sits fully above it.
                .padding(.bottom, overflows ? 18 : 0)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDisabled(!overflows && model.tab != .notes && model.tab != .shelf && !model.picking) // disabling reaches the note's, Shelf's and clipboard search's own scroll views
            // Content that doesn't scroll may spill past its box (the cover's glow): the island's own shape
            // still clips at its edge.
            .scrollClipDisabled(!overflows)
            // Past the maximum, the last row fades out instead of being cut (a scroll edge, not a wall).
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(overflows ? 0 : 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 18)
                }
                // Same reason: the mask reaches past the sides and top unless the content scrolls under the tabs.
                .padding(.horizontal, -IslandView.bodyInset)
                // Up to the island's top, so only the island's own edge cuts a glow.
                .padding(.top, overflows ? 0 : -IslandView.bodyTop - notch.height)
                .padding(.bottom, overflows ? 0 : -IslandView.bodyInset) // and down to the island's bottom edge
            }
            .id(id)
            .transition(.blurSwap(reduceMotion: reduceMotion))
            .frame(height: viewport)
            .padding(.horizontal, IslandView.bodyInset)
            .padding(.top, IslandView.bodyTop)
            .padding(.bottom, IslandView.bodyInset)
        }
        .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 0.86), value: model.tab)
        .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 0.86), value: model.alert)
    }
}

/// Apple-style press feedback: shrinks the instant it's pressed, springs back on release.
/// By a tenth at most, and never more than 6 pt: on a wide row a tenth would be a jump.
struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .visualEffect { [pressed = configuration.isPressed] label, geometry in
                label.scaleEffect(pressed ? max(0.9, 1 - 6 / max(geometry.size.width, 1)) : 1)
            }
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Files dragged onto the island: the left half shelves them, the right half sends them by AirDrop.
private struct IslandDrop: DropDelegate {
    let model: IslandModel
    let width: CGFloat

    private func zone(_ info: DropInfo) -> DropZone { info.location.x < width / 2 ? .shelf : .airdrop }

    // Only files: a tab dragged around in Ajustes must not open the drop zones.
    func validateDrop(info: DropInfo) -> Bool { !model.draggingOut && info.hasItemsConforming(to: [.fileURL]) }
    func dropEntered(info: DropInfo) { model.dragEntered() }
    func dropExited(info: DropInfo) { model.dragExited() }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        if model.drop != nil { model.drop = zone(info) }
        return DropProposal(operation: .copy)
    }

    func performDrop(info: DropInfo) -> Bool {
        let zone = zone(info)
        model.dropAccepted()
        let providers = info.itemProviders(for: [.fileURL])
        let found = DroppedURLs(count: providers.count)
        let group = DispatchGroup()
        for (i, provider) in providers.enumerated() {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { @Sendable url, _ in // called on a background queue
                found.set(i, url)
                group.leave()
            }
        }
        group.notify(queue: .main) { [model] in
            MainActor.assumeIsolated { model.dropFiles(found.urls, on: zone) }
        }
        return true
    }
}

/// URLs arriving from item providers on background threads, kept in drop order.
private final class DroppedURLs: @unchecked Sendable {
    private let lock = NSLock()
    private var slots: [URL?]
    init(count: Int) { slots = Array(repeating: nil, count: count) }
    func set(_ index: Int, _ url: URL?) { lock.withLock { slots[index] = url } }
    var urls: [URL] { lock.withLock { slots.compactMap { $0 } } }
}

/// What shows through the open island, under the black gradient: macOS 26's own glass (AppKit's view,
/// which unlike SwiftUI's doesn't change look with the keyboard).
/// Desenfoque: the regular, frosted glass, which follows System Settings › Appearance (clear ↔ tinted).
/// Cristal: the clear glass of the iPhone's island, which bends what's behind it at the edges like a lens.
///
/// Hands the glass the island's size on every frame of the spring. It takes a SwiftUI view: on the
/// AppKit one itself, Animatable is ignored, and a shrinking island's glass jumped ahead of its outline.
/// Mounted while closed too, without the glass: a new view has no size to grow from, and trailed the opening.
@available(macOS 26, *)
private struct GrowingGlass: View, @MainActor Animatable {
    let themed: Bool
    let shown: Bool
    let clear: Bool
    var island: CGSize
    let notchHeight: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(island.width, island.height) }
        set { island = CGSize(width: newValue.first, height: newValue.second) }
    }

    var body: some View {
        ZStack {
            // Until the island has shrunk back: a view on its way out gets no more sizes, and the glass stayed big.
            if themed, shown || island.height > notchHeight * 1.1 + 6 { // past the closed island grown under the pointer
                SystemGlass(clear: clear, island: island, notchHeight: notchHeight)
                    .opacity(shown ? 1 : 0).animation(.easeOut(duration: 0.25), value: shown)
                    .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.25)), removal: .identity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }
}

/// The glass lights and bends what's behind it at its own edges, so it must end where the island ends:
/// as big as the whole panel, its edges were cut off and only the flat blur of its middle showed (glass
/// over colourful windows, near black over plain ones). The view stays panel-sized; the glass inside it
/// takes the island's size on every frame of the spring, so the two never drift apart (GrowingGlass).
@available(macOS 26, *)
private struct SystemGlass: NSViewRepresentable {
    let clear: Bool
    let island: CGSize
    let notchHeight: CGFloat

    final class Holder: NSView {
        let glass = NSGlassEffectView()
        var island = CGSize.zero
        var notchHeight: CGFloat = 0
        override var isFlipped: Bool { true }
        override func layout() { super.layout(); place() } // bounds are only known once laid out

        /// The island's body, as IslandShape draws it: inside the ears, with its bottom corner radius.
        /// The top corners sit above the window, so only the bottom ones show.
        func place() {
            let ear = IslandShape.ear(height: island.height, base: notchHeight)
            let corner = max(0, min(10 + max(0, island.height - notchHeight) * 0.35, 34,
                                    (island.width - 2 * ear) / 2, island.height / 2))
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            glass.frame = CGRect(x: (bounds.width - island.width) / 2 + ear, y: -corner,
                                 width: max(0, island.width - 2 * ear), height: island.height + corner)
            glass.cornerRadius = corner
            CATransaction.commit()
        }
    }

    func makeNSView(context: Context) -> Holder {
        let holder = Holder()
        holder.glass.appearance = NSAppearance(named: .darkAqua)
        holder.addSubview(holder.glass)
        return holder
    }

    func updateNSView(_ holder: Holder, context: Context) {
        holder.glass.style = clear ? .clear : .regular
        holder.island = island
        holder.notchHeight = notchHeight
        holder.place()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Holder, context: Context) -> CGSize? { nil }
}

