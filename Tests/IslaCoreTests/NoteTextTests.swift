import Testing
import IslaCore

@Test func noteTitleLinesAndEscaping() {
    #expect(NoteText.html("Compras\nleche & pan\n\n<b>") ==
            "<div><h1>Compras</h1></div><div>leche &amp; pan</div><div><br></div><div>&lt;b&gt;</div>")
    let script = NoteText.script("Dijo \"hola\" \\ adiós")
    #expect(script.contains("Dijo \\\"hola\\\" \\\\ adiós"))
    #expect(script.hasPrefix("tell application id \"com.apple.Notes\""))
}
