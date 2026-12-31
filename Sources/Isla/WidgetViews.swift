import IslaCore
import SwiftUI

// MARK: - Compact live activity (beside the notch)

struct CompactActivity: View {
    let model: IslandModel
    let notchWidth: CGFloat
    /// Width of each side, from `sideWidth`: worked out once by the island, so shape and content agree.
    let side: CGFloat
    /// The cover's size: smaller in the floating pill, which is lower than a notch.
    var artwork: CGFloat = 22
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Gap from the island's outer edge: about what's left above and below the 22 pt artwork in the 32 pt
    /// island, so its rounded corners sit concentric with the island's.
    static let inset: CGFloat = 6

    var body: some View {
        HStack(spacing: 0) {
            leading.frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, Self.inset).frame(width: side)
            Spacer(minLength: notchWidth)
            trailing.lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, Self.inset).frame(width: side)
        }
        .frame(width: notchWidth + 2 * side)
        .id(activityID)
        .transition(.blurSwap(reduceMotion: reduceMotion))
        .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 0.8), value: activityID)
    }

    /// Width of each side, like iPhone: it hugs what it shows, and both sides take the wider one so the
    /// island stays centred on the notch.
    static func sideWidth(_ model: IslandModel) -> CGFloat {
        let trailing: CGFloat
        switch activity(model) {
        case "timer", "stopwatch":
            // Room for the digits shown now ("00:10"), or for hours once past one.
            // shortcut: the width is read when the island redraws, not as the time ticks; the minute the
            // clock crosses an hour the digits shrink a little (minimumScaleFactor) until the next redraw.
            let now = Date()
            let seconds = model.countdown.map { $0.remaining(at: now).rounded(.up) } ?? model.stopwatch.elapsed(at: now)
            trailing = textWidth(seconds >= 3600 ? "0:00:00" : "00:00")
        case let id where id.hasPrefix("event-"):
            trailing = model.calendar.soon.map { textWidth(CalendarWidget.until($0.start, now: Date())) } ?? 22
        case "shelf": trailing = textWidth("\(model.shelf.shelf.items.count)")
        case "awake": trailing = textWidth(model.awake.length == nil ? "∞" : KeepAwake.countdownSample)
        case "music": trailing = 21
        case let id where id.hasPrefix("inUse"): trailing = 16 // a dot or the microphone
        case "volume": trailing = VolumeBar.width // just the bar: no percentage beside it
        default: trailing = 18 + textWidth("100%") // ring and level of a device notice
        }
        return max(22, trailing) + inset + 6 // content, outer inset, gap to the notch
    }

    private static func textWidth(_ text: String) -> CGFloat {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        return ceil((text as NSString).size(withAttributes: [.font: font]).width) + 2
    }

    private var activityID: String { Self.activity(model) }

    /// Priority: a notice (connect/charge) briefly wins, then the timer (it will interrupt you),
    /// then the stopwatch, an event about to start, then music.
    static func activity(_ model: IslandModel) -> String {
        if case .volume = model.notice { return "volume" } // one id while you press: no swap at each step
        if let notice = model.notice { return "\(notice)" }
        return running(model).first ?? "music"
    }

    /// Everything going on, most important first (no notices: they only flash by).
    static func running(_ model: IslandModel) -> [String] {
        var all: [String] = []
        if model.countdown != nil { all.append("timer") }
        if model.stopwatch.isRunning { all.append("stopwatch") }
        if let event = model.calendar.soon { all.append("event-\(event.id)") }
        if model.media.isPlaying { all.append("music") }
        if model.showsShelfCount { all.append("shelf") }
        if model.awake.isOn { all.append("awake") } // last: it only says the screen stays on
        return all
    }

    /// Like iPhone with more than one thing going on: the next ones wait in small circles beside the island,
    /// three live activities at most (the island and two circles).
    static func extras(_ model: IslandModel) -> [String] {
        guard model.notice == nil, !model.expanded, !model.menusInTheWay else { return [] }
        // A circle's click opens a tab: not one hidden in Ajustes.
        let shown = running(model).dropFirst().filter { model.visibleTabs.contains(tab(for: $0)) }
        return Array(shown.prefix(2))
    }

    static func tab(for activity: String) -> IslandTab {
        switch activity {
        case "timer": .timer
        case "stopwatch": .stopwatch
        case "music": .music
        case "shelf": .shelf
        case "awake": .battery
        default: .calendar
        }
    }

    @ViewBuilder private var leading: some View {
        switch model.notice {
        case .connected(let device): DeviceConnectedIcon(symbol: device.symbol)
        case .charging: Image(systemName: "bolt.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(.green)
                .symbolEffect(.bounce, options: .nonRepeating, value: model.notice)
        case .volume(let level):
            Image(systemName: level == 0 ? "speaker.slash.fill" : "speaker.wave.3.fill", variableValue: Double(level) / 100)
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
        case .inUse(let camera, _):
            // macOS's own colours: green for the camera, orange for the microphone.
            Image(systemName: camera ? "video.fill" : "mic.fill")
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(camera ? .green : .orange)
                .symbolEffect(.bounce, options: .nonRepeating, value: model.notice)
                .accessibilityLabel(camera ? tr("Cámara en uso", "Camera in use") : tr("Micrófono en uso", "Microphone in use"))
        case nil:
            if let countdown = model.countdown {
                // Like iOS: a small ring that empties as time runs out.
                TimelineView(.periodic(from: .secondBoundary, by: 1)) { context in
                    // Steps once a second without animating, for the same CPU reason as the digits.
                    ProgressRing(value: 1 - countdown.progress(at: context.date), color: model.timerColor, lineWidth: 2.6)
                        .frame(width: 15, height: 15)
                }
            } else if model.stopwatch.isRunning {
                Image(systemName: "stopwatch.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.orange)
            } else if let event = model.calendar.soon {
                Image(systemName: "calendar").font(.system(size: 13, weight: .semibold)).foregroundStyle(event.tint)
                    .symbolEffect(.bounce, options: .nonRepeating, value: event.id)
            } else if activityID == "awake" {
                Image(systemName: "cup.and.saucer.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    .accessibilityLabel(tr("Mantener despierto", "Keep awake"))
            } else if activityID == "shelf" {
                Image(systemName: "doc.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    .accessibilityLabel(tr("Archivos en el Estante", "Files on the Shelf"))
            } else {
                Artwork(image: model.media.artwork, size: artwork, radius: artwork * 0.27)
            }
        }
    }

    @ViewBuilder private var trailing: some View {
        switch model.notice {
        case .connected(let device):
            // AirPods report levels a few seconds after connecting: read the latest reading, not the first.
            if let level = (model.power.devices.first { $0.id == device.id } ?? device).lowest {
                LevelBadge(level: level)
            }
        case .charging(let percent): LevelBadge(level: percent, charging: true)
        case .volume(let level): VolumeBar(level: level)
        case .inUse(let camera, let mic):
            if camera && mic {
                Image(systemName: "mic.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.orange)
                    .accessibilityLabel(tr("Micrófono en uso", "Microphone in use"))
            } else {
                Circle().fill(camera ? Color.green : .orange).frame(width: 7, height: 7).accessibilityHidden(true)
            }
        case nil where activityID.hasPrefix("event-"):
            if let event = model.calendar.soon {
                // Steps on the event's own minute marks, without animating (same CPU reason as the digits).
                TimelineView(.periodic(from: event.start, by: 60)) { context in
                    // The tick only says when to redraw; the time left comes from the clock.
                    let _ = context.date
                    Text(CalendarWidget.until(event.start, now: Date()))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(event.tint)
                }
            }
        case nil where activityID == "shelf":
            Text("\(model.shelf.shelf.items.count)")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
                .contentTransition(.numericText())
                .accessibilityLabel(tr("\(model.shelf.shelf.items.count) \(model.shelf.shelf.items.count == 1 ? "archivo" : "archivos") en el Estante",
                                        "\(model.shelf.shelf.items.count) \(model.shelf.shelf.items.count == 1 ? "file" : "files") on the Shelf"))
        case nil where activityID == "awake":
            // The time left, by the second while it counts down (like the Timer activity).
            model.awake.countdown()
                .font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
        case nil where activityID == "music":
            Waveform(colors: model.media.palette.isEmpty ? [model.media.tint] : model.media.palette, playing: model.media.isPlaying).frame(width: 21)
        case nil:
            TimelineView(.periodic(from: .secondBoundary, by: 1)) { context in
                Text(compactTime(at: context.date))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(model.timerColor)
                    // No digit-roll here: this view can stay up for minutes, and any per-second animation
                    // keeps SwiftUI redrawing (~10% CPU measured). The expanded views animate instead.
            }
        }
    }

    private func compactTime(at now: Date) -> String {
        if let countdown = model.countdown { return TimeFormat.duration(countdown.remaining(at: now).rounded(.up)) }
        return TimeFormat.duration(model.stopwatch.elapsed(at: now))
    }
}

/// The second activity's circle, beside the island. A click opens the island on its tab.
struct ActivityBubble: View {
    let model: IslandModel
    let activity: String
    let size: CGFloat
    let outline: Color?

    var body: some View {
        Button { model.peek(CompactActivity.tab(for: activity), for: 6) } label: {
            icon
                .frame(width: size, height: size)
                .background(.black, in: Circle())
                .overlay { if let outline { Circle().strokeBorder(outline, lineWidth: 1) } }
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .help(label)
        .accessibilityLabel(label)
        .accessibilityHint(tr("Abre Dynamic Notch en esta actividad", "Opens Dynamic Notch on this activity"))
    }

    private var label: String {
        switch activity {
        case "stopwatch": tr("Cronómetro en marcha", "Stopwatch running")
        case "music": tr("Reproduciendo: \(model.media.nowPlaying?.title ?? "")", "Now playing: \(model.media.nowPlaying?.title ?? "")")
        case "shelf": tr("\(model.shelf.shelf.items.count) en el Estante", "\(model.shelf.shelf.items.count) on the Shelf")
        case "awake": tr("Mantener despierto", "Keep awake")
        default: tr("Próximo evento: \(model.calendar.soon?.title ?? "")", "Next event: \(model.calendar.soon?.title ?? "")")
        }
    }

    @ViewBuilder private var icon: some View {
        switch activity {
        // No timer case: the timer always comes first, so it's never the second activity.
        case "stopwatch":
            Image(systemName: "stopwatch.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.orange)
        case "music":
            Artwork(image: model.media.artwork, size: size - 10, radius: (size - 10) / 2)
        case "shelf":
            Text("\(model.shelf.shelf.items.count)")
                .font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
        case "awake":
            Image(systemName: "cup.and.saucer.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
        default:
            Image(systemName: "calendar").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(model.calendar.soon?.tint ?? .white)
        }
    }
}

/// The volume as a bar, like the iPhone's: it follows each key press.
struct VolumeBar: View {
    static let width: CGFloat = 40
    let level: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule().fill(.white.opacity(0.22))
            .overlay(alignment: .leading) {
                GeometryReader { box in
                    Capsule().fill(.white).frame(width: box.size.width * CGFloat(level) / 100)
                }
            }
            .frame(width: Self.width, height: 5)
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.9), value: level)
            .accessibilityElement()
            .accessibilityLabel(tr("Volumen \(level) %", "Volume \(level)%"))
    }
}

/// The AirPods pop in like on iPhone: blurred and small, then a springy bounce into place.
private struct DeviceConnectedIcon: View {
    let symbol: String
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .scaleEffect(shown ? 1 : 0.3)
            .blur(radius: shown ? 0 : 6)
            .rotationEffect(.degrees(shown ? 0 : -25))
            .symbolEffect(.bounce, options: .nonRepeating, value: shown)
            .onAppear {
                if reduceMotion { shown = true; return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.1)) { shown = true }
            }
    }
}

/// Ring + percentage; the ring fills up from empty when it appears.
private struct LevelBadge: View {
    let level: Int
    var charging = false
    var lowPower = false
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var color: Color { lowPower ? .yellow : levelColor(level, charging: charging) }

    var body: some View {
        HStack(spacing: 4) {
            ProgressRing(value: shown ? Double(level) / 100 : 0, color: color, lineWidth: 2.4)
                .frame(width: 14, height: 14)
            Text("\(level)%")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .onAppear {
            if reduceMotion { shown = true; return }
            withAnimation(.spring(response: 0.8, dampingFraction: 0.9).delay(0.15)) { shown = true }
        }
    }
}

func levelColor(_ level: Int, charging: Bool = false) -> Color {
    if charging { return .green }
    return level <= 20 ? .red : .green
}

struct ProgressRing: View {
    let value: Double
    let color: Color
    var lineWidth: CGFloat = 3

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.25), lineWidth: lineWidth)
            Circle().trim(from: 0, to: max(0, min(1, value)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

// MARK: - Alerts

struct AlertView: View {
    let alert: IslandAlert
    let startFocus: () -> Void

    var body: some View {
        switch alert {
        case .focus(let phase, let minutes):
            FocusAlert(phase: phase, minutes: minutes, start: startFocus)
        case .timerDone:
            Label(tr("¡Tiempo!", "Time’s Up!"), systemImage: "bell.fill")
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .foregroundStyle(.orange)
                .symbolEffect(.bounce, options: .repeat(3))
        case .cleanable(let bytes):
            HStack(spacing: 16) {
                Image(systemName: "sparkles")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.bounce, options: .nonRepeating)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Puedes liberar \(Storage.format(bytes))", "You can free up \(Storage.format(bytes))")).font(.system(size: 20, weight: .semibold, design: .rounded))
                    Text(tr("Abre Sistema para limpiar cachés", "Open System to clear caches")).font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .foregroundStyle(.white)
                Spacer()
            }
        case .meeting(let event):
            MeetingAlert(event: event)
        case .update(let version):
            HStack(spacing: 16) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.bounce, options: .nonRepeating)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Dynamic Notch \(version) disponible", "Dynamic Notch \(version) Available"))
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                    Text(tr("Mira las novedades y descárgala desde GitHub", "See what’s new and download it from GitHub"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .foregroundStyle(.white)
                Spacer()
                Button { NSWorkspace.shared.open(UpdateChecker.releases) } label: {
                    Text(tr("Ver", "View"))
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .foregroundStyle(.black)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(PressScale())
                .accessibilityAddTraits(.isLink)
            }
        case .lowBattery(let name, let symbol, let percent):
            HStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.pulse)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Batería baja", "Low Battery")).font(.system(size: 20, weight: .semibold, design: .rounded))
                    Text(tr("Carga \(name)", "Charge \(name)")).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                Spacer()
                LevelBadge(level: percent).scaleEffect(1.6)
                    .padding(.trailing, 12)
            }
        }
    }
}

/// A focus phase ended: time to rest (already counting), or ready for the next round when you are.
private struct FocusAlert: View {
    let phase: Focus.Phase
    let minutes: Int
    let start: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var title: String { phase == .work ? tr("Se acabó el descanso", "Break’s Over") : tr("Toca descansar", "Time for a Break") }
    private var detail: String {
        phase == .work ? tr("Siguiente enfoque: \(minutes) min", "Next focus: \(minutes) min")
            : phase == .longRest ? tr("Cuatro enfoques hechos: \(minutes) min para ti", "Four rounds done: \(minutes) min for you")
            : tr("\(minutes) min lejos de la pantalla", "\(minutes) min away from the screen")
    }

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: phase.icon)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(phase.color)
                .symbolEffect(.bounce, options: .nonRepeating, isActive: !reduceMotion)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 20, weight: .semibold, design: .rounded))
                Text(detail).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            }
            .foregroundStyle(.white)
            Spacer(minLength: 8)
            if phase == .work {
                Button(action: start) {
                    Text(tr("Empezar", "Start"))
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .foregroundStyle(.black)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(PressScale())
            }
        }
        .accessibilityElement(children: .contain)
        .onAppear { AccessibilityNotification.Announcement("\(title). \(detail)").post() }
    }
}

extension Focus.Phase {
    var icon: String { self == .work ? "target" : "cup.and.saucer.fill" }
    /// Orange like any timer; green, you're free.
    var color: Color { self == .work ? .orange : .green }
}

extension IslandModel {
    var timerColor: Color { focus?.phase.color ?? .orange }
}

// MARK: - Clock

struct ClockWidget: View {
    var seconds = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Without seconds it only needs to wake on each new minute.
        // Started on a whole minute, so both rates land exactly on the turn of the minute.
        let start = Calendar.current.dateInterval(of: .minute, for: .now)?.start ?? .now
        TimelineView(.periodic(from: start, by: seconds ? 1 : 60)) { context in
            VStack(spacing: 2) {
                Text(context.date, format: seconds ? .dateTime.hour().minute().second() : .dateTime.hour().minute())
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .tracking(-1)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .foregroundStyle(.white)
            .animation(reduceMotion ? nil : .default, value: context.date)
        }
    }
}

// MARK: - Stopwatch

struct StopwatchWidget: View {
    let model: IslandModel

    var body: some View {
        HStack {
            RoundButton(title: tr("Reiniciar", "Reset"), tint: .gray) { model.resetStopwatch() }
                .disabled(model.stopwatch == Stopwatch())
            Spacer()
            // Redraws at display rate only while running.
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !model.stopwatch.isRunning)) { context in
                Text(TimeFormat.duration(model.stopwatch.elapsed(at: context.date), hundredths: true))
                    .font(.system(size: 40, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            Spacer()
            RoundButton(title: model.stopwatch.isRunning ? tr("Detener", "Stop") : tr("Iniciar", "Start"),
                        tint: model.stopwatch.isRunning ? .red : .green) { model.toggleStopwatch() }
        }
    }
}

// MARK: - Music

struct MusicWidget: View {
    let media: MediaMonitor
    let volume: SystemVolume
    var coverFlow = false
    /// Turned on with the lyrics button: nil while off.
    var lyrics: LyricsStore? = nil
    var toggleLyrics: (() -> Void)? = nil
    /// Height the lyrics may take: what's left of the island's maximum under the player.
    var lyricsHeight: CGFloat = 120
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        player.task { // only while the tab is open
            while !Task.isCancelled {
                if media.isPlaying { media.other.forget() } else { media.other.refresh(except: media.nowPlaying?.player.bundleID) }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    @ViewBuilder private var player: some View {
        // Lyrics take the covers' place, like Música's lyrics view: the player with the words under it.
        if !media.isPlaying, let app = media.other.app {
            OtherPlayerView(other: media.other, app: app, volume: volume)
        } else if let now = media.nowPlaying, coverFlow, lyrics == nil {
            CoverFlowPlayer(media: media, now: now) { centredControls(now); permissionNote(now) }
                .onAppear { media.resync(); media.readModes() }
        } else if let now = media.nowPlaying {
            // Two rows, like the iOS expanded player: track and controls, then progress.
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    // The track opens its player, like tapping it on iPhone.
                    Button { media.openPlayer() } label: {
                        HStack(spacing: 12) {
                            // A new song turns the cover over, like iOS's player in landscape.
                            ZStack {
                                Artwork(image: media.artwork, size: 46, radius: 11)
                                    .id(now.trackKey)
                                    .transition(.coverFlip(reduceMotion: reduceMotion))
                            }
                                // The cover's own colours glowing behind it, like Música on iPhone.
                                .background {
                                    if let art = media.artwork {
                                        // Soft and wide: the cover's colours washing into the island, not a halo.
                                        ZStack {
                                            // The cover's average colour, lifted so even a dark cover glows.
                                            Circle().fill(Self.glow(media.tint)).frame(width: 90, height: 90)
                                                .blur(radius: 34).opacity(0.18)
                                            Image(nsImage: art).resizable().scaledToFill()
                                                .frame(width: 46, height: 46)
                                                .clipped()
                                                .saturation(1.3)
                                                .scaleEffect(1.9)
                                                .blur(radius: 30)
                                                .opacity(0.22) // a light cover (white) still only tints the black
                                        }
                                        .allowsHitTesting(false)
                                        .accessibilityHidden(true)
                                    }
                                }
                            // The old title blurs out to the left as the next one slides in from the right.
                            // A ZStack, so both overlap during the swap instead of sitting side by side.
                            ZStack(alignment: .leading) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(now.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                                    Text(now.artist.isEmpty ? now.player.displayName : now.artist)
                                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.55))
                                }
                                .lineLimit(1)
                                .id(now.trackKey)
                                .transition(.trackSlide(reduceMotion: reduceMotion))
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScale())
                    .help(tr("Abrir \(now.player.displayName)", "Open \(now.player.displayName)"))
                    .accessibilityLabel(now.artist.isEmpty ? now.title : "\(now.title), \(now.artist)")
                    .accessibilityHint(tr("Abre \(now.player.displayName)", "Opens \(now.player.displayName)"))
                    Spacer(minLength: 8)
                    Waveform(colors: media.palette.isEmpty ? [media.tint] : media.palette, playing: now.isPlaying).frame(width: 22)
                    HStack(spacing: 2) {
                        MediaButton(symbol: "backward.fill", label: tr("Anterior", "Previous")) { media.send(.previous) }
                        MediaButton(symbol: now.isPlaying ? "pause.fill" : "play.fill",
                                    label: now.isPlaying ? tr("Pausar", "Pause") : tr("Reproducir", "Play"), size: 20) { media.send(.playpause) }
                        MediaButton(symbol: "forward.fill", label: tr("Siguiente", "Next")) { media.send(.next) }
                    }
                }
                .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.35, dampingFraction: 0.85),
                           value: now.trackKey)
                if let lyrics { LyricsLines(store: lyrics, now: now, height: lyricsHeight) { media.seek(to: $0) } }
                controlsRow(now)
                permissionNote(now)
            }
            .onAppear { media.resync(); media.readModes() } // the truth, not the estimate, whenever you look
        } else {
            VStack(spacing: 6) {
                Image(systemName: "music.note").font(.system(size: 26, weight: .medium)).foregroundStyle(.white.opacity(0.35))
                Text(tr("Nada sonando · reproduce algo en Música, Spotify u otra app", "Nothing playing · play something in Music, Spotify or another app"))
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.4))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

extension MusicWidget {

    /// Shuffle, progress, repeat and volume: the second row of both player styles.
    func controlsRow(_ now: NowPlaying) -> some View {
        HStack(spacing: 14) {
            if let shuffle = media.shuffle {
                ModeButton(symbol: "shuffle", label: tr("Aleatorio", "Shuffle"), on: shuffle) { media.toggleShuffle() }
            }
            if now.elapsed != nil {
                // Ticks once a second while the tab is open; the player is only asked while it plays.
                TimelineView(.periodic(from: .secondBoundary, by: 1)) { context in
                    TrackProgress(now: now, date: context.date) { media.seek(to: $0) }
                        // While it plays, checks the player's own clock every 10 s so the bar never drifts
                        // ahead (and jumps back on pause); every 3 s while it looks stuck at the end.
                        .onChange(of: context.date) {
                            if now.isPlaying { media.resync(after: stuckAtEnd(now, at: context.date) ? 3 : 10) }
                        }
                }
            } else {
                Spacer()
            }
            if let mode = media.repeatMode {
                ModeButton(symbol: mode == .one ? "repeat.1" : "repeat",
                           label: mode == .one ? tr("Repetir esta canción", "Repeat One") : tr("Repetir", "Repeat"), on: mode != .off) { media.cycleRepeat() }
            }
            lyricsButton
            if let level = volume.level {
                VolumeControl(level: level) { volume.set($0) }
            }
        }
    }
    @ViewBuilder var lyricsButton: some View {
        if let toggleLyrics {
            ModeButton(symbol: "quote.bubble", label: tr("Letra (la busca en LRCLIB.net)", "Lyrics (looked up on LRCLIB.net)"),
                       on: lyrics != nil, action: toggleLyrics)
        }
    }

    @ViewBuilder func permissionNote(_ now: NowPlaying) -> some View {
        if media.needsPermission {
            Button { CalendarMonitor.openPrivacySettings("Privacy_Automation") } label: {
                Text(tr("Los botones necesitan permiso: activa \(now.player.displayName) en Ajustes › Privacidad y seguridad › Automatización › Dynamic Notch (si ya lo está, apágalo y enciéndelo)",
                        "The buttons need permission: turn on \(now.player.displayName) in System Settings › Privacy & Security › Automation › Dynamic Notch (if it’s already on, turn it off and on)"))
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.leading)
            }
            .buttonStyle(PressScale())
        }
    }

    /// The album view's controls, as the old landscape player had them: the bar across, then the buttons in the
    /// middle (shuffle and repeat beside them) and the volume at the edge.
    func centredControls(_ now: NowPlaying) -> some View {
        VStack(spacing: 4) {
            if now.elapsed != nil {
                TimelineView(.periodic(from: .secondBoundary, by: 1)) { context in
                    TrackProgress(now: now, date: context.date) { media.seek(to: $0) }
                        .onChange(of: context.date) {
                            if now.isPlaying { media.resync(after: stuckAtEnd(now, at: context.date) ? 3 : 10) }
                        }
                }
                .padding(.horizontal, 24)
            }
            ZStack {
                HStack(spacing: 14) {
                    if let shuffle = media.shuffle {
                        ModeButton(symbol: "shuffle", label: tr("Aleatorio", "Shuffle"), on: shuffle) { media.toggleShuffle() }
                    }
                    MediaButton(symbol: "backward.fill", label: tr("Anterior", "Previous")) { media.send(.previous) }
                    MediaButton(symbol: now.isPlaying ? "pause.fill" : "play.fill",
                                label: now.isPlaying ? tr("Pausar", "Pause") : tr("Reproducir", "Play"), size: 22) { media.send(.playpause) }
                    MediaButton(symbol: "forward.fill", label: tr("Siguiente", "Next")) { media.send(.next) }
                    if let mode = media.repeatMode {
                        ModeButton(symbol: mode == .one ? "repeat.1" : "repeat",
                                   label: mode == .one ? tr("Repetir esta canción", "Repeat One") : tr("Repetir", "Repeat"), on: mode != .off) { media.cycleRepeat() }
                    }
                    lyricsButton
                }
                if let level = volume.level {
                    HStack { Spacer(); VolumeControl(level: level) { volume.set($0) } }
                }
            }
        }
    }

    /// The cover's colour at glow strength: same hue, more saturated and bright.
    static func glow(_ tint: Color) -> Color {
        guard let rgb = NSColor(tint).usingColorSpace(.deviceRGB) else { return tint }
        // Grey, white or no cover yet: a neutral glow, not the pink that hue 0 would give.
        if rgb.saturationComponent < 0.12 { return Color(white: max(0.75, rgb.brightnessComponent)) }
        return Color(hue: rgb.hueComponent, saturation: min(1, rgb.saturationComponent * 1.3 + 0.15),
                     brightness: max(0.75, rgb.brightnessComponent))
    }

    /// Playing but the estimate already reached the end: the next broadcast was missed.
    fileprivate func stuckAtEnd(_ now: NowPlaying, at date: Date) -> Bool {
        guard now.isPlaying, let duration = now.duration, let position = now.position(at: date) else { return false }
        return position >= duration - 0.5
    }
}

struct TrackProgress: View {
    let now: NowPlaying
    let date: Date
    let onSeek: (TimeInterval) -> Void
    /// While dragging, the times follow your finger, not the song. Tied to the track it started on.
    @State private var scrub: (track: String, value: Double)?

    var body: some View {
        let duration = now.duration ?? 0
        let dragged = scrub.flatMap { $0.track == now.trackKey ? $0.value : nil }
        let position = dragged.map { $0 * duration } ?? now.position(at: date) ?? 0
        HStack(spacing: 10) {
            Text(Self.short(position)).frame(width: 34, alignment: .trailing)
            PillSlider(value: duration > 0 ? min(1, position / duration) : 0, label: tr("Posición", "Position")) { value, done in
                let sameTrack = scrub.map { $0.track == now.trackKey } ?? true
                scrub = done ? nil : (now.trackKey, value)
                if done, sameTrack { onSeek(value * duration) } // the song changed under your finger: drop it
            }
            .disabled(duration <= 0)
            Text(now.duration.map { "-" + Self.short(max(0, $0 - position)) } ?? "")
                .frame(width: 40, alignment: .leading)
        }
        .font(.system(size: 11, weight: .semibold, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(.white.opacity(0.5))
    }

    /// "1:03" like Apple's players, not "01:03".
    static func short(_ seconds: TimeInterval) -> String {
        let text = TimeFormat.duration(seconds)
        return text.hasPrefix("0") && text.count == 5 ? String(text.dropFirst()) : text
    }
}

struct VolumeControl: View {
    let level: Float
    let onChange: (Float) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: level == 0 ? "speaker.slash.fill" : "speaker.wave.\(level < 0.34 ? 1 : level < 0.67 ? 2 : 3).fill",
                  variableValue: Double(level))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 18)
            // Live while dragging: you hear the change as you move it.
            PillSlider(value: Double(level), label: tr("Volumen", "Volume")) { value, _ in onChange(Float(value)) }
                .frame(width: 84)
        }
    }
}

/// Apple-style slider: a thin capsule that thickens while you hold it. Tap or drag anywhere on it.
/// `onChange(value, done)` fires while dragging and once more with `done` when you let go.
struct PillSlider: View {
    let value: Double
    let label: String
    let onChange: (Double, Bool) -> Void
    @State private var dragging = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        GeometryReader { proxy in
            let fraction = max(0, min(1, value))
            Capsule().fill(.white.opacity(0.18))
                .overlay(alignment: .leading) {
                    Capsule().fill(.white.opacity(dragging ? 1 : 0.85)).frame(width: proxy.size.width * fraction)
                }
                .frame(height: dragging ? 9 : 5)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    dragging = true
                    onChange(max(0, min(1, drag.location.x / proxy.size.width)), false)
                }.onEnded { drag in
                    dragging = false
                    onChange(max(0, min(1, drag.location.x / proxy.size.width)), true)
                })
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: dragging)
        }
        .frame(height: 16)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(value * 100)) %")
        .accessibilityAdjustableAction { direction in
            onChange(max(0, min(1, value + (direction == .increment ? 0.05 : -0.05))), true)
        }
    }
}

/// Shuffle / repeat: lit when on, like Música's own buttons.
struct ModeButton: View {
    let symbol: String
    let label: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(on ? .black : .white.opacity(0.55))
                .frame(width: 24, height: 22)
                .background(on ? .white.opacity(0.9) : .white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(on ? tr("Activado", "On") : tr("Desactivado", "Off"))
    }
}

struct MediaButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 15
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 36, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(label)
    }
}

struct Artwork: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom))
            .overlay {
                if let image {
                    Image(nsImage: image).resizable().scaledToFill().transition(.opacity)
                } else {
                    Image(systemName: "music.note").font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .animation(.easeOut(duration: 0.25), value: image != nil)
    }
}

/// iOS-style bouncing bars, in a gradient of the cover's colours. Core Animation runs the bounce in the window server,
/// so hours of music cost the app almost nothing (SwiftUI redrawing it cost 5–13% CPU).
/// Still when paused or with Reduce Motion.
struct Waveform: NSViewRepresentable {
    let colors: [Color]
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> WaveformView { WaveformView() }

    func updateNSView(_ view: WaveformView, context: Context) {
        view.colors = colors.map { NSColor($0).cgColor }
        view.update(playing: playing, animate: playing && !reduceMotion)
    }
}

final class WaveformView: NSView {
    private static let rest: [CGFloat] = [0.45, 0.8, 0.6, 0.95, 0.5]
    private let bars = (0..<5).map { _ in CALayer() }
    private var animating: Bool?  // nil: never applied, so the first update always sets the bars
    /// The bars are a mask over a left-to-right gradient, so the colours flow across them.
    private let gradient = CAGradientLayer()
    private let barMask = CALayer()

    var colors: [CGColor] = [] {
        didSet {
            guard colors != oldValue else { return }
            gradient.colors = colors.count == 1 ? [colors[0], colors[0]] : colors
        }
    }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 21, height: 14))
        wantsLayer = true
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        gradient.mask = barMask
        layer?.addSublayer(gradient)
        bars.forEach { barMask.addSublayer($0); $0.cornerRadius = 1.3; $0.backgroundColor = .white }
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var intrinsicContentSize: NSSize { NSSize(width: 21, height: 14) }

    // Real sound, when the meter hears it; otherwise the bars' own animation.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            AudioMeter.shared.stopListening(self)
            if live { show(nil) } // back to its own animation, so it isn't left frozen if reused
            return
        }
        AudioMeter.shared.listen(self) { [weak self] levels in self?.show(levels) }
    }

    private var live = false
    private var lastStyle: (playing: Bool, animate: Bool)?

    private func show(_ levels: [Float]?) {
        // Reduce Motion (or paused): the bars stay still whatever the meter says.
        guard let levels, lastStyle?.animate == true else {
            if live, let style = lastStyle { live = false; animating = nil; update(playing: style.playing, animate: style.animate) }
            return
        }
        if !live { live = true; bars.forEach { $0.removeAllAnimations() } }
        CATransaction.begin()
        // A few readings long, eased: Core Animation glides from where each bar is, so it never steps.
        CATransaction.setAnimationDuration(0.12)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        for (bar, level) in zip(bars, levels) {
            bar.transform = CATransform3DMakeScale(1, 0.15 + 0.85 * CGFloat(level), 1)
        }
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        barMask.frame = bounds
        for (i, bar) in bars.enumerated() { // placed, not animated in from 0×0
            bar.bounds = CGRect(x: 0, y: 0, width: 2.6, height: 14)
            bar.position = CGPoint(x: bounds.midX + CGFloat(i - 2) * 4.6, y: bounds.midY)
        }
        CATransaction.commit()
    }

    func update(playing: Bool, animate: Bool) {
        lastStyle = (playing, animate)
        // Still bars (Reduce Motion) are cheap to reset, so pausing still lowers them.
        guard !live, animate != animating || !animate else { return }
        animating = animate
        for (i, bar) in bars.enumerated() {
            bar.removeAllAnimations()
            let still = playing ? Self.rest[i] : 0.25
            bar.transform = CATransform3DMakeScale(1, still, 1)
            guard animate else { continue }
            let bounce = CAKeyframeAnimation(keyPath: "transform.scale.y")
            // Like a level meter: uneven jumps at uneven times, louder in the middle (where voices and
            // bass sit), and each bar on its own loop length so the bars never fall into step.
            // Used when the real meter (AudioMeter) is off or hears nothing.
            let loudness = [0.7, 0.95, 1, 0.9, 0.75][i]
            let steps = 14
            var levels = (0..<steps).map { _ in loudness * Double.random(in: 0.22...1) }
            levels.append(levels[0]) // loops without a jump
            var times = (0..<steps).map { Double($0) + Double.random(in: -0.3...0.3) }.map { max(0, $0) / Double(steps) }
            times[0] = 0
            times.append(1)
            bounce.values = levels
            bounce.keyTimes = times.map { NSNumber(value: $0) }
            bounce.duration = Double(steps) * Double.random(in: 0.16...0.21)
            bounce.calculationMode = .cubic
            bounce.repeatCount = .infinity
            bar.add(bounce, forKey: "bounce")
        }
    }
}

/// Small capsule button for the island's top-right tools.
struct ToolButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 22, height: 22)
                .background(.white.opacity(0.14), in: Capsule())
        }
        .buttonStyle(PressScale())
        .help(label)
        .accessibilityLabel(label)
    }
}

// MARK: - Shelf

/// Under the shelved files: what you can do with the selection, or how to make one.
struct ShelfBar: View {
    let shelf: ShelfModel
    let tip: Bool
    static let height: CGFloat = 32 // its row and the gap above

    var body: some View {
        HStack(spacing: 12) {
            status
            Spacer(minLength: 8)
            // Every action is here, for the selection: one place, so nothing is offered twice.
            if shelf.selected.isEmpty {
                textButton(tr("Vaciar", "Clear")) { shelf.clear() }
                    .help(tr("Quitar todo del estante; tus archivos no se tocan y las copias convertidas van a la Papelera",
                             "Remove everything from the Shelf; your files are left alone and converted copies go to the Trash"))
                textButton(tr("Seleccionar todo", "Select All")) { shelf.selectAll() }
                    .help(tr("Seleccionar todo (⌘A)", "Select All (⌘A)"))
            } else {
                textButton(tr("Quitar", "Remove")) { shelf.removeSelected() }
                    .help(tr("Quitar la selección del estante; tus archivos no se tocan y las copias convertidas van a la Papelera",
                             "Remove the selection from the Shelf; your files are left alone and converted copies go to the Trash"))
                convert
                textButton(tr("Deseleccionar", "Deselect")) { shelf.selected = [] }
                // The main action: what the Shelf is for, getting files somewhere else.
                Button { shelf.airDrop(shelf.selection) } label: {
                    Label("AirDrop", systemImage: "dot.radiowaves.up.forward")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 11).frame(height: 24)
                        .background(.white.opacity(0.95), in: Capsule())
                }
                .buttonStyle(PressScale())
                .help(tr("Enviar la selección por AirDrop", "Send the selection with AirDrop"))
            }
        }
        .frame(height: 24)
        .padding(.top, 8)
    }

    @ViewBuilder private var status: some View {
        let text: String? = if let batch = shelf.batch {
            tr("Convirtiendo \(min(batch.done + 1, batch.total)) de \(batch.total)…", "Converting \(min(batch.done + 1, batch.total)) of \(batch.total)…")
        } else if let note = shelf.note {
            note
        } else if !shelf.selected.isEmpty {
            shelf.selected.count == 1 ? tr("1 seleccionado", "1 selected")
                : tr("\(shelf.selected.count) seleccionados", "\(shelf.selected.count) selected")
        } else if tip {
            tr("Haz clic para seleccionar · ⋯ para más opciones", "Click to select · ⋯ for more options")
        } else { nil }
        if let text {
            Text(text).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                .contentTransition(.numericText())
        }
    }

    /// The formats every kind in the selection can take, grouped by kind.
    @ViewBuilder private var convert: some View {
        let options = FileConversion.batchOptions(for: shelf.selection.map(\.pathExtension))
        if !options.isEmpty {
            Menu {
                ForEach(options, id: \.kind) { group in
                    Section(title(group.kind)) {
                        ForEach(group.targets, id: \.self) { ext in
                            Button(tr("\(title(group.kind)) a \(ext.uppercased())", "\(title(group.kind)) to \(ext.uppercased())")) {
                                shelf.convertSelected(group.kind, to: ext)
                            }
                        }
                    }
                }
            } label: {
                Text(tr("Convertir", "Convert"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(shelf.batch == nil ? 0.6 : 0.25))
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .disabled(shelf.batch != nil)
            .help(tr("Convertir la selección a otro formato; los originales no se tocan", "Convert the selection to another format; the originals are left alone"))
        }
    }

    private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white.opacity(0.6))
    }

    private func title(_ kind: FileConversion.Kind) -> String {
        switch kind {
        case .images: tr("Imágenes", "Images")
        case .videos: tr("Vídeos", "Videos")
        case .audio: tr("Audio", "Audio")
        }
    }
}

/// The two places a dragged file can go, like iOS: keep it, or AirDrop it.
struct DropZones: View {
    let target: DropZone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            zone(.shelf, icon: "tray.and.arrow.down.fill", title: tr("Estante", "Shelf"), detail: tr("Guárdalo para arrastrarlo luego", "Keep it to drag out later"))
            zone(.airdrop, icon: "dot.radiowaves.up.forward", title: "AirDrop", detail: tr("Envíalo a un dispositivo cercano", "Send it to a nearby device"))
        }
        .frame(height: 88)
        .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.25, dampingFraction: 0.75), value: target)
    }

    private func zone(_ zone: DropZone, icon: String, title: String, detail: String) -> some View {
        let on = target == zone
        return VStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 22, weight: .semibold))
                .symbolEffect(.bounce, value: on)
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(detail).font(.system(size: 11, weight: .medium)).opacity(0.6)
        }
        .foregroundStyle(on ? (zone == .airdrop ? Color.blue : .white) : .white.opacity(0.5))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(on ? 0.16 : 0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(on ? 0.35 : 0.12), style: StrokeStyle(lineWidth: 1.5, dash: on ? [] : [5, 4]))
        }
    }
}

struct ShelfWidget: View {
    let model: IslandModel
    /// The island's tallest content: past it the files scroll and the bar below them stays in view.
    let room: CGFloat
    @State private var gridHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The first time, a line saying files can be selected; gone once you select one.
    @AppStorage("shelfTipSeen") private var tipSeen = false
    @AppStorage("shelfList") private var list = false
    private var shelf: ShelfModel { model.shelf }

    var body: some View {
        Group {
            if shelf.shelf.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray").font(.system(size: 24))
                    Text(tr("Arrastra archivos al notch para guardarlos aquí o enviarlos por AirDrop", "Drag files to the notch to keep them here or send them with AirDrop"))
                        .font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.45))
            } else {
                VStack(spacing: 0) {
                ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: list ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 78), spacing: 8)],
                          spacing: list ? 4 : 8) {
                    ForEach(shelf.shelf.items, id: \.self) { url in
                        ShelfTile(url: url, thumbnail: shelf.thumbnails[url], model: model, list: list)
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                }
                .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 0.85),
                           value: shelf.shelf.items)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { gridHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: gridHeight == 0 ? nil : min(gridHeight, max(80, room - ShelfBar.height))) // unmeasured: its own height
                ShelfBar(shelf: shelf, tip: !tipSeen)
                }
            }
        }
        .onAppear { shelf.prune() }
        .onChange(of: shelf.selected.isEmpty) { _, empty in if !empty { tipSeen = true } }
    }
}

/// A shelved file: a click selects it (⇧ for a range), a double click opens it; drag it out to any app
/// (always as a copy, with the rest of the selection if it's selected); ⋯ (on hover) or right-click for more.
struct ShelfTile: View {
    let url: URL
    let thumbnail: NSImage?
    let model: IslandModel
    /// A row with the whole name and the file's kind, instead of an icon over a name cut to two lines.
    var list = false
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shelf: ShelfModel { model.shelf }
    private var selected: Bool { shelf.selected.contains(url) }
    @State private var pressed = false

    /// "Imagen PNG", "Documento PDF"…: in the app's language, which the system's own names don't follow.
    private var kind: String {
        let ext = url.pathExtension.uppercased()
        switch FileConversion.kind(of: ext) {
        case .images: return tr("Imagen \(ext)", "\(ext) image")
        case .videos: return tr("Vídeo \(ext)", "\(ext) video")
        case .audio: return tr("Audio \(ext)", "\(ext) audio")
        case nil: return ext == "PDF" ? tr("Documento PDF", "PDF document")
            : ext.isEmpty ? tr("Archivo", "File") : tr("Archivo \(ext)", "\(ext) file")
        }
    }

    private var icon: some View {
        Group {
            if let thumbnail { Image(nsImage: thumbnail).resizable().scaledToFit() }
            else { Image(systemName: "doc.fill").font(.system(size: list ? 16 : 26)).foregroundStyle(.white.opacity(0.5)) }
        }
        .frame(width: list ? 28 : 48, height: list ? 28 : 48)
        .overlay { if shelf.converting.contains(url) { ProgressView().controlSize(.small) } }
    }

    var body: some View {
        Group {
            if list {
                HStack(spacing: 10) {
                    icon
                    VStack(alignment: .leading, spacing: 1) {
                        Text(url.lastPathComponent)
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1).truncationMode(.middle) // the extension always shows
                        Text(kind)
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 44) // room for ⋯ and ✕
                }
                .padding(.leading, 22) // past the ✓
                .padding(.vertical, 5)
            } else {
                VStack(spacing: 4) {
                    icon
                    Text(url.lastPathComponent)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(height: 26, alignment: .top)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
        }
        .background(.white.opacity(selected ? 0.2 : hovering ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1.5)
            }
        }
        .overlay {
            FileDragSource(url: url, files: selected ? shelf.selection : [url],
                           image: thumbnail ?? NSWorkspace.shared.icon(forFile: url.path),
                           actions: actions, conversions: conversions, remove: removal,
                           onClick: { range, count in
                               // The double click's first click changed the selection: undone, so opening leaves the selection as it was.
                               if count == 2 { shelf.undoClick(url); NSWorkspace.shared.open(url) }
                               else if count == 1 { shelf.click(url, range: range) }
                           },
                           onPress: { pressed = $0 },
                           onStart: { model.draggingOut = true }, onEnd: { model.dragOutEnded() })
        }
        .overlay(alignment: list ? .leading : .topLeading) {
            if selected {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 14))
                    .symbolRenderingMode(.palette).foregroundStyle(.black, .white)
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: list ? .trailing : .topTrailing) {
            if hovering {
                HStack(spacing: 2) {
                    // An AppKit menu, not SwiftUI's: this button goes away as the pointer moves into the menu,
                    // and a SwiftUI menu's items would go with it, doing nothing when picked.
                    Button {
                        ShelfMenu.make(actions: actions, conversions: conversions, remove: removal)
                            .popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
                    } label: {
                        Image(systemName: "ellipsis.circle.fill").font(.system(size: 14))
                            .symbolRenderingMode(.palette).foregroundStyle(.black, .white.opacity(0.8))
                    }
                    .buttonStyle(PressScale())
                    .help(tr("Más opciones", "More options"))
                    .accessibilityLabel(tr("Más opciones para \(url.lastPathComponent)", "More options for \(url.lastPathComponent)"))
                    Button(action: removal.1) {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 14))
                            .symbolRenderingMode(.palette).foregroundStyle(.black, .white.opacity(0.8))
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(tr("Quitar \(url.lastPathComponent) del estante", "Remove \(url.lastPathComponent) from the Shelf"))
                }
                .padding(4)
            }
        }
        // Like the buttons: it gives a little the instant it's pressed, and springs back.
        .scaleEffect(pressed && !reduceMotion ? 0.95 : 1)
        .animation(.spring(response: 0.2, dampingFraction: 0.6), value: pressed)
        .onHover { hovering = $0 }
        .help(url.path)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(url.lastPathComponent)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction(named: selected ? tr("Deseleccionar", "Deselect") : tr("Seleccionar", "Select")) { shelf.click(url, range: false) }
        .accessibilityAction(named: tr("Abrir", "Open")) { NSWorkspace.shared.open(url) }
        .accessibilityAction(named: tr("Quitar del estante", "Remove from Shelf")) { shelf.remove(url) }
        .accessibilityActions {
            ForEach(conversions.indices, id: \.self) { i in
                Button(tr("Convertir a \(conversions[i].0)", "Convert to \(conversions[i].0)"), action: conversions[i].1)
            }
        }
    }

    private var actions: [(String, () -> Void)] {
        [(tr("Abrir", "Open"), { NSWorkspace.shared.open(url) }),
         (tr("Mostrar en Finder", "Show in Finder"), { NSWorkspace.shared.activateFileViewerSelecting([url]) }),
         (tr("Enviar por AirDrop", "Send with AirDrop"), { shelf.airDrop([url]) })]
    }

    private var conversions: [(String, () -> Void)] {
        FileConversion.targets(for: url.pathExtension).map { ext in (ext.uppercased(), { shelf.convert(url, to: ext) }) }
    }

    private var removal: (String, () -> Void) { (tr("Quitar del estante", "Remove from Shelf"), { shelf.remove(url) }) }
}

/// AppKit drag source for a shelved file. SwiftUI's drags can't be limited, and Finder could then *move*
/// the user's file (or the Dock's Trash delete it); this one only ever offers a copy, and says when it ends.
struct FileDragSource: NSViewRepresentable {
    let url: URL
    /// What a drag takes: this file, or the whole selection when it's part of it.
    let files: [URL]
    let image: NSImage
    let actions: [(String, () -> Void)]
    let conversions: [(String, () -> Void)]
    let remove: (String, () -> Void)
    /// A click without a drag: whether ⇧ was down, and the click count.
    let onClick: (Bool, Int) -> Void
    /// Pressed down, then released (or turned into a drag).
    let onPress: (Bool) -> Void
    let onStart: () -> Void
    let onEnd: () -> Void

    func makeNSView(context: Context) -> DragSourceView { DragSourceView() }

    func updateNSView(_ view: DragSourceView, context: Context) {
        view.url = url
        view.files = files
        view.image = image
        view.actions = actions
        view.conversions = conversions
        view.remove = remove
        view.onClick = onClick
        view.onPress = onPress
        view.onStart = onStart
        view.onEnd = onEnd
    }
}

final class DragSourceView: NSView, NSDraggingSource {
    var url: URL?
    var files: [URL] = []
    var image: NSImage?
    var actions: [(String, () -> Void)] = []
    var conversions: [(String, () -> Void)] = []
    var remove: (String, () -> Void)?
    var onClick: ((Bool, Int) -> Void)?
    var onPress: ((Bool) -> Void)?
    var onStart: (() -> Void)?
    var onEnd: (() -> Void)?
    private var downAt: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { downAt = event.locationInWindow; onPress?(true) }

    override func mouseUp(with event: NSEvent) {
        onPress?(false)
        guard downAt != nil else { return } // it was a drag
        downAt = nil
        onClick?(event.modifierFlags.contains(.shift), event.clickCount)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = downAt, let url,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 3 else { return }
        downAt = nil
        onPress?(false)
        let side: CGFloat = 48
        // The selection fans out a little behind the file you grabbed.
        let items = (files.isEmpty ? [url] : [url] + files.filter { $0 != url }).enumerated().map { i, file in
            let item = NSDraggingItem(pasteboardWriter: file as NSURL)
            let offset = CGFloat(min(i, 4)) * 4
            item.setDraggingFrame(NSRect(x: bounds.midX - side / 2 + offset, y: bounds.midY - side / 2 - offset,
                                         width: side, height: side),
                                  contents: i == 0 ? image : NSWorkspace.shared.icon(forFile: file.path))
            return item
        }
        onStart?()
        beginDraggingSession(with: items, event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onEnd?()
    }

    override func menu(for event: NSEvent) -> NSMenu? { ShelfMenu.make(actions: actions, conversions: conversions, remove: remove) }
}

/// A shelved file's menu, for the right click and the ⋯ button alike. Each item keeps its own action,
/// so it still runs after the button that opened the menu is gone (the pointer left the file for the menu).
enum ShelfMenu {
    private final class Item: NSMenuItem {
        var run: () -> Void = {}
        @objc func fire(_ sender: Any?) { run() }
    }

    static func make(actions: [(String, () -> Void)], conversions: [(String, () -> Void)], remove: (String, () -> Void)?) -> NSMenu {
        func entry(_ action: (String, () -> Void)) -> NSMenuItem {
            let item = Item(title: action.0, action: #selector(Item.fire(_:)), keyEquivalent: "")
            item.target = item
            item.run = action.1
            return item
        }
        let menu = NSMenu()
        for action in actions { menu.addItem(entry(action)) }
        if !conversions.isEmpty {
            let sub = NSMenu()
            for action in conversions { sub.addItem(entry(action)) }
            let item = NSMenuItem(title: tr("Convertir a", "Convert to"), action: nil, keyEquivalent: "")
            item.submenu = sub
            menu.addItem(item)
        }
        if let remove {
            menu.addItem(.separator())
            menu.addItem(entry(remove))
        }
        return menu
    }
}

// MARK: - Calendar

extension AgendaEvent {
    var tint: Color { Color(red: color[0], green: color[1], blue: color[2]) }
}

struct CalendarWidget: View {
    let calendar: CalendarMonitor
    @State private var filtering = QA.env["ISLA_CALENDAR"] == "filter"
    @State private var composing = false
    @AppStorage("calendarView") private var savedMode = CalendarMode.list
    /// Saved on change, not bound to the setting: changed from a button inside the page, @AppStorage skips the animation.
    @State private var hidesEvents = QA.env["ISLA_CALENDAR"].map { $0.contains("only") } ?? UserDefaults.standard.bool(forKey: "calendarHidesEvents")
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Past these, a day ends in "and 3 more".
    private static let perDay = 6

    var body: some View {
        VStack(spacing: 12) {
            if filtering && hasFilter {
                HStack { Spacer(); filterButton }
                CalendarFilter(calendar: calendar)
            } else {
                if composing, calendar.access == .granted {
                    EventComposer(calendar: calendar, day: composerDay) { calendar.draft = ""; toggle { composing = false } }
                        .transition(.blurSwap(reduceMotion: reduceMotion))
                }
                // On the line of "Hoy" or the month's name, to leave the height to the events.
                Group { if mode == .list { content } else { CalendarPages(calendar: calendar, mode: mode, openMonth: { savedMode = .month }, hidesEvents: $hidesEvents) } }
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .topTrailing) { if calendar.access == .granted { controls } }
                if mode == .list { RemindersSection(calendar: calendar) }
            }
        }
        .onAppear {
            calendar.refreshAccess() // you may have just changed it in System Settings
            composing = !calendar.draft.isEmpty // half-written when the island closed
            calendar.resetMonth() // it may be another day by now
        }
        .onChange(of: hidesEvents) { if QA.env["ISLA_CALENDAR"] == nil { UserDefaults.standard.set(hidesEvents, forKey: "calendarHidesEvents") } }
        // The day you're writing for is the chosen one, so you see it and it's still that one when you come back.
        .onChange(of: [AnyHashable(composing), calendar.page, mode]) {
            if composing, let day = composerDay, day != calendar.selected { toggle { calendar.select(day) } }
        }
        .onDisappear { calendar.resetMonth() } // here too, so the month left behind doesn't flash next time
    }

    /// The chosen day, if you can see it; on another page, today or its first.
    private var composerDay: Date? {
        guard mode == .week || mode == .month else { return nil }
        let c = Calendar.current, today = c.startOfDay(for: Date())
        return [calendar.selected, today].first { c.isDate($0, equalTo: calendar.page, toGranularity: mode.unit) }
            ?? c.dateInterval(of: mode.unit, for: calendar.page)?.start
    }

    private var mode: CalendarMode {
        guard calendar.access == .granted else { return .list }
        return CalendarMode.allCases.first { QA.env["ISLA_CALENDAR"]?.contains($0.rawValue) == true } ?? savedMode
    }

    private func toggle(_ change: () -> Void) {
        withAnimation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 1), change)
    }

    private var controls: some View {
        HStack(spacing: 6) {
            if !composing {
                Button { toggle { composing = true } } label: { icon("plus") }
                    .buttonStyle(PressScale())
                    .help(tr("Nuevo evento", "New event")).accessibilityLabel(tr("Nuevo evento", "New event"))
            }
            if someHidden { filterButton } // on sight only while it hides something
            viewMenu
        }
    }

    /// The view and its calendars, in one button.
    private var viewMenu: some View {
        Menu {
            Picker(tr("Vista", "View"), selection: Binding(get: { mode }, set: { show($0) })) {
                ForEach(CalendarMode.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.inline).labelsHidden()
            if hasFilter {
                Divider()
                Button(tr("Filtrar calendarios…", "Filter Calendars…")) { toggle { filtering = true } }
            }
        } label: {
            HStack(spacing: 4) {
                Text(mode.name)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).opacity(0.6)
            }
            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            .padding(.horizontal, 10).frame(height: 24).background(.white.opacity(0.1), in: Capsule())
            .contentShape(Capsule())
        }
        .menuStyle(.button).buttonStyle(PressScale()).menuIndicator(.hidden).fixedSize()
        .help(tr("Cambiar de vista", "Change the view"))
        .accessibilityLabel(tr("Vista", "View")).accessibilityValue(mode.name)
    }

    private func show(_ item: CalendarMode) {
        guard item != mode else { return }
        toggle {
            if item == .list || mode == .list { calendar.resetMonth(keepingDraft: false) } else { calendar.keepPlace(mode.unit) }
            savedMode = item
        }
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            .frame(width: 30, height: 24).background(.white.opacity(0.1), in: Capsule())
    }

    @ViewBuilder private var content: some View {
        switch calendar.access {
        case .unknown:
            message("calendar.badge.plus", tr("Dynamic Notch necesita acceso a tus calendarios para mostrar tus eventos", "Dynamic Notch needs access to your calendars to show your events"),
                    action: (tr("Permitir acceso", "Allow Access"), { calendar.requestAccess() }))
        case .denied:
            message("calendar.badge.exclamationmark", tr("Dynamic Notch no tiene acceso a tus calendarios", "Dynamic Notch doesn’t have access to your calendars"),
                    action: (tr("Abrir Ajustes", "Open Settings"), { CalendarMonitor.openPrivacySettings("Privacy_Calendars") }))
        case .granted:
            // Re-evaluated every minute: "en 25 min" counts down, ended events drop off.
            TimelineView(.everyMinute) { context in
                let days = Agenda.byDay(calendar.events, now: context.date)
                if days.isEmpty {
                    message("calendar", !someHidden
                                ? tr("Nada más en tu calendario por hoy ni mañana", "Nothing else on your calendar today or tomorrow")
                                : tr("Nada más hoy ni mañana en los calendarios que ves", "Nothing else today or tomorrow in the calendars you see"),
                            action: addAccount)
                } else {
                    VStack(spacing: 12) {
                        ForEach(days, id: \.day) { day, events in
                            let shown = Agenda.fitting(events, limit: Self.perDay)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(day <= context.date ? tr("Hoy", "Today") : tr("Mañana", "Tomorrow"))
                                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                                    .padding(.leading, 4).accessibilityAddTraits(.isHeader)
                                    .frame(minHeight: day == days[0].day ? 24 : 0) // beside the buttons
                                ForEach(shown) { EventRow(event: $0, now: context.date) { CalendarMonitor.open($0) } }
                                if events.count > shown.count, let first = events.first {
                                    Button(tr("y \(events.count - Self.perDay) más", "and \(events.count - Self.perDay) more")) { CalendarMonitor.open(first) }
                                        .buttonStyle(PressScale())
                                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55)).padding(.leading, 4)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var someHidden: Bool { calendar.filter.contains { $0.calendars.contains { calendar.hidden.contains($0.id) } } }
    /// With a single calendar there's nothing to choose, unless it's the one turned off.
    private var hasFilter: Bool {
        calendar.access == .granted && (filtering || someHidden || calendar.filter.reduce(0) { $0 + $1.calendars.count } > 1)
    }

    private var filterButton: some View {
        let all = calendar.filter.flatMap(\.calendars), seen = all.count { !calendar.hidden.contains($0.id) }
        return Button { toggle { filtering.toggle() } } label: {
            let active = !filtering && seen < all.count // like a toggle that's on: some calendars are hidden
            Label(filtering ? tr("Listo", "Done") : tr("Filtrar", "Filter"),
                  systemImage: filtering ? "checkmark" : "line.3.horizontal.decrease")
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(active ? .black : .white.opacity(0.8))
                .padding(.horizontal, 10).frame(height: 24)
                .background(.white.opacity(active ? 0.9 : 0.1), in: Capsule())
        }
        .buttonStyle(PressScale())
        .help(tr("Elegir qué calendarios ver", "Choose which calendars to see"))
        .accessibilityLabel(filtering ? tr("Listo", "Done") : tr("Filtrar", "Filter"))
        .accessibilityValue(filtering ? "" : tr("Ves \(seen) de \(all.count) calendarios", "\(seen) of \(all.count) calendars shown"))
    }

    private var addAccount: (String, () -> Void)? {
        if calendar.hasOtherAccounts { return nil }
        return (tr("Añadir Google u Outlook…", "Add Google or Outlook…"), { CalendarMonitor.openAccounts() })
    }

    private func message(_ icon: String, _ text: String, action: (String, () -> Void)?) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 24))
            Text(text).font(.system(size: 13, weight: .medium))
            if let action {
                Button(action.0, action: action.1)
                    .buttonStyle(PressScale())
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(.white.opacity(0.16), in: Capsule())
            }
        }
        .foregroundStyle(.white.opacity(0.45))
        .padding(.top, calendar.access == .granted ? 34 : 0) // under the buttons
    }

    /// "4 min", "1 h 20 min", "ahora".
    static func until(_ date: Date, now: Date) -> String {
        let minutes = Int((date.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return tr("ahora", "now") }
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h" + (minutes % 60 == 0 ? "" : " \(minutes % 60) min")
    }
}

/// Which calendars you see, by account. The ones turned off don't announce their events either.
private struct CalendarFilter: View {
    let calendar: CalendarMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(calendar.filter) { account in
                let ids = account.calendars.map(\.id), anySeen = !calendar.hidden.isSuperset(of: ids)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(account.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if ids.count > 1 {
                            Button(anySeen ? tr("Ocultar todos", "Hide all") : tr("Ver todos", "Show all")) { calendar.show(ids, !anySeen) }
                                .buttonStyle(PressScale())
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                                .accessibilityLabel(anySeen ? tr("Ocultar todos los de \(account.name)", "Hide all from \(account.name)")
                                                            : tr("Ver todos los de \(account.name)", "Show all from \(account.name)"))
                        }
                    }
                    .padding(.horizontal, 4)
                    ForEach(account.calendars) { row($0) }
                }
            }
        }
    }

    private func row(_ item: CalendarMonitor.Item) -> some View {
        let seen = !calendar.hidden.contains(item.id)
        return Button { calendar.show([item.id], !seen) } label: {
            HStack(spacing: 10) {
                Image(systemName: seen ? "checkmark.circle.fill" : "circle").font(.system(size: 16))
                    .foregroundStyle(Color(red: item.color[0], green: item.color[1], blue: item.color[2]))
                    .contentTransition(.symbolEffect(.replace)).accessibilityHidden(true)
                Text(item.name).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(seen ? 1 : 0.5)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityValue(seen ? tr("Activado", "On") : tr("Desactivado", "Off"))
    }
}

/// Today's reminders (overdue included), checked off right here like in Reminders.
struct RemindersSection: View {
    let calendar: CalendarMonitor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        switch calendar.reminderAccess {
        case .unknown:
            Button { calendar.requestReminderAccess() } label: {
                Label(tr("Mostrar recordatorios de hoy", "Show Today’s Reminders"), systemImage: "checklist")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(PressScale())
        case .denied:
            Button(tr("Recordatorios sin acceso · Abrir Ajustes", "No access to Reminders · Open Settings")) { CalendarMonitor.openPrivacySettings("Privacy_Reminders") }
                .buttonStyle(PressScale())
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.4))
        case .granted:
            let due = Agenda.dueToday(calendar.reminders, now: Date())
            if !due.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("Recordatorios", "Reminders"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                        .padding(.leading, 4)
                    ForEach(due.prefix(5)) { ReminderRow(reminder: $0) { calendar.complete($0) } }
                }
                .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 0.85), value: due)
            }
        }
    }
}

struct ReminderRow: View {
    let reminder: AgendaReminder
    let complete: (AgendaReminder) -> Void
    @State private var done = false

    var body: some View {
        HStack(spacing: 10) {
            Button {
                done = true
                // Like Reminders: the circle fills, then the row leaves.
                Task { try? await Task.sleep(for: .milliseconds(450)); complete(reminder) }
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17))
                    .foregroundStyle(tint)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PressScale())
            .disabled(done)
            .accessibilityLabel(tr("Marcar \(reminder.title) como hecho", "Mark \(reminder.title) as completed"))
            Text(reminder.title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(done ? 0.4 : 1))
                .strikethrough(done)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(detail)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(overdue ? .red.opacity(0.9) : .white.opacity(0.45))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .transition(.opacity.combined(with: .move(edge: .leading)))
    }

    private var tint: Color { Color(red: reminder.color[0], green: reminder.color[1], blue: reminder.color[2]) }
    private var overdue: Bool { (reminder.due ?? .distantFuture) < Calendar.current.startOfDay(for: Date()) }

    private var detail: String {
        guard let due = reminder.due else { return "" }
        if overdue { return tr("Vencido", "Overdue") }
        return reminder.hasTime ? due.formatted(date: .omitted, time: .shortened) : tr("Hoy", "Today")
    }
}

struct EventRow: View {
    let event: AgendaEvent
    let now: Date
    let open: (AgendaEvent) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Capsule().fill(event.tint).frame(width: 4, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                Text(detail).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }
            Spacer(minLength: 8)
            if let url = event.meetingURL, !event.isAllDay, event.start.timeIntervalSince(now) < 15 * 60 {
                Button(tr("Unirse", "Join")) { NSWorkspace.shared.open(url) }
                    .buttonStyle(PressScale())
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Color.green.opacity(0.8), in: Capsule())
            } else if !event.isAllDay {
                Text(event.start > now ? tr("en ", "in ") + CalendarWidget.until(event.start, now: now) : tr("ahora", "now"))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(event.start > now ? .white.opacity(0.55) : event.tint)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { open(event) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var detail: String {
        let time: String
        if event.isAllDay {
            time = tr("Todo el día", "All day")
        } else {
            time = event.start.formatted(date: .omitted, time: .shortened) + " – "
                + event.end.formatted(date: .omitted, time: .shortened)
        }
        return [time, event.calendarName, event.location].compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - Timer

struct TimerWidget: View {
    let model: IslandModel
    private let presets = [1, 5, 10, 15, 25]

    var body: some View {
        if let focus = model.focus {
            running(color: focus.phase.color, title: title(focus),
                    // Paused or waiting, the clock stands still.
                    countdown: model.countdown ?? focus.countdown(at: .now), ticking: model.countdown != nil) {
                if model.countdown == nil {
                    RoundButton(title: focus.paused == nil ? tr("Empezar", "Start") : tr("Reanudar", "Resume"), tint: .green) { model.resumeFocus() }
                } else if focus.phase == .work {
                    RoundButton(title: tr("Pausar", "Pause"), tint: .orange) { model.pauseFocus() }
                } else {
                    RoundButton(title: tr("Saltar", "Skip"), tint: .green) { model.skipRest() }
                }
                RoundButton(title: tr("Terminar", "End"), tint: .gray) { model.cancelTimer() }
            }
        } else if let countdown = model.countdown {
            running(color: .orange, title: nil, countdown: countdown, ticking: true) {
                RoundButton(title: tr("Cancelar", "Cancel"), tint: .gray) { model.cancelTimer() }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(presets, id: \.self) { minutes in
                        Button { model.startTimer(minutes: minutes) } label: {
                            VStack(spacing: 0) {
                                Text("\(minutes)").font(.system(size: 22, weight: .semibold, design: .rounded))
                                Text("min").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.55))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(PressScale())
                        .accessibilityLabel(tr("\(minutes) minutos", "\(minutes) minutes"))
                    }
                }
                HStack {
                    SectionTitle(tr("Enfoque", "Focus"))
                    Spacer()
                    if model.focusesToday > 0 {
                        Text(tr("\(model.focusesToday) hoy", "\(model.focusesToday) today"))
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                            .accessibilityLabel(tr("Enfoques completados hoy: \(model.focusesToday)", "Focus rounds completed today: \(model.focusesToday)"))
                    }
                }
                .padding(.top, 4)
                HStack(spacing: 8) { ForEach(Focus.Plan.allCases, id: \.self) { planButton($0) } }
            }
            .onAppear { model.refreshFocuses() }
        }
    }

    private func title(_ focus: Focus) -> String {
        let name = switch focus.phase {
        case .work: tr("Enfoque \(focus.round) de \(Focus.rounds)", "Focus \(focus.round) of \(Focus.rounds)")
        case .rest: tr("Descanso", "Break")
        case .longRest: tr("Descanso largo", "Long break")
        }
        return focus.paused != nil && model.countdown == nil ? tr("\(name) · en pausa", "\(name) · paused") : name
    }

    private func planButton(_ plan: Focus.Plan) -> some View {
        let work = plan.minutes(.work), rest = plan.minutes(.rest)
        return Button { model.startFocus(plan) } label: {
            HStack(spacing: 8) {
                Image(systemName: Focus.Phase.work.icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                Text("\(work) min").font(.system(size: 14, weight: .semibold, design: .rounded))
                Text(tr("+ \(rest) de descanso", "+ \(rest) break")).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.55))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressScale())
        .help(tr("4 rondas, con un descanso de \(plan.minutes(.longRest)) min al final", "4 rounds, with a \(plan.minutes(.longRest))-minute break at the end"))
        .accessibilityLabel(tr("Enfoque de \(work) minutos con \(rest) de descanso", "\(work)-minute focus with a \(rest)-minute break"))
    }

    private func running(color: Color, title: String?, countdown: Countdown, ticking: Bool,
                         @ViewBuilder buttons: () -> some View) -> some View {
        let still = Date.now // `countdown` was worked out just now; a later redraw must not subtract the wait
        return HStack(spacing: 18) {
            // Still, it only redraws once an hour.
            TimelineView(.periodic(from: .secondBoundary, by: ticking ? 1 : 3600)) { context in
                let now = ticking ? context.date : still
                HStack(spacing: 18) {
                    ProgressRing(value: 1 - countdown.progress(at: now), color: color, lineWidth: 5)
                        .frame(width: 52, height: 52)
                        .animation(.linear(duration: 1), value: now)
                    VStack(alignment: .leading, spacing: 0) {
                        if let title { Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(color) }
                        Text(TimeFormat.duration(countdown.remaining(at: now).rounded(.up)))
                            .font(.system(size: 40, weight: .light, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .contentTransition(.numericText(countsDown: true))
                            .animation(.default, value: now)
                    }
                }
            }
            Spacer()
            buttons()
        }
    }
}

// MARK: - Clipboard

private let clipboardLayoutKey = "clipboardGrid"

struct ClipboardTools: View {
    let model: IslandModel
    @AppStorage(clipboardLayoutKey) private var grid = true

    var body: some View {
        HStack(spacing: 6) {
            toolButton(grid ? "list.bullet" : "square.grid.2x2.fill", label: grid ? tr("Ver en lista", "View as List") : tr("Ver en cuadrícula", "View as Grid")) {
                grid.toggle()
            }
            toolButton("trash.fill", label: tr("Borrar historial (lo fijado se queda)", "Clear History (pinned items stay)")) { model.clearClipboard() }
                .disabled(model.clipboard.items.allSatisfy(\.pinned))
        }
    }

    private func toolButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        ToolButton(icon: icon, label: label, action: action)
    }
}

struct ClipboardWidget: View {
    let model: IslandModel
    /// The island's tallest content: searching, the results scroll under the field.
    let room: CGFloat
    @AppStorage(clipboardLayoutKey) private var grid = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if model.picking {
            ClipPicker(model: model, room: room)
        } else if model.clipboard.items.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "doc.on.clipboard").font(.system(size: 24))
                Text(tr("Copia un texto o una imagen y aparecerá aquí", "Copy some text or an image and it will appear here")).font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(.white.opacity(0.45))
        } else {
            // The newest copy large, with what it is; what you pinned and the rest below, as a grid or a list.
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionTitle(tr("Último copiado", "Last copied"))
                    Spacer()
                    Button { model.pickClipboard() } label: {
                        Label(tr("Buscar", "Search"), systemImage: "magnifyingglass")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(PressScale())
                    .help(model.globalShortcuts ? tr("Buscar en el portapapeles (⌃⌥V)", "Search the clipboard (⌃⌥V)")
                                                : tr("Buscar en el portapapeles", "Search the clipboard"))
                }
                if let latest = model.clipboard.items.first {
                    ClipCell(item: latest, style: .latest, model: model).id(latest.id)
                        .transition(.blurSwap(reduceMotion: reduceMotion))
                }
                let older = model.clipboard.items.dropFirst()
                section(tr("Fijados", "Pinned"), older.filter(\.pinned))
                section(tr("Anteriores", "Earlier"), older.filter { !$0.pinned })
            }
            .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.32, dampingFraction: 0.84), value: grid)
            .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 0.8), value: model.justCopied)
            .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 0.85),
                       value: model.clipboard.items)
        }
    }

    @ViewBuilder private func section(_ title: String, _ items: [ClipItem]) -> some View {
        if !items.isEmpty {
            SectionTitle(title).padding(.top, 4)
            Group {
                if grid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                        ForEach(items) { ClipCell(item: $0, style: .card, model: model) }
                    }
                } else {
                    LazyVStack(spacing: 5) {
                        ForEach(items) { ClipCell(item: $0, style: .row, model: model) }
                    }
                }
            }
            .transition(.blurSwap(reduceMotion: reduceMotion))
        }
    }
}

/// A copy: a click copies it again; the pin (on hover) keeps it, right-click for the rest.
private struct ClipCell: View {
    enum Style { case latest, card, row }
    let item: ClipItem
    let style: Style
    let model: IslandModel
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pinLabel: String { item.pinned ? tr("Dejar de fijar", "Unpin") : tr("Fijar", "Pin") }

    var body: some View {
        Button { model.copy(item) } label: {
            Group {
                switch style {
                case .latest: ClipLatest(item: item, thumbnail: model.thumbnails[item.id])
                case .card: ClipCard(item: item, thumbnail: model.thumbnails[item.id])
                case .row: ClipRow(item: item, thumbnail: model.thumbnails[item.id])
                }
            }
            .overlay {
                if model.justCopied == item.id {
                    Label(tr("Copiado", "Copied"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.green.opacity(0.88), in: RoundedRectangle(cornerRadius: style == .row ? 9 : 12, style: .continuous))
                        .transition(.blurSwap(reduceMotion: reduceMotion))
                }
            }
        }
        .buttonStyle(PressScale())
        .help(tr("Copiar de nuevo", "Copy Again"))
        .accessibilityLabel(item.accessibilityText)
        .accessibilityValue(item.pinned ? tr("Fijado", "Pinned") : "")
        .accessibilityAction(named: pinLabel) { model.togglePin(item) }
        .accessibilityAction(named: tr("Quitar del historial", "Remove from History")) { model.remove(item) }
        .overlay(alignment: style == .row ? .trailing : .topTrailing) {
            if (hovering || item.pinned), model.justCopied != item.id {
                Button { model.togglePin(item) } label: {
                    Image(systemName: item.pinned ? "pin.fill" : "pin")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(item.pinned ? 0.9 : 0.6))
                        .frame(width: 22, height: 22)
                        .background(Color(white: 0.2), in: Circle()) // over text or a picture, it still reads
                }
                .buttonStyle(PressScale())
                .padding(4)
                .help(pinLabel)
                .accessibilityHidden(true) // an action of the copy itself
            }
        }
        .onHover { hovering = $0 }
        .contextMenu {
            Button(tr("Copiar", "Copy")) { model.copy(item) }
            Button(pinLabel) { model.togglePin(item) }
            Divider()
            Button(tr("Quitar del historial", "Remove from History")) { model.remove(item) }
        }
    }
}

/// ⌃⌥V: type to filter, ↑ ↓ to move, ↩ to choose. The keys are handled by the panel (see `onPickKey`).
private struct ClipPicker: View {
    let model: IslandModel
    let room: CGFloat
    @FocusState private var focused: Bool

    private static let row: CGFloat = 34, gap: CGFloat = 5

    private var pastes: Bool { model.pasteDirectly && PasteKey.allowed }

    var body: some View {
        @Bindable var model = model
        let results = model.pickResults
        let selected = results.indices.contains(model.pickIndex) ? results[model.pickIndex].id : nil
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                TextField("", text: $model.pickQuery, prompt: Text(tr("Buscar en el portapapeles", "Search the clipboard")).foregroundStyle(.white.opacity(0.45)))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .focused($focused)
                    .onAppear { focused = true }
                    .accessibilityLabel(tr("Buscar en el portapapeles", "Search the clipboard"))
            }
            .padding(.horizontal, 10).frame(height: 30)
            .background(.white.opacity(0.1), in: Capsule())
            if results.isEmpty {
                Text(model.clipboard.items.isEmpty ? tr("Aún no has copiado nada", "Nothing copied yet") : tr("Sin resultados", "No results"))
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.45))
                    .frame(maxWidth: .infinity, minHeight: Self.row)
            } else {
                ScrollViewReader { scroll in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: Self.gap) {
                            ForEach(results) { item in
                                Button { model.choose(item) } label: {
                                    ClipRow(item: item, thumbnail: model.thumbnails[item.id], selected: item.id == selected, pinMark: true)
                                }
                                .buttonStyle(PressScale())
                                .accessibilityLabel(item.accessibilityText)
                                .accessibilityValue(item.pinned ? tr("Fijado", "Pinned") : "")
                                .accessibilityAddTraits(item.id == selected ? .isSelected : [])
                                .id(item.id)
                            }
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: min(CGFloat(results.count) * (Self.row + Self.gap) - Self.gap, max(73, room - 60)))
                    .onChange(of: selected) { _, id in if let id { scroll.scrollTo(id) } }
                }
            }
            HStack {
                Text(pastes ? tr("↑↓ elegir · ↩ pegar · esc cerrar", "↑↓ choose · ↩ paste · esc close")
                            : tr("↑↓ elegir · ↩ copiar · esc cerrar", "↑↓ choose · ↩ copy · esc close"))
                    .foregroundStyle(.white.opacity(0.4))
                Spacer()
                if !model.pasteDirectly {
                    Button(tr("Pegar directamente…", "Paste directly…")) { model.pasteDirectly = true }
                        .buttonStyle(PressScale())
                        .foregroundStyle(.white.opacity(0.6))
                        .help(tr("Al elegir, se pega donde estabas escribiendo. macOS te pedirá permiso de Accesibilidad.",
                                 "Choosing one pastes it where you were typing. macOS will ask for Accessibility permission."))
                }
            }
            .font(.system(size: 11, weight: .medium))
            .frame(height: 14)
        }
    }
}

private struct ClipCard: View {
    let item: ClipItem
    let thumbnail: NSImage?

    var body: some View {
        Group {
            switch item.content {
            case .text(let text):
                Text(text.prefix(300))
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(8)
            case .image:
                ImageThumb(image: thumbnail)
            }
        }
        .frame(height: 64)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// The newest copy: a few lines of the text (or a bigger picture) and what kind of thing it is.
private struct ClipLatest: View {
    let item: ClipItem
    let thumbnail: NSImage?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            switch item.content {
            case .text(let text):
                VStack(alignment: .leading, spacing: 4) {
                    Text(text.prefix(400).trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    Text(Self.describe(text))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                }
            case .image:
                ImageThumb(image: thumbnail)
                    .frame(width: 96, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(tr("Imagen", "Image"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// "Enlace", or "Texto · 3 líneas · 120 caracteres".
    static func describe(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), url.scheme?.hasPrefix("http") == true, !trimmed.contains(" ") {
            return tr("Enlace · \(url.host ?? trimmed)", "Link · \(url.host ?? trimmed)")
        }
        let lines = trimmed.split(whereSeparator: \.isNewline).count
        let count = trimmed.count
        return tr("Texto", "Text") + (lines > 1 ? tr(" · \(lines) líneas", " · \(lines) lines") : "") + " · \(count) "
            + (count == 1 ? tr("carácter", "character") : tr("caracteres", "characters"))
    }
}

private struct ClipRow: View {
    let item: ClipItem
    let thumbnail: NSImage?
    /// In the search: the one ↩ takes, and a mark on pinned ones (the tab's own rows have a pin button there).
    var selected = false
    var pinMark = false

    var body: some View {
        HStack(spacing: 10) {
            switch item.content {
            case .text(let text):
                Image(systemName: "text.alignleft")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(width: 26, height: 26)
                Text(text.prefix(200).replacingOccurrences(of: "\n", with: " "))
                    .lineLimit(1)
            case .image:
                ImageThumb(image: thumbnail)
                    .frame(width: 26, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                Text(tr("Imagen", "Image"))
            }
            Spacer(minLength: 0)
            if pinMark, item.pinned {
                Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)).padding(.trailing, 4)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(.white.opacity(0.85))
        .padding(.horizontal, 6)
        .frame(height: 34)
        .background(.white.opacity(selected ? 0.22 : 0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

private struct ImageThumb: View {
    let image: NSImage?

    var body: some View {
        if let image {
            // Overlay on a flexible base so the image fills the cell without its own size widening the layout.
            Color.clear
                .overlay { Image(nsImage: image).resizable().scaledToFill() }
                .clipped()
        } else {
            Image(systemName: "photo").foregroundStyle(.white.opacity(0.5))
        }
    }
}

extension ClipItem {
    var accessibilityText: String {
        switch content {
        case .text(let text): tr("Copiar: \(text.prefix(80))", "Copy: \(text.prefix(80))")
        case .image: tr("Copiar imagen", "Copy image")
        }
    }
}

// MARK: - Battery

/// A thin line between groups of the same tab (Mac · accessories · storage in Sistema).
struct SectionDivider: View {
    var body: some View {
        Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
            .padding(.horizontal, 6).padding(.vertical, 6)
            .accessibilityHidden(true)
    }
}

/// Small grey heading over a group of rows ("Baterías", "Almacenamiento").
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.45))
            .padding(.leading, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Smaller label for a group inside a section ("Conectados a este Mac", "Sin conectar").
private struct GroupCaption: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.white.opacity(0.35))
            .padding(.leading, 6).padding(.top, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

struct BatteryWidget: View {
    let power: PowerMonitor

    var body: some View {
        VStack(spacing: 6) {
                SectionTitle(tr("Baterías", "Batteries")).padding(.bottom, 2)
                if let mac = power.power {
                    // Ticks once a second only while there is an estimate to count down (and only while shown).
                    TimelineView(.periodic(from: .secondBoundary, by: power.estimateEnd == nil ? 3600 : 1)) { context in
                        BatteryRow(symbol: "laptopcomputer", name: "MacBook",
                                   detail: Self.detail(mac, end: power.estimateEnd, now: context.date),
                                   levels: [Level(label: nil, value: mac.percent, charging: mac.isCharging && mac.percent < 100,
                                                  full: mac.onAC && mac.percent >= 100, lowPower: mac.lowPower)])
                    }
                    SectionDivider()
                }
                // Two groups, so the AirPods in your ears never read as the ones left in a drawer.
                if !power.devices.isEmpty {
                    GroupCaption(tr("Conectados a este Mac", "Connected to this Mac"))
                    ForEach(power.devices) { device in
                        BatteryRow(symbol: device.symbol, name: device.name, detail: nil, levels: Self.levels(device))
                    }
                }
                if !power.recentDevices.isEmpty {
                    GroupCaption(tr("Sin conectar", "Not connected"))
                    ForEach(power.recentDevices) { device in
                        BatteryRow(symbol: device.symbol, name: device.name,
                                   detail: tr("Último nivel conocido", "Last known level"), levels: Self.levels(device))
                            .opacity(0.5)
                    }
                }
                if power.devices.isEmpty && power.recentDevices.isEmpty {
                    Text(tr("Sin dispositivos Bluetooth", "No Bluetooth devices"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                        .padding(.vertical, 4)
                }
        }
        .onAppear { power.refreshNow() }
    }

    static func detail(_ mac: PowerState, end: Date?, now: Date) -> String {
        let seconds = end.map { Int($0.timeIntervalSince(now)) }.flatMap { $0 > 0 ? $0 : nil }
        let time = seconds.map(localizedDuration)
        if mac.isCharging { return time.map { tr("Cargando · completa en \($0)", "Charging · full in \($0)") } ?? tr("Cargando", "Charging") }
        if mac.onAC {
            return mac.percent >= 100 ? tr("Cargado · conectado a la corriente", "Charged · connected to power")
                                      : tr("Conectado a la corriente", "Connected to power")
        }
        return time.map { tr("\($0) restantes", "\($0) remaining") } ?? tr("Calculando tiempo restante…", "Calculating time remaining…")
    }

    static func levels(_ device: DeviceBattery) -> [Level] {
        // pmset keeps saying "charging" for full AirPods sitting in a plugged case: full is never charging.
        func level(_ label: String?, _ value: Int?, _ charging: Bool, symbol: String? = nil) -> Level {
            Level(label: label, symbol: symbol, value: value, charging: charging && (value ?? 100) < 100,
                  full: charging && value == 100)
        }
        if let main = device.main { return [level(nil, main, device.charging)] }
        let buds = device.budsMatch ? [level(nil, device.left, device.charging)]
            : [level(tr("I", "L"), device.left, device.charging), level(tr("D", "R"), device.right, device.charging)]
        return (buds + [level(nil, device.caseLevel, device.caseCharging, symbol: device.caseSymbol)])
            .filter { $0.value != nil }
    }
}

struct Level: Hashable {
    var label: String?
    var symbol: String?
    var value: Int?
    var charging = false
    /// Full and still on the charger.
    var full = false
    /// Low Power Mode: shown yellow, whatever else is going on (as on iPhone).
    var lowPower = false
}

private struct BatteryRow: View {
    let symbol: String
    let name: String
    let detail: String?
    let levels: [Level]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The device itself (not just its case) is charging: its icon breathes until it's full.
    private var pulsing: Bool { (levels.first { $0.symbol == nil }?.charging ?? false) && !reduceMotion }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .symbolEffect(.pulse, options: .repeating, isActive: pulsing)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if let detail {
                    Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            ForEach(levels, id: \.self) { level in
                HStack(spacing: 3) {
                    if let label = level.label {
                        Text(label).font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                            .accessibilityLabel(label == tr("I", "L") ? tr("izquierdo", "left") : tr("derecho", "right"))
                    }
                    if let symbol = level.symbol {
                        Image(systemName: symbol).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                    }
                    if level.charging {
                        Image(systemName: "bolt.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(.green)
                            .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                            .accessibilityLabel(tr("cargando", "charging"))
                    }
                    LevelBadge(level: level.value ?? 0, charging: level.charging, lowPower: level.lowPower)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .frame(height: 40)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .background { ChargeGlow(charging: levels.contains(where: \.charging), full: levels.contains(where: \.full),
                                 tint: levels.contains(where: \.lowPower) ? .yellow : .green) }
        .accessibilityElement(children: .combine)
        .accessibilityValue([levels.contains(where: \.full) ? tr("Cargado y conectado", "Charged and connected") : nil,
                            levels.contains(where: \.lowPower) ? tr("Modo de bajo consumo", "Low Power Mode") : nil]
            .compactMap { $0 }.joined(separator: ", "))
    }
}

/// Green behind a battery row: breathing while it charges, steady once it's full on the charger.
private struct ChargeGlow: View {
    let charging: Bool
    let full: Bool
    var tint = Color.green
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        if charging && !reduceMotion {
            shape.fill(tint).phaseAnimator([0.08, 0.24]) { glow, opacity in glow.opacity(opacity) }
                animation: { _ in .easeInOut(duration: 1.3) }
        } else if charging || full {
            shape.fill(tint.opacity(charging ? 0.16 : 0.24))
        }
    }
}

/// The island opening 5 minutes before a Calendar event: what, when (counting down), and a way in.
private struct MeetingAlert: View {
    let event: AgendaEvent

    var body: some View {
        HStack(spacing: 14) {
            Capsule().fill(event.tint).frame(width: 5, height: 44).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.system(size: 18, weight: .semibold, design: .rounded)).lineLimit(1)
                TimelineView(.periodic(from: .secondBoundary, by: 1)) { context in
                    let seconds = Int(event.start.timeIntervalSince(context.date))
                    Text(seconds > 0 ? tr("Empieza en ", "Starts in ") + localizedDuration(seconds: seconds) : tr("Empieza ahora", "Starting now"))
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.6))
                        // VoiceOver reads a steady start time, not a label that changes every second.
                        .accessibilityLabel(tr("Empieza a las ", "Starts at ") + event.start.formatted(date: .omitted, time: .shortened))
                }
            }
            .foregroundStyle(.white)
            Spacer(minLength: 8)
            if let url = event.meetingURL {
                Button(tr("Unirse", "Join")) { NSWorkspace.shared.open(url) }
                    .buttonStyle(PressScale())
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 7)
                    .background(Color.green.opacity(0.85), in: Capsule())
            } else {
                Button(tr("Ver", "View")) { CalendarMonitor.open(event) }
                    .buttonStyle(PressScale())
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 7)
                    .background(.white.opacity(0.18), in: Capsule())
            }
        }
        .accessibilityElement(children: .contain)
        .onAppear {
            AccessibilityNotification.Announcement(tr("Reunión en 5 minutos: \(event.title)", "Meeting in 5 minutes: \(event.title)")).post()
        }
    }
}

// MARK: - Shared

extension MediaPlayer {
    /// The player's name in Isla's language (IslaCore's `name` is Spanish only).
    var displayName: String { self == .music ? tr("Música", "Music") : "Spotify" }
}

/// `spokenDuration` in Isla's language: "3 hours, 22 minutes, 12 seconds" in English.
func localizedDuration(seconds: Int) -> String {
    if appLanguage == .spanish { return spokenDuration(seconds: seconds) }
    let formatter = DateComponentsFormatter()
    formatter.unitsStyle = .full
    formatter.allowedUnits = [.hour, .minute, .second]
    formatter.zeroFormattingBehavior = .dropAll
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "en_US")
    formatter.calendar = calendar
    return formatter.string(from: TimeInterval(seconds)) ?? "\(seconds) seconds"
}

/// The round, tinted buttons of the iOS Clock app.
struct RoundButton: View {
    let title: String
    let tint: Color
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint == .gray ? .white : tint)
                .frame(width: 70, height: 70)
                .background(tint.opacity(tint == .gray ? 0.28 : 0.22), in: Circle())
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(PressScale())
    }
}

extension Date {
    /// Fixed anchor for once-a-second timelines, so ticks land on whole seconds.
    static let secondBoundary = Date(timeIntervalSinceReferenceDate: 0)
}

// MARK: - Song change

/// Slides sideways and blurs: the old title leaves to the left, the next comes in from the right.
private struct SlideBlur: ViewModifier {
    let x: CGFloat

    func body(content: Content) -> some View {
        content.offset(x: x).blur(radius: x == 0 ? 0 : 6).opacity(x == 0 ? 1 : 0)
    }
}

/// Half a turn around the vertical axis: the old cover turns away, then the new one turns in (180° in all).
private struct Flip: ViewModifier {
    let angle: Double

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .opacity(abs(angle) < 90 ? 1 : 0)
    }
}

extension AnyTransition {
    @MainActor static func trackSlide(reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .modifier(active: SlideBlur(x: 28), identity: SlideBlur(x: 0))
                .animation(.spring(response: 0.4, dampingFraction: 0.86).delay(0.08)),
            removal: .modifier(active: SlideBlur(x: -28), identity: SlideBlur(x: 0))
                .animation(.easeIn(duration: 0.2)))
    }

    @MainActor static func coverFlip(reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .modifier(active: Flip(angle: -90), identity: Flip(angle: 0))
                .animation(.easeOut(duration: 0.24).delay(0.2)),
            removal: .modifier(active: Flip(angle: 90), identity: Flip(angle: 0))
                .animation(.easeIn(duration: 0.2)))
    }
}
