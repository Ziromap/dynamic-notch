import Foundation
import Testing
@testable import IslaCore

@Test func readsSpotifyBroadcast() {
    let info: [AnyHashable: Any] = ["Name": "Song", "Artist": "Band", "Album": "LP", "Player State": "Playing",
                                    "Duration": 200_000, "Playback Position": 12.5]
    let start = Date(timeIntervalSince1970: 0)
    let now = NowPlaying.from(info, player: .spotify, previous: nil, at: start)
    #expect(now?.title == "Song" && now?.duration == 200 && now?.isPlaying == true)
    #expect(now?.position(at: start.addingTimeInterval(10)) == 22.5)
    #expect(now?.position(at: start.addingTimeInterval(1000)) == 200) // never past the end
}

@Test func musicPositionComesFromPreviousState() {
    let start = Date(timeIntervalSince1970: 0)
    let playing: [AnyHashable: Any] = ["Name": "A", "Player State": "Playing", "Total Time": 180_000]
    let first = NowPlaying.from(playing, player: .music, previous: nil, at: start)
    #expect(first?.elapsed == 0) // a new track that starts playing starts at 0
    var paused = playing; paused["Player State"] = "Paused"
    let later = NowPlaying.from(paused, player: .music, previous: first, at: start.addingTimeInterval(30))
    #expect(later?.isPlaying == false && later?.position(at: start.addingTimeInterval(99)) == 30)
    let other = NowPlaying.from(["Name": "B", "Player State": "Paused"], player: .music, previous: later, at: start)
    #expect(other?.elapsed == nil) // unknown: no progress bar rather than a wrong one
}

@Test func stoppedOrEmptyMeansNothingPlaying() {
    #expect(NowPlaying.from(["Name": "A", "Player State": "Stopped"], player: .music, previous: nil) == nil)
    #expect(NowPlaying.from(["Player State": "Playing"], player: .spotify, previous: nil) == nil)
}

@Test func musicRepeatingTheSameTrackStartsOver() {
    let start = Date(timeIntervalSince1970: 0)
    let info: [AnyHashable: Any] = ["Name": "A", "Player State": "Playing", "Total Time": 180_000]
    let first = NowPlaying.from(info, player: .music, previous: nil, at: start)
    let again = NowPlaying.from(info, player: .music, previous: first, at: start.addingTimeInterval(180))
    #expect(again?.elapsed == 0)
}
