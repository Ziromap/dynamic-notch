/// Turns a quick note into what Notes stores: HTML, first line as the title (Notes makes it the note's
/// name), each line its own paragraph, and the result made safe inside an AppleScript string.
public enum NoteText {
    public static func html(_ text: String) -> String {
        let lines = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        return lines.enumerated().map { index, line in
            let safe = escapeHTML(line)
            if index == 0 { return "<div><h1>\(safe)</h1></div>" }
            return "<div>\(safe.isEmpty ? "<br>" : safe)</div>"
        }.joined()
    }

    /// The AppleScript that makes the note: quotes and backslashes escaped so text can't end the string.
    public static func script(_ text: String) -> String {
        let body = html(text).replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "tell application id \"com.apple.Notes\" to make new note with properties {body:\"\(body)\"}"
    }

    static func escapeHTML(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}

import Foundation

extension NoteText {
    static let bullet = "• "

    /// "- " typed at the start of a line becomes "• ". Only a single typed character counts, so pasting
    /// and deleting are left alone. Returns the new text and the cursor (in characters), or nil.
    public static func bullets(old: String, new: String) -> (text: String, cursor: Int)? {
        let before = Array(old), after = Array(new)
        guard after.count == before.count + 1 else { return nil }
        var at = zip(before, after).prefix { $0 == $1 }.count // where the character went in
        while at > 0, after[at - 1] == after[at] { at -= 1 } // in a run it may have gone in first
        let lineStart = after[..<at].lastIndex(of: "\n").map { $0 + 1 } ?? 0
        guard after[at] == " ", String(after[lineStart..<at]) == "-" else { return nil }
        var text = after
        text.replaceSubrange(lineStart...at, with: bullet)
        return (String(text), at + 1)
    }

    /// Return at `cursor` (in characters) on a bullet line: the next line gets a bullet, or, on an empty
    /// bullet, the list ends and the line is left blank. nil when the line isn't a bullet.
    public static func newline(in text: String, at cursor: Int) -> (text: String, cursor: Int)? {
        var chars = Array(text)
        guard cursor >= 0, cursor <= chars.count else { return nil }
        let lineStart = chars[..<cursor].lastIndex(of: "\n").map { $0 + 1 } ?? 0
        let lineEnd = chars[cursor...].firstIndex(of: "\n") ?? chars.count
        let line = String(chars[lineStart..<cursor])
        guard line.hasPrefix(bullet) else { return nil }
        if line == bullet, lineEnd == cursor {
            chars.removeSubrange(lineStart..<cursor)
            return (String(chars), lineStart)
        }
        chars.insert(contentsOf: "\n" + bullet, at: cursor)
        return (String(chars), cursor + 1 + bullet.count)
    }
}
