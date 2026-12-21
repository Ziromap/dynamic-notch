import Testing
@testable import IslaCore

@Suite struct NoteBulletsTests {
    @Test func dashBecomesBullet() {
        #expect(NoteText.bullets(old: "Lista\n-", new: "Lista\n- ")! == ("Lista\n• ", 8))
        #expect(NoteText.bullets(old: "-", new: "- ")! == ("• ", 2))
        #expect(NoteText.bullets(old: "a -", new: "a - ") == nil) // not at the start of the line
        #expect(NoteText.bullets(old: "", new: "- ") == nil) // pasted, not typed
        #expect(NoteText.bullets(old: "• uno", new: "• un") == nil)
    }

    @Test func returnContinuesTheList() {
        #expect(NoteText.newline(in: "• uno", at: 5)! == ("• uno\n• ", 8))
        // In the middle of a list, the cursor lands after the new bullet.
        #expect(NoteText.newline(in: "• uno\n• dos", at: 5)! == ("• uno\n• \n• dos", 8))
        #expect(NoteText.newline(in: "• uno\n\nfin", at: 5)! == ("• uno\n• \n\nfin", 8))
    }

    @Test func returnOnEmptyBulletEndsTheList() {
        #expect(NoteText.newline(in: "• uno\n• ", at: 8)! == ("• uno\n", 6))
    }

    @Test func returnElsewhereIsPlain() {
        #expect(NoteText.newline(in: "hola", at: 4) == nil)
        // On the blank line under a list: no bullet comes back.
        #expect(NoteText.newline(in: "• uno\n", at: 6) == nil)
        #expect(NoteText.newline(in: "• uno\n\nfin", at: 6) == nil)
        #expect(NoteText.newline(in: "x", at: 9) == nil)
    }
}
