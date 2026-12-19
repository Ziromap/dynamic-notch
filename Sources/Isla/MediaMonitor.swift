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
                repeatMode = nil
                shuffle = nil
                if nowPlaying != nil { readModes() }
            }
        }
    }
    @ObservationIgnored var onPlayingChange: (() -> Void)?
    private(set) var artwork: NSImage?
    /// Average artwork color, brightened, for the waveform (like iOS).
    private(set) var tint: Color = .white
    /// The cover's colours from left to right, for the visualizer's gradient (empty: use `tint`).
    private(set) var palette: [Color] = []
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
                guard let self, self.nowPlaying?.player.bundleID == id else { return }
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
        nowPlaying = NowPlaying(player: .music, title: "Midnight City", artist: "M83", album: "Hurry Up, We're Dreaming",
                                isPlaying: true, duration: 243, elapsed: 61)
        tint = Color(red: 0.98, green: 0.45, blue: 0.62)
        palette = [Color(nsColor: .systemPink), Color(nsColor: .systemPurple), Color(nsColor: .systemOrange)]
        artwork = NSImage(size: NSSize(width: 120, height: 120), flipped: false) { rect in
            NSGradient(colors: [.systemPink, .systemPurple, .systemOrange])?.draw(in: rect, angle: 45)
            return true
        }
        repeatMode = .all
        shuffle = false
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
            guard status == noErr else { return }
            _ = await Self.run(player, command.rawValue) { _ in true }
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
        guard !isDemo, let player = nowPlaying?.player else { return }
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

    /// The position is an estimate between broadcasts: buffering, a sleep or a missed broadcast at a
    /// track change leave it stuck at the end. Asks the player itself, at most every few seconds.
    func resync() {
        guard !isDemo, let asked = nowPlaying, Date().timeIntervalSince(lastResync) > 3 else { return }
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
                    .flatMap(URL.init(string:)), url.scheme == "https" {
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
