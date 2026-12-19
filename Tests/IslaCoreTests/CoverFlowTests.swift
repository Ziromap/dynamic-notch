import Testing
@testable import IslaCore

@Test func centreCoverFacesForward() {
    let p = CoverFlow.placement(distance: 0, width: 100)
    #expect(p == CoverFlow.Placement(x: 0, degrees: 0, scale: 1))
}

@Test func sideCoversTurnTowardTheCentreAndStack() {
    let right = CoverFlow.placement(distance: 1, width: 100)
    let left = CoverFlow.placement(distance: -2, width: 100)
    #expect(abs(right.x - 78) < 1e-9 && right.degrees == -62)
    #expect(abs(left.x + 102) < 1e-9 && left.degrees == 62)   // 78 + one stacked step of 24
    // Halfway through a scroll the cover is halfway turned: no jump.
    #expect(CoverFlow.placement(distance: 0.5, width: 100).degrees == -31)
}

@Test func albumsKeepPlaylistOrderOnce() {
    let albums = CoverFlow.albums([("Thriller", "MJ"), ("Thriller", "MJ"), ("Bad", "MJ"), ("Thriller", "MJ")], firstIndex: 10)
    #expect(albums.map(\.title) == ["Thriller", "Bad"])
    #expect(albums.map(\.firstTrack) == [10, 12])
    // A compilation stays one cover; tracks without an album are grouped by artist.
    #expect(CoverFlow.albums([("Hits", "A"), ("Hits", "B"), ("", "C"), ("", "D")]).count == 3)
}

@Test func windowStaysInsideThePlaylist() {
    #expect(CoverFlow.window(current: 3, count: 500) == 1...63)
    #expect(CoverFlow.window(current: 500, count: 500) == 440...500)
    #expect(CoverFlow.window(current: 1, count: 0) == nil)
}
