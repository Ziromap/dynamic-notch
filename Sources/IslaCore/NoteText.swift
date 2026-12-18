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
