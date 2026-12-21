import IslaCore
import Testing

@Suite struct LyricsTests {
    @Test func readsTimedLines() throws {
        let lyrics = try #require(Lyrics(lrc: "[ar: Someone]\n[00:12.30] First\n[00:15,00]Second\n[00:20.00]\n"))
        #expect(lyrics.lines.map(\.text) == ["First", "Second", ""])
        #expect(lyrics.lines[0].time == 12.3)
        #expect(lyrics.index(at: 5) == nil)
        #expect(lyrics.index(at: 14) == 0)
        #expect(lyrics.index(at: 15) == 1)
        #expect(lyrics.index(at: 300) == 2)
    }

    @Test func progressAlongALine() throws {
        // 20 letters (natural 1.5 s) with a 2 s gap: sung over 1.7 s (85 % of the gap).
        let lyrics = try #require(Lyrics(lrc: "[00:10.00]aaaaaaaaaaaaaaaaaaaa\n[00:12.00]b\n[01:00.00]c"))
        #expect(lyrics.progress(of: 0, at: 9) == 0)
        #expect(abs(lyrics.progress(of: 0, at: 10.85) - 0.5) < 0.001) // one word: an even pace
        #expect(lyrics.progress(of: 0, at: 11.9) == 1)
        // A long pause after: a natural pace (1 s minimum, at most 1.6×), not stretched over 48 s.
        #expect(lyrics.progress(of: 1, at: 13.7) == 1)
    }

    @Test func lightLingersOnLongWords() {
        #expect(Lyrics.syllables("dark") == 1)
        #expect(Lyrics.syllables("waiting") == 2)
        #expect(Lyrics.syllables("noche") == 2)
        #expect(Lyrics.syllables("corazón") == 3)
        // "in a dark": weights 1, 1, 1×1.6 → after 2 of 3.6, the light is at the start of "dark".
        #expect(abs(Lyrics.sweep("in a dark", at: 2 / 3.6) - 5.0 / 9) < 0.001)
        #expect(Lyrics.sweep("in a dark", at: 0) == 0)
        #expect(Lyrics.sweep("in a dark", at: 1) == 1)
        // A dash at the end is passed over: the held last word is "quiero", which ends near the end.
        #expect(Lyrics.sweep("te quiero —", at: 0.99) > 0.8)
    }

    @Test func wordMarksLeadTheLight() throws {
        let lyrics = try #require(Lyrics(lrc: "[00:01.00]<00:01.00>Word <00:03.00>two\n[00:05.00]x"))
        let line = lyrics.lines[0]
        #expect(line.text == "Word two")
        #expect(line.marks.map(\.offset) == [0, 5])
        // "Word " (5 of 8 characters) is sung from 1 s to 3 s.
        #expect(abs(lyrics.progress(of: 0, at: 2) - 2.5 / 8) < 0.001)
        #expect(abs(lyrics.progress(of: 0, at: 3) - 5.0 / 8) < 0.001)
        // A leading space and marks out of order keep the offsets right and the light moving forward.
        let odd = try #require(Lyrics(lrc: "[00:01.00] <00:03.00>two <00:01.00>Word"))
        #expect(odd.lines[0].marks.map(\.offset) == [4, 4])
        #expect(Lyrics(lrc: "[nan:00]x\n[00:01.00]y")?.lines.map(\.text) == ["y"])
    }

    @Test func repeatedStampsAndPlainText() throws {
        let lyrics = try #require(Lyrics(lrc: "[00:30.00][00:10.00] Chorus\n[00:20.00] Verse"))
        #expect(lyrics.lines.map(\.text) == ["Chorus", "Verse", "Chorus"])
        #expect(Lyrics(lrc: "just words\nno times") == nil)
        #expect(Lyrics(lrc: "[00:01.00]<00:01.00>Word <00:01.50>by word")?.lines.first?.text == "Word by word")
    }
}
