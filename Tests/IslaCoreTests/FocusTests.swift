import Foundation
import Testing
@testable import IslaCore

@Test func focusGoesThroughFourRounds() {
    var focus = Focus(.classic)
    var seen: [Focus.Phase] = [], counted = 0
    for _ in 0..<8 {
        seen.append(focus.phase)
        if focus.finish() { counted += 1 }
    }
    #expect(seen == [.work, .rest, .work, .rest, .work, .rest, .work, .longRest])
    #expect(counted == 4)
    #expect(focus == Focus(.classic)) // and round again
}

@Test func focusSleptThroughIsNotCounted() {
    var focus = Focus(.long)
    let counted = focus.finish(late: 3600)
    #expect(!counted)
    #expect(focus == Focus(.long))
}

@Test func focusResumesWhereItWasPaused() {
    let now = Date(timeIntervalSinceReferenceDate: 0)
    var focus = Focus(.classic)
    #expect(focus.countdown(at: now).remaining(at: now) == 1500)
    focus.paused = 300
    #expect(focus.countdown(at: now).remaining(at: now) == 300)
    #expect(abs(focus.countdown(at: now).progress(at: now) - 0.8) < 0.001)
}
