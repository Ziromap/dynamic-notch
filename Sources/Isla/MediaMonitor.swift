import AppKit
import CoreServices
import ImageIO
import IslaCore
import SwiftUI

/// Follows Music and Spotify. Track changes come from the notifications they broadcast (no permission).
/// Artwork, the exact position, the state at launch and the play/skip buttons go through AppleScript,
/// which needs the Automation permission: Isla only asks when you press a button.
/// All AppleScript runs on its own queue, never on the main thread, and never launches a player.
@MainActor @Observable
final class MediaMonitor {
    private(set) var nowPlaying: NowPlaying? {
        didSet {
            if oldValue?.isPlaying != nowPlaying?.isPlaying { onPlayingChange?() }
            if oldValue?.player != nowPlaying?.player { // the other player's
                // A Music row means nothing for Spotify; a moment of silence between songs (nil) keeps it.
                if let old = oldValue?.player, let new = nowPlaying?.player, old != new { albums = []; covers = [:]; albumsSource = "" }
                repeatMode = nil
                shuffle = nil
                if nowPlaying != nil { readModes() }
            }
        }
    }
    /// What plays when it's neither Music nor Spotify.
    let other = OtherPlayer()
    @ObservationIgnored var onPlayingChange: (() -> Void)?
    private(set) var artwork: NSImage?
    /// Average artwork color, brightened, for the waveform (like iOS).
    private(set) var tint: Color = .white
    /// The cover's colours from left to right, for the visualizer's gradient (empty: use `tint`).
    private(set) var palette: [Color] = []
    /// Album view: the albums of the playlist that's playing (Music), or of what played this session (Spotify).
    private(set) var albums: [CoverFlow.Album] = []
    /// Their covers, by album key. In memory only, like the artwork: nothing is kept on disk.
    private(set) var covers: [String: NSImage] = [:]
    /// What `albums` was read for (playlist and window), so it is read again only when that changes.
    @ObservationIgnored private var albumsSource = ""
    @ObservationIgnored private var albumsTask: Task<Void, Never>?
    @ObservationIgnored private var coversTask: Task<Void, Never>?
    /// Set when the user denied Automation for the current player.
    private(set) var needsPermission = false

    /// Track whose artwork is shown, and the one being fetched (a failed fetch is retried on the next event).
    @ObservationIgnored private var artworkKey = ""
    @ObservationIgnored private var artworkLoading: String?

    var isPlaying: Bool { nowPlaying?.isPlaying == true }

    func start() {
        for player in MediaPlayer.allCases {
            DistributedNotificationCenter.default().addObserver(
                forName: .init(player.notification), object: nil, queue: .main
            ) { [weak self] note in
                nonisolated(unsafe) let info = note.userInfo ?? [:] // delivered on .main: never crosses threads
                MainActor.assumeIsolated { self?.received(info, from: player) }
            }
        }
        // A player that crashes or is force-quit never broadcasts "Stopped".
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated {
                guard let self, !self.isDemo, self.nowPlaying?.player.bundleID == id else { return }
                self.nowPlaying = nil
            }
        }
        // The broadcasts only tell us about changes: ask running players once, if allowed. One that plays wins.
        Task {
            var found: [NowPlaying] = []
            for player in MediaPlayer.allCases where await Self.permission(for: player, ask: false) == noErr {
                if let now = await Self.snapshot(player) { found.append(now) }
            }
            guard nowPlaying == nil, let now = found.first(where: \.isPlaying) ?? found.first else { return }
            nowPlaying = now
            loadArtworkIfAllowed()
        }
    }

    /// QA hook: a fake playing track, for screenshots and the CPU check.
    func demo() {
        isDemo = true
        nowPlaying = NowPlaying(player: .music, title: "Neon Tide", artist: "Aura Vale", album: "City of Glass",
                                isPlaying: true, duration: 243, elapsed: 61)
        // Album view: a believable playlist with drawn covers.
        let demoAlbums = [("Night Drive", "Lumen"), ("Coral", "Tidepool"), ("Afterglow", "Saffron"),
                          ("City of Glass", "Aura Vale"), ("Ember", "Kiln"), ("Static Bloom", "Neon Parade"),
                          ("Glass Garden", "Mira"), ("Solstice", "North Atlas")]
        albums = CoverFlow.albums(demoAlbums.map { (album: $0.0, artist: $0.1) })
        let palettes: [[NSColor]] = [[.systemIndigo, .systemTeal], [.systemOrange, .systemPink], [.systemYellow, .systemOrange],
                                     [.systemPink, .systemPurple, .systemOrange], [.systemRed, .systemOrange],
                                     [.systemPurple, .systemBlue], [.systemMint, .systemCyan], [.systemBlue, .white]]
        for (album, colors) in zip(albums, palettes) {
            covers[album.key] = NSImage(size: NSSize(width: 240, height: 240), flipped: false) { rect in
                NSGradient(colors: colors)?.draw(in: rect, angle: 50)
                return true
            }
        }
        tint = Color(red: 0.98, green: 0.45, blue: 0.62)
        palette = [Color(nsColor: .systemPink), Color(nsColor: .systemPurple), Color(nsColor: .systemOrange)]
        artwork = NSImage(size: NSSize(width: 120, height: 120), flipped: false) { rect in
            NSGradient(colors: [.systemPink, .systemPurple, .systemOrange])?.draw(in: rect, angle: 45)
            return true
        }
        repeatMode = .all
        shuffle = false
    }

    /// Promo video: the album view glides to this album.
    private(set) var demoCentred: String?
    func demoCentre(_ index: Int) { demoCentred = albums[index].id }

    /// Promo video: that album starts, with its own cover and colors.
    func demoPlay(_ index: Int, title: String, colors: [Color]) {
        guard isDemo else { return }
        let album = albums[index]
        nowPlaying = NowPlaying(player: .music, title: title, artist: album.artist, album: album.title,
                                isPlaying: true, duration: 214, elapsed: 0)
        artwork = covers[album.key]
        palette = colors
        tint = colors[0]
    }

    private func received(_ info: [AnyHashable: Any], from player: MediaPlayer) {
        guard !isDemo else { return }
        let previous = nowPlaying?.player == player ? nowPlaying : nil
        guard let next = NowPlaying.from(info, player: player, previous: previous) else {
            if nowPlaying?.player == player { nowPlaying = nil } // that player stopped
            return
        }
        // Another player that is merely paused doesn't take over one that is playing.
        if let current = nowPlaying, current.player != player, current.isPlaying, !next.isPlaying { return }
        nowPlaying = next
        loadArtworkIfAllowed()
        if player == .music { syncPosition() }
    }

    // MARK: Controls

    enum Command: String { case playpause, next = "next track", previous = "previous track" }

    func send(_ command: Command) {
        guard !isDemo, let player = nowPlaying?.player else { return }
        Task {
            // Asking can block until the user answers the system prompt, so it runs off the main thread.
            let status = await Self.permission(for: player, ask: true)
            needsPermission = status == OSStatus(errAEEventNotPermitted)
            let asked = Date()
            guard status == noErr, await Self.run(player, command.rawValue, { _ in true }) == true else {
                // Denied, or the player refused: the media keys do the same if you've allowed them. Not after a
                // timeout (2 s): the player may still obey, and it would skip twice.
                if status == OSStatus(errAEEventNotPermitted) || status == noErr && Date().timeIntervalSince(asked) < 1.5,
                   PasteKey.allowed { MediaKey.press(command); needsPermission = false }
                return
            }
            loadArtworkIfAllowed() // just allowed: fetch what we couldn't before
        }
    }

    /// Asks for Automation (the system prompt, once) so artwork and controls work. Called when you open
    /// the Música tab: a moment you chose, with the music in front of you.
    /// No disk cache: the privacy policy promises nothing from Spotify is kept on the Mac.
    private static let artworkSession = URLSession(configuration: .ephemeral)

    func requestAccess() {
        guard !isDemo, let player = nowPlaying?.player else { return } // the demo never talks to a real player
        Task {
            let status = await Self.permission(for: player, ask: true)
            needsPermission = status == OSStatus(errAEEventNotPermitted)
            guard status == noErr else { return }
            loadArtworkIfAllowed()
            readModes()
            if player == .music { syncPosition() }
        }
    }

    func seek(to seconds: TimeInterval) {
        if isDemo { nowPlaying?.elapsed = seconds; nowPlaying?.updated = Date(); return }
        guard let player = nowPlaying?.player else { return }
        Task {
            let status = await Self.permission(for: player, ask: true)
            needsPermission = status == OSStatus(errAEEventNotPermitted)
            // Without permission the bar stays where the song really is.
            guard status == noErr,
                  await Self.run(player, String(format: "set player position to %.2f", seconds), { _ in true }) == true,
                  var now = nowPlaying, now.player == player else { return }
            now.elapsed = seconds
            now.updated = Date()
            nowPlaying = now
        }
    }

    /// The position is an estimate between broadcasts: buffering, a Bluetooth hiccup or a sleep make the
    /// player's clock fall behind the wall clock, so a pause (AirPods out) would snap the bar back seconds.
    /// Asks the player itself, at most once per `interval`.
    func resync(after interval: TimeInterval = 3) {
        guard !isDemo, let asked = nowPlaying, Date().timeIntervalSince(lastResync) > interval else { return }
        lastResync = Date()
        Task {
            guard await Self.permission(for: asked.player, ask: false) == noErr,
                  let fresh = await Self.snapshot(asked.player),
                  // A broadcast that arrived meanwhile is newer than this answer: keep it.
                  let current = nowPlaying, current == asked else { return }
            if fresh.title == current.title {
                // Same song: only the clock changes, so the artwork, a drag on the bar and the title stay put.
                var updated = current
                updated.isPlaying = fresh.isPlaying
                updated.duration = fresh.duration ?? current.duration
                updated.elapsed = fresh.elapsed
                updated.updated = fresh.updated
                nowPlaying = updated
            } else {
                nowPlaying = fresh
                loadArtworkIfAllowed()
            }
        }
    }
    @ObservationIgnored private var lastResync = Date.distantPast
    /// QA demo: the real player must not replace the sample track.
    @ObservationIgnored private var isDemo = false

    // MARK: Repeat and shuffle

    /// Off → all → this song, like Música's own button (Spotify has no "this song" over AppleScript).
    enum RepeatMode: String, Sendable { case off, all, one }
    private(set) var repeatMode: RepeatMode?
    private(set) var shuffle: Bool?

    /// Reads both from the player (nil until known, or without permission: the buttons then hide).
    func readModes() {
        guard !isDemo, let player = nowPlaying?.player else { return }
        let asked = modeChanges
        Task {
            guard await Self.permission(for: player, ask: false) == noErr else { return }
            let script = player == .music ? "get {(song repeat) as text, shuffle enabled}" : "get {repeating, shuffling}"
            let values = await Self.run(player, script) { list -> [String]? in
                guard list.numberOfItems == 2 else { return nil }
                return (1...2).map { list.atIndex($0)?.stringValue ?? "" }
            }
            // A tap since this read began: its answer is older than the button. (This was the "tap twice" bug:
            // a read started on opening the tab landed after your tap and switched it back.)
            // Nor while Música is still applying a tap (any read then gets the old value).
            guard let values, nowPlaying?.player == player, asked == modeChanges, Date() >= settling else { return }
            repeatMode = player == .music ? RepeatMode(rawValue: values[0]) : (values[0] == "true" ? .all : .off)
            shuffle = values[1] == "true"
        }
    }

    func cycleRepeat() {
        guard let player = nowPlaying?.player, let current = repeatMode else { return }
        let next: RepeatMode = switch current {
        case .off: .all
        case .all: player == .music ? .one : .off
        case .one: .off
        }
        repeatMode = next // answers the tap at once; the player confirms below
        let command = player == .music ? "set song repeat to \(next.rawValue)" : "set repeating to \(next != .off)"
        change(player, command)
    }

    func toggleShuffle() {
        guard let player = nowPlaying?.player, let current = shuffle else { return }
        shuffle = !current
        let command = player == .music ? "set shuffle enabled to \(!current)" : "set shuffling to \(!current)"
        change(player, command)
    }

    /// Sends a mode change, then reads back what the player really did — unless you tapped again meanwhile.
    private func change(_ player: MediaPlayer, _ command: String) {
        guard !isDemo else { return }
        modeChanges += 1
        let mine = modeChanges
        settling = Date().addingTimeInterval(1.2)
        Task {
            guard await Self.permission(for: player, ask: false) == noErr else { readModes(); return }
            _ = await Self.run(player, command) { _ in true }
            // Música applies it a moment later: read straight after a `set`, it still answers the old value
            // (measured: wrong at once, right 0.5 s later), which switched the button back and made you tap
            // twice. So the button keeps your tap and the check comes once Música has caught up.
            try? await Task.sleep(for: .seconds(1.2))
            if mine == modeChanges { readModes() }
        }
    }
    @ObservationIgnored private var modeChanges = 0
    @ObservationIgnored private var settling = Date.distantPast

    /// Brings the player forward (Música or Spotify), like tapping the track on iPhone.
    func openPlayer() {
        guard let id = nowPlaying?.player.bundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: AppleScript

    /// Music doesn't broadcast its position: read it when allowed (otherwise NowPlaying estimates it).
    private func syncPosition() {
        guard let now = nowPlaying else { return }
        Task {
            guard await Self.permission(for: now.player, ask: false) == noErr,
                  let position = await Self.run(now.player, "get player position", { $0.doubleValue }),
                  var current = nowPlaying, current.trackKey == now.trackKey else { return }
            current.elapsed = position
            current.updated = Date()
            nowPlaying = current
        }
    }

    private func loadArtworkIfAllowed() {
        guard let now = nowPlaying else { return }
        if now.trackKey != artworkKey {
            artwork = nil
            tint = .white
            palette = []
        }
        guard now.trackKey != artworkKey, artworkLoading != now.trackKey else { return }
        artworkLoading = now.trackKey
        Task {
            defer { if artworkLoading == now.trackKey { artworkLoading = nil } }
            guard await Self.permission(for: now.player, ask: false) == noErr else { return }
            var data: Data?
            switch now.player {
            case .music:
                data = await Self.run(.music, "get raw data of artwork 1 of current track") { $0.data }
            case .spotify:
                if let url = await Self.run(.spotify, "get artwork url of current track", { $0.stringValue })
                    .flatMap(URL.init(string:)), url.scheme == "https",
                   // Only Spotify's own image servers: a track can't send the app anywhere else.
                   let host = url.host(), host.hasSuffix(".scdn.co") || host.hasSuffix(".spotifycdn.com") {
                    data = try? await Self.artworkSession.data(from: url).0
                }
            }
            // Decoding and averaging stay off the main thread.
            guard let data, let (image, color, colors) = await Task.detached(operation: { Self.decode(data) }).value,
                  nowPlaying?.trackKey == now.trackKey else { return }
            artwork = NSImage(cgImage: image, size: .zero)
            tint = Color(nsColor: color)
            palette = colors.map { Color(nsColor: $0) }
            artworkKey = now.trackKey
            if now.player == .spotify { rememberSpotifyAlbum(now) }
        }
    }

    /// Current state of a player that was already going when Isla started.
    private nonisolated static func snapshot(_ player: MediaPlayer) async -> NowPlaying? {
        let duration = player == .music ? "duration of current track" : "(duration of current track) / 1000"
        let script = "if player state is not stopped then return {name, artist, album} of current track & "
            + "{\(duration), player position, (player state is playing) as text}"
        guard let values = await run(player, script, { list -> [String]? in
            guard list.numberOfItems == 6 else { return nil }
            return (1...6).map { list.atIndex($0)?.stringValue ?? "" }
        }), !values[0].isEmpty else { return nil }
        return NowPlaying(player: player, title: values[0], artist: values[1], album: values[2],
                          isPlaying: values[5] == "true", duration: Double(values[3].replacingOccurrences(of: ",", with: ".")),
                          elapsed: Double(values[4].replacingOccurrences(of: ",", with: ".")))
    }

    private nonisolated static let permissionQueue = DispatchQueue(label: "isla.permission", qos: .userInitiated)
    private nonisolated static let scriptQueue = DispatchQueue(label: "isla.applescript", qos: .userInitiated)

    /// Runs `command` inside the player, only if it is running (so a player that just quit isn't relaunched),
    /// on a background queue, and reads the result there (descriptors don't cross threads).
    private nonisolated static func run<T: Sendable>(_ player: MediaPlayer, _ command: String,
                                                     _ read: @escaping @Sendable (NSAppleEventDescriptor) -> T?) async -> T? {
        let source = """
        if application id "\(player.bundleID)" is running then
        with timeout of 2 seconds
        tell application id "\(player.bundleID)" to \(command)
        end timeout
        end if
        """
        return await withCheckedContinuation { continuation in
            scriptQueue.async {
                var error: NSDictionary?
                let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
                continuation.resume(returning: result.flatMap(read))
            }
        }
    }

    /// noErr = allowed; errAEEventNotPermitted = denied; others = not asked yet or the app isn't running.
    private nonisolated static func permission(for player: MediaPlayer, ask: Bool) async -> OSStatus {
        // Never launch a player just to ask: a closed app has nothing to control.
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleID).isEmpty else {
            return OSStatus(procNotFound)
        }
        // With ask, this blocks until the user answers the prompt: run it on its own serial queue, not the
        // shared task pool, so repeated asks wait in line instead of starving every other task.
        return await withCheckedContinuation { continuation in
            permissionQueue.async {
                let target = NSAppleEventDescriptor(bundleIdentifier: player.bundleID)
                continuation.resume(returning: AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard,
                                                                                     typeWildCard, ask))
            }
        }
    }

    /// Artwork as a thumbnail, plus its average color brightened enough to show on black.
    private nonisolated static func decode(_ data: Data) -> (CGImage, NSColor, [NSColor])? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 256,
              ] as CFDictionary),
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let p = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let average = lifted(p, 0)
        // Three columns, left to right: the colours the visualizer blends, as on the iPhone.
        guard let strip = CGContext(data: nil, width: 3, height: 1, bitsPerComponent: 8, bytesPerRow: 12,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (image, average, []) }
        strip.interpolationQuality = .medium
        strip.draw(image, in: CGRect(x: 0, y: 0, width: 3, height: 1))
        guard let q = strip.data?.assumingMemoryBound(to: UInt8.self) else { return (image, average, []) }
        return (image, average, (0..<3).map { lifted(q, $0 * 4) })
    }

    /// Dark covers would give an invisible waveform on black: keep the hue, lift brightness.
    private nonisolated static func lifted(_ p: UnsafeMutablePointer<UInt8>, _ i: Int) -> NSColor {
        let color = NSColor(red: CGFloat(p[i]) / 255, green: CGFloat(p[i + 1]) / 255, blue: CGFloat(p[i + 2]) / 255, alpha: 1)
        return NSColor(hue: color.hueComponent, saturation: min(color.saturationComponent, 0.7),
                       brightness: max(color.brightnessComponent, 0.85), alpha: 1)
    }
}

// MARK: Album view

extension MediaMonitor {
    /// Key of the album playing, as `albums` names it.
    var currentAlbumKey: String? { nowPlaying.map { CoverFlow.key(album: $0.album, artist: $0.artist) } }

    /// Reads the playlist's albums: once per playlist and all of it (up to 1,200 tracks around the one playing),
    /// so the row stays put while songs change, shuffle included. Called while the album view is shown;
    /// asks nothing, so no permission prompt appears.
    func loadAlbums() {
        guard !isDemo, nowPlaying?.player == .music else { return } // Spotify's row fills in as songs play
        albumsTask?.cancel()
        albumsTask = Task {
            guard await Self.permission(for: .music, ask: false) == noErr,
                  let head = await Self.run(.music, "{index of current track, count of tracks of current playlist, "
                                                + "persistent ID of current playlist, (class of current playlist is library playlist) as text}",
                                            { list -> [String]? in
                                                guard list.numberOfItems == 4 else { return nil }
                                                return (1...4).map { list.atIndex($0)?.stringValue ?? "" } }),
                  !Task.isCancelled
            else { return } // radio, a stream or a timeout: keep the row there is (or the single cover)
            let index = Int(head[0]) ?? 0, playlist = head[2]
            // The whole library, or a song from Up Next that isn't in the playlist: the row stays as it is.
            guard index > 0, head[3] != "true", let count = Int(head[1]),
                  let range = CoverFlow.window(current: index, count: count, radius: 600) else { return }
            // Same playlist and the album is in the row: the row you're looking at never moves.
            if albumsSource != playlist || !albums.contains(where: { $0.key == currentAlbumKey }) {
                let tracks = "tracks \(range.lowerBound) thru \(range.upperBound) of current playlist"
                guard let names = await Self.run(.music, "{album, artist} of \(tracks)", Self.columns), names.count == 2,
                      !Task.isCancelled else { return }
                let row = CoverFlow.albums(zip(names[0], names[1]).map { (album: $0, artist: $1) }, firstIndex: range.lowerBound)
                if albumsSource != playlist { covers = [:] } // another playlist: two albums may share a title
                albums = row
                albumsSource = playlist // the view then loads the covers around the one you look at
            }
        }
    }

    /// Reads the covers near where you're looking (±8 albums, middle first), dropping far ones so memory stays
    /// small. A new call (you scrolled on) cancels the previous one, so the AppleScript queue stays free.
    func loadCovers(around centre: Int) {
        guard !isDemo, nowPlaying?.player == .music, albums.indices.contains(centre) else { return }
        coversTask?.cancel()
        let source = albumsSource
        coversTask = Task {
            try? await Task.sleep(for: .milliseconds(150)) // still flicking: wait for the row to settle
            // The row may have been replaced meanwhile (a shorter one): `centre` must still be in it.
            guard !Task.isCancelled, albumsSource == source, albums.indices.contains(centre) else { return }
            if covers.count > 60 {
                let keep = Set(albums[max(0, centre - 30)...min(albums.count - 1, centre + 30)].map(\.key))
                covers = covers.filter { keep.contains($0.key) }
            }
            let near = albums.indices.filter { abs($0 - centre) <= 8 }.sorted { abs($0 - centre) < abs($1 - centre) }.map { albums[$0] }
            for album in near where covers[album.key] == nil {
                guard !Task.isCancelled, albumsSource == source else { return }
                let raw = await Self.run(.music, "get raw data of artwork 1 of track \(album.firstTrack) of current playlist", { $0.data })
                if let data = raw,
                   let image = await Task.detached(operation: { Self.thumbnail(data) }).value,
                   !Task.isCancelled, albumsSource == source {
                    covers[album.key] = NSImage(cgImage: image, size: .zero)
                }
            }
        }
    }

    /// The album view closed: stop reading.
    func stopAlbums() { albumsTask?.cancel(); coversTask?.cancel() }

    /// Plays an album of the row from its first track, in the playlist (so what follows keeps playing). The track
    /// is checked inside the same script, so a playlist that changed meanwhile never plays the wrong song.
    /// shortcut: in a playlist longer than 1,200 tracks, an album that began before the window starts inside it.
    func play(_ album: CoverFlow.Album) {
        guard !isDemo, nowPlaying?.player == .music, album.firstTrack > 0 else { openPlayer(); return }
        let track = "track \(album.firstTrack) of current playlist"
        Task {
            let status = await Self.permission(for: .music, ask: true)
            needsPermission = status == OSStatus(errAEEventNotPermitted)
            guard status == noErr else { return }
            guard await Self.run(.music, "get album of \(track)", { $0.stringValue }) == album.title else {
                albumsSource = ""; loadAlbums(); return // the playlist changed: read it again instead
            }
            _ = await Self.run(.music, "play \(track)") { _ in true }
        }
    }

    /// Spotify can't list a playlist over AppleScript: the row is what played this session, newest last.
    private func rememberSpotifyAlbum(_ now: NowPlaying) {
        let key = CoverFlow.key(album: now.album, artist: now.artist)
        if !albums.contains(where: { $0.key == key }) {
            albums = Array((albums + [CoverFlow.Album(key: key, title: now.album, artist: now.artist, firstTrack: 0)]).suffix(20))
            covers = covers.filter { key, _ in albums.contains { $0.key == key } }
        }
        covers[key] = artwork
    }
    /// `{album, artist} of tracks a thru b`: two lists of strings.
    private nonisolated static func columns(_ list: NSAppleEventDescriptor) -> [[String]]? {
        guard list.numberOfItems > 0 else { return nil }
        return (1...list.numberOfItems).map { column in
            guard let items = list.atIndex(column) else { return [] }
            if items.numberOfItems == 0 { return items.stringValue.map { [$0] } ?? [] } // a one-track window
            return (1...items.numberOfItems).map { items.atIndex($0)?.stringValue ?? "" }
        }
    }

    private nonisolated static func thumbnail(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 200, // 96 pt at 2×
        ] as CFDictionary)
    }
}
