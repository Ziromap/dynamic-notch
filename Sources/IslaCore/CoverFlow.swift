/// The landscape album view: where each cover sits, how far it turns and which ones are albums at all.
public enum CoverFlow {
    /// A cover's place for a given distance from the centre, `d` in covers (fractional while scrolling).
    public struct Placement: Equatable, Sendable {
        /// Horizontal position of the cover's centre, in points from the view's centre.
        public var x: Double
        /// Turn around the vertical axis, in degrees: side covers face the centre.
        public var degrees: Double
        public var scale: Double
    }

    /// The centre cover stands alone; once a cover leaves it, it turns to `maxDegrees` and joins a tight stack.
    public static func placement(distance d: Double, width w: Double, maxDegrees: Double = 62) -> Placement {
        let side = d < 0 ? -1.0 : 1.0
        let near = min(abs(d), 1)            // 0 at the centre, 1 once it is a side cover
        let far = max(abs(d) - 1, 0)         // how deep into the stack
        let x = side * (near * w * 0.78 + far * w * 0.24)
        return Placement(x: x, degrees: -side * near * maxDegrees, scale: 1 - near * 0.12)
    }

    /// One cover per album, in the order the playlist plays them (a track of an album already shown adds nothing).
    public struct Album: Equatable, Sendable, Identifiable {
        public var id: String { key }
        public let key: String
        public let title: String
        public let artist: String
        /// Index (1-based, as Music counts) of the album's first track in the playlist: what a click plays.
        public let firstTrack: Int

        public init(key: String, title: String, artist: String, firstTrack: Int) {
            self.key = key; self.title = title; self.artist = artist; self.firstTrack = firstTrack
        }
    }

    public static func albums(_ tracks: [(album: String, artist: String)], firstIndex: Int = 1) -> [Album] {
        var seen = Set<String>()
        var result: [Album] = []
        for (offset, track) in tracks.enumerated() {
            let key = key(album: track.album, artist: track.artist)
            guard seen.insert(key).inserted else { continue }
            result.append(Album(key: key, title: track.album, artist: track.artist, firstTrack: firstIndex + offset))
        }
        return result
    }

    /// shortcut: albums are told apart by title (a compilation's tracks have different artists); add the album
    /// artist if two albums of one playlist ever share a title.
    public static func key(album: String, artist: String) -> String { album.isEmpty ? "|" + artist : album }

    /// The tracks worth reading around the one playing: a library playlist can hold thousands.
    public static func window(current: Int, count: Int, radius: Int = 60) -> ClosedRange<Int>? {
        guard count > 0 else { return nil }
        let current = min(max(current, 1), count)
        return max(1, current - radius)...min(count, current + radius)
    }
}
