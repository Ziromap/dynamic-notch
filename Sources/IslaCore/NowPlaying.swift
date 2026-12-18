import Foundation

/// Players Isla can follow. macOS only lets Apple-signed apps read the system-wide "Now Playing",
/// so Isla listens to the notifications these two apps broadcast instead.
public enum MediaPlayer: String, Sendable, CaseIterable {
    case music, spotify

    public var bundleID: String { self == .music ? "com.apple.Music" : "com.spotify.client" }
    public var name: String { self == .music ? "Música" : "Spotify" }
    public var notification: String { self == .music ? "com.apple.Music.playerInfo" : "com.spotify.client.PlaybackStateChanged" }
}

public struct NowPlaying: Equatable, Sendable {
    public var player: MediaPlayer
    public var title: String
    public var artist: String
    public var album: String
    public var isPlaying: Bool
    public var duration: TimeInterval?
    /// Position when `updated` was taken; nil when the player didn't say.
    public var elapsed: TimeInterval?
    public var updated: Date

    public init(player: MediaPlayer, title: String, artist: String = "", album: String = "", isPlaying: Bool,
                duration: TimeInterval? = nil, elapsed: TimeInterval? = nil, updated: Date = Date()) {
        self.player = player; self.title = title; self.artist = artist; self.album = album
        self.isPlaying = isPlaying; self.duration = duration; self.elapsed = elapsed; self.updated = updated
    }

    public var trackKey: String { "\(player.rawValue)|\(title)|\(artist)|\(album)" }

    public func position(at date: Date) -> TimeInterval? {
        guard let elapsed else { return nil }
        let position = elapsed + (isPlaying ? max(0, date.timeIntervalSince(updated)) : 0)
        return duration.map { min(position, $0) } ?? position
    }

    /// Reads a player's broadcast. nil when it stopped or sent no track.
    /// `previous` fills the position Music leaves out: 0 for a new track that starts playing,
    /// otherwise where the same track was.
    public static func from(_ info: [AnyHashable: Any], player: MediaPlayer, previous: NowPlaying?,
                            at date: Date = Date()) -> NowPlaying? {
        guard info["Player State"] as? String != "Stopped",
              let title = info["Name"] as? String, !title.isEmpty else { return nil }
        let ms = (info[player == .music ? "Total Time" : "Duration"] as? NSNumber)?.doubleValue
        var now = NowPlaying(player: player, title: title, artist: info["Artist"] as? String ?? "",
                             album: info["Album"] as? String ?? "", isPlaying: info["Player State"] as? String == "Playing",
                             duration: ms.map { $0 / 1000 }, elapsed: (info["Playback Position"] as? NSNumber)?.doubleValue,
                             updated: date)
        if now.elapsed == nil {
            if let previous, previous.trackKey == now.trackKey,
               // Same track broadcast again at its end while playing: repeat-one, so it starts over.
               !(previous.isPlaying && now.isPlaying && (now.duration.map { (previous.position(at: date) ?? 0) >= $0 - 2 } ?? false)) {
                now.elapsed = previous.position(at: date)
            } else if now.isPlaying {
                now.elapsed = 0
            }
        }
        return now
    }
}
