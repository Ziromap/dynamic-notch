import IslaCore
import SwiftUI

/// Synced lyrics from LRCLIB (lrclib.net: free, no key, no account). Asked only while the Música tab shows
/// with lyrics turned on; sends the title and artist of the song, nothing else. Kept in memory only.
@MainActor @Observable
final class LyricsStore {
    enum State: Equatable { case loading, missing, found(Lyrics) }
    private(set) var state: [String: State] = [:]

    /// Runs while the lyrics show: not found or offline, it tries again every 2 minutes.
    func load(_ now: NowPlaying) async {
        let key = now.trackKey
        while !Task.isCancelled, state[key] == nil || state[key] == .missing {
            if state.count > 30 { state = state.filter { $0.value == .loading } } // a long session's songs don't pile up
            state[key] = .loading
            let lyrics = await Self.fetch(title: now.title, artist: now.artist, duration: now.duration)
            // Gone before the answer (the island closed, the song changed): not "no lyrics", just not asked yet.
            guard !Task.isCancelled else { if state[key] == .loading { state[key] = nil }; return }
            state[key] = lyrics.map(State.found) ?? .missing
            if lyrics == nil { try? await Task.sleep(for: .seconds(120)) }
        }
    }

    /// QA hook: made-up lines for the demo track, so captures never show (or fetch) a real song's lyrics.
    func demo(for now: NowPlaying, from start: Int = 56) {
        let lines = ["City lights are humming low", "Every window keeps a glow", "We were racing with the night",
                     "Chasing echoes out of sight", "Hold the moment, hold it still", "Like a song that never will",
                     "Fade away beneath the sky", "Midnight drives and you and I"]
        let lrc = lines.enumerated().map { i, line in
            let t = start + i * 5 // the demo starts at 1:01, mid-song
            return String(format: "[%02d:%02d.00]%@", t / 60, t % 60, line)
        }.joined(separator: "\n")
        state[now.trackKey] = Lyrics(lrc: lrc).map(State.found)
    }

    private nonisolated static let session = URLSession(configuration: .ephemeral)

    private nonisolated static func fetch(title: String, artist: String, duration: TimeInterval?) async -> Lyrics? {
        var url = URLComponents(string: "https://lrclib.net/api/search")!
        url.queryItems = [URLQueryItem(name: "track_name", value: title)]
            + (artist.isEmpty ? [] : [URLQueryItem(name: "artist_name", value: artist)])
        // "+" would read as a space on the server ("C+C Music Factory").
        url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let address = url.url else { return nil }
        var request = URLRequest(url: address, timeoutInterval: 10)
        // LRCLIB asks apps to say who they are; the app's name and site, nothing about you.
        request.setValue("DynamicNotch (https://github.com/Ziromap/dynamic-notch)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let results = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        // The synced version whose length matches the song playing (another edit's timing would drift).
        let candidates = results.compactMap { item -> (Double, Lyrics)? in
            guard let lrc = item["syncedLyrics"] as? String, let lyrics = Lyrics(lrc: lrc) else { return nil }
            let gap = duration.flatMap { length in (item["duration"] as? Double).map { abs($0 - length) } } ?? 0
            return gap <= 3 ? (gap, lyrics) : nil
        }
        return candidates.min { $0.0 < $1.0 }?.1
    }
}

/// The whole song, like Música's lyrics on iPhone: the line being sung bright at the top, the rest dimmed and
/// softly blurred below, each line easing up in a short cascade when the next one starts. A line seeks there.
struct LyricsLines: View {
    let store: LyricsStore
    let now: NowPlaying
    /// Height the lyrics get: the island grows to it, up to the maximum set in Ajustes.
    let height: CGFloat
    let seek: (TimeInterval) -> Void

    var body: some View {
        Group {
            switch store.state[now.trackKey] {
            case .found(let lyrics):
                // A tick every 0.15 s while it plays (only while you look), so the light keeps pace; still while paused.
                TimelineView(.periodic(from: .now, by: now.isPlaying ? LyricsScroll.tick : 3600)) { context in
                    // A hair early, as the singer breathes in: the line is up as it starts.
                    LyricsScroll(lyrics: lyrics, position: now.position(at: context.date).map { $0 + LyricsScroll.lead },
                                 height: height, seek: seek)
                }
                .id(now.trackKey) // a new song starts at its top
            case .missing:
                note(tr("No hay letra sincronizada para esta canción", "No synced lyrics for this song"))
            default:
                note(tr("Buscando la letra…", "Looking for lyrics…"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: now.trackKey) { await store.load(now) }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.4))
            .frame(height: 37, alignment: .leading)
    }
}

struct LyricsScroll: View {
    let lyrics: Lyrics
    let position: TimeInterval?
    let height: CGFloat
    let seek: (TimeInterval) -> Void
    @State private var heights: [Int: CGFloat] = [:]
    /// Going back (a seek): the cascade runs the other way, lines above moving first.
    @State private var forward = true
    /// How far you scrolled away from the line being sung (points; positive = further down the song).
    @State private var scrolled: CGFloat = 0
    @State private var scrolling = false
    @State private var refocus: Task<Void, Never>?
    @State private var frame: CGRect = .zero
    @State private var monitor: Any?
    /// A scroll that began over the lyrics: it stays theirs to the end, even if the pointer drifts out.
    @State private var tracking = false
    /// How far `scrolled` can go: from the song's first line to its last.
    @State private var limits: ClosedRange<CGFloat> = 0...0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let spacing: CGFloat = 10
    static let lead: TimeInterval = 0.25
    static let tick: TimeInterval = 0.15

    var body: some View {
        let current = position.flatMap(lyrics.index(at:)) ?? -1
        let tops = lyrics.lines.indices.reduce(into: [CGFloat]()) { tops, i in
            tops.append(i == 0 ? 0 : tops[i - 1] + (heights[i - 1] ?? 24) + Self.spacing)
        }
        // Every line moves up by the lines already sung, so the current one sits at the top; plus your scroll,
        // kept between the song's first and last line.
        let follow = current > 0 ? tops[current] : 0
        let shift = min(max(0, follow + scrolled), tops.last ?? 0)
        VStack(alignment: .leading, spacing: Self.spacing) {
            ForEach(lyrics.lines.indices, id: \.self) { i in
                line(i, current: current)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[i] = $0 }
                    .contentShape(Rectangle())
                    .onTapGesture { refocus?.cancel(); scrolling = false; scrolled = 0; seek(lyrics.lines[i].time) }
                    .offset(y: -shift)
                    // Only lines inside the frame take clicks: the ones moved out of sight would sit over the
                    // player's buttons, and a click on pause would seek instead.
                    .allowsHitTesting(tops[i] - shift >= -1 && tops[i] - shift + (heights[i] ?? 24) <= height + 1)
                    // The cascade: lines further along start a little later, like a sheet of paper settling.
                    // Under your fingers the lines follow them directly, with no spring.
                    .animation(scrolling ? nil : reduceMotion ? IslandMotion.reduced
                               : .spring(response: 0.55, dampingFraction: 0.86).delay(cascade(i, current)),
                               value: shift)
                    .accessibilityHidden(i != current)
                    .accessibilityAction(named: tr("Ir a esta línea", "Go to this line")) { seek(lyrics.lines[i].time) }
            }
        }
        .onChange(of: current) { old, new in forward = new >= old }
        .onChange(of: [follow, tops.last ?? 0], initial: true) { _, v in limits = -v[0]...max(-v[0], v[1] - v[0]) }
        .frame(height: height, alignment: .top)
        .clipped()
        // Lines fade out at the bottom edge instead of being cut.
        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.78),
                                     .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        .onAppear { watchScroll() }
        .onDisappear { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil; refocus?.cancel() }
        .accessibilityElement(children: .combine)
    }

    /// The line being sung fills with light from left to right, a soft edge sweeping along it as it's sung
    /// (like Música); sung lines stay lit a little, the ones to come wait dimmed. One view for every state,
    /// so a line turning current changes in place instead of cross-fading two copies of itself.
    private func line(_ i: Int, current: Int) -> some View {
        let isCurrent = i == current
        let empty = lyrics.lines[i].text.isEmpty
        let text = Text(empty ? "♪" : lyrics.lines[i].text).font(.system(size: 19, weight: .bold))
        // The line is up a hair early (the lead); the light follows the real time, aimed one tick ahead because
        // the linear animation below takes a tick to get there. Sung lines stay full, so the light never runs back.
        // shortcut: a line wrapped on two rows lights both at once; sweep per row if long lines are common.
        let lit = i < current || empty ? 1 : !isCurrent ? 0
            : position.map { lyrics.progress(of: i, at: $0 - Self.lead + Self.tick) } ?? 0
        let distance = abs(i - current)
        return text
            .foregroundStyle(.white.opacity(isCurrent ? 0.36 : i < current ? 0.22 : 0.36))
            .overlay {
                text.foregroundStyle(.white)
                    .shadow(color: .white.opacity(0.35), radius: 5) // the edge glows a little as it moves
                    .mask(Sweep(progress: lit))
                    .opacity(isCurrent ? 1 : 0)
            }
            // Between ticks the light keeps moving at the singer's pace instead of jumping.
            .animation(reduceMotion || !isCurrent ? nil : .linear(duration: Self.tick), value: lit)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: isCurrent)
            .blur(radius: reduceMotion || scrolling || isCurrent ? 0 : min(2, 0.2 + Double(distance) * 0.35))
            .scaleEffect(reduceMotion || isCurrent ? 1 : 0.96, anchor: .leading)
    }

    private func cascade(_ i: Int, _ current: Int) -> Double {
        let behind = forward ? i - current : current - i
        return behind > 0 ? Double(min(behind, 6)) * 0.04 : 0
    }

    /// Two fingers on the lyrics move through the song. Let go near the line being sung and it comes back
    /// at once; further away, after a few seconds, like Música.
    private func watchScroll() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
                // Only the island's own window: the app's other panels keep their scrolling.
                guard let window = event.window as? IslandPanel, let view = window.contentView else { return event }
                let point = CGPoint(x: event.locationInWindow.x, y: view.bounds.height - event.locationInWindow.y)
                let starts = event.phase.contains(.began) || event.phase.contains(.mayBegin)
                    || (event.phase.isEmpty && event.momentumPhase.isEmpty)
                if starts { tracking = frame.contains(point) }
                guard tracking else { return event }
                let sign: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 8 // a mouse wheel moves in clicks
                if event.scrollingDeltaY != 0 {
                    scrolled = min(max(scrolled - event.scrollingDeltaY * sign, limits.lowerBound), limits.upperBound)
                    scrolling = true
                    refocus?.cancel()
                }
                // A finger resting without moving (mayBegin, then cancelled) also ends the gesture: otherwise the
                // lyrics would stay where you left them for the rest of the song.
                let ended = event.phase.contains(.ended) || event.phase.contains(.cancelled)
                    || event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled)
                    || (event.phase.isEmpty && event.momentumPhase.isEmpty)
                if ended, scrolling {
                    if !event.momentumPhase.isEmpty || event.phase.isEmpty { tracking = false }
                    let near = abs(scrolled) < frame.height * 0.5 // the frame now, not when the view appeared
                    refocus?.cancel()
                    refocus = Task {
                        try? await Task.sleep(for: .seconds(near ? 0.4 : 3))
                        guard !Task.isCancelled else { return }
                        scrolling = false
                        scrolled = 0
                    }
                }
                return nil // the lyrics took it: the island's own scroll stays put
        }
    }
}

/// Light up to `progress` (0–1) across the line, with a soft edge; animatable, so it glides between ticks.
private struct Sweep: @MainActor Animatable, View {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let edge = 0.08
        let x = progress * (1 + 2 * edge) - edge // from fully dark at 0 to fully lit at 1
        LinearGradient(stops: [.init(color: .white, location: 0),
                               .init(color: .white, location: min(1, max(0, x - edge))),
                               .init(color: .clear, location: min(1, max(0, x + edge))),
                               .init(color: .clear, location: 1)],
                       startPoint: .leading, endPoint: .trailing)
    }
}
