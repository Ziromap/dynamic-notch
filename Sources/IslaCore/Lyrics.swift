import Foundation

/// Time-synced lyrics, read from LRC text ("[01:02.50] a line"), as LRCLIB returns them.
public struct Lyrics: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public var time: TimeInterval
        public var text: String
        /// Enhanced LRC only: when each word starts, as (characters before it, time). Empty for plain LRC.
        public var marks: [Mark] = []
    }
    public struct Mark: Equatable, Sendable {
        public var offset: Int
        public var time: TimeInterval
    }
    public var lines: [Line]

    /// nil when the text has no timed line. A line with several stamps ("[00:10][01:20] chorus") appears at each.
    public init?(lrc: String) {
        var lines: [Line] = []
        for raw in lrc.split(whereSeparator: \.isNewline) {
            var rest = Substring(raw)
            var times: [TimeInterval] = []
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                let stamp = rest[rest.index(after: rest.startIndex)..<close].split(separator: ":")
                if stamp.count == 2, let minutes = Double(stamp[0]),
                   let seconds = Double(stamp[1].replacingOccurrences(of: ",", with: ".")) {
                    let time = minutes * 60 + seconds
                    if time.isFinite, time >= 0 { times.append(time) } // "[nan:00]" would break sorting
                }
                rest = rest[rest.index(after: close)...]
            }
            // Enhanced LRC times each word ("<00:12.34>"): kept as marks, so the light follows the singer exactly.
            var text = "", marks: [Mark] = []
            var body = rest.drop { $0 == " " }
            while let open = body.range(of: #"<\d+:\d+(?:[.,]\d+)?>"#, options: .regularExpression) {
                text += body[..<open.lowerBound]
                let stamp = body[open].dropFirst().dropLast().split(separator: ":")
                if let m = Double(stamp[0]), let sec = Double(stamp[1].replacingOccurrences(of: ",", with: ".")),
                   (m * 60 + sec).isFinite {
                    marks.append(Mark(offset: text.count, time: m * 60 + sec))
                }
                body = body[open.upperBound...]
            }
            text += body
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            // Leading spaces trimmed away shift the offsets.
            let lead = text.prefix { $0.unicodeScalars.allSatisfy(CharacterSet.whitespaces.contains) }.count
            // In time order, never moving back along the line, so the light only goes forward.
            var reached = 0
            marks = marks.sorted { $0.time < $1.time }.map { mark in
                reached = max(reached, min(max(0, mark.offset - lead), trimmed.count))
                return Mark(offset: reached, time: mark.time)
            }
            // Marks only make sense for a line sung once; a repeated line ([00:10][01:20]) shares one text.
            lines += times.map { Line(time: $0, text: trimmed, marks: times.count == 1 ? marks : []) }
        }
        guard !lines.isEmpty else { return nil }
        self.lines = lines.sorted { $0.time < $1.time }
    }

    /// How much of line `index` is sung at `position`, from 0 to 1, as a share of its characters.
    /// With word marks (enhanced LRC) it follows them. Plain LRC times lines only, so it's an estimate: singers
    /// mostly fill the time up to the next line, so the line takes most of that gap, kept within a natural
    /// pace (about 0.075 s a letter) so a long instrumental pause doesn't stretch it or a short gap rush it.
    public func progress(of index: Int, at position: TimeInterval) -> Double {
        let line = lines[index]
        let count = line.text.count
        guard count > 0, position > line.time else { return position >= line.time && count == 0 ? 1 : 0 }
        let next = index + 1 < lines.count ? lines[index + 1].time : .infinity
        if !line.marks.isEmpty {
            // Points (characters, time): the line's start, each mark, and the end at the next line (or a pace).
            var points = [(0, line.time)] + line.marks.map { ($0.offset, $0.time) }
            let last = points[points.count - 1]
            points.append((count, min(next, last.1 + Double(count - last.0) * 0.075 + 0.2)))
            guard let i = points.lastIndex(where: { $0.1 <= position }) else { return 0 }
            guard i + 1 < points.count else { return 1 }
            let (a, b) = (points[i], points[i + 1])
            let t = b.1 > a.1 ? (position - a.1) / (b.1 - a.1) : 1
            return min(1, (Double(a.0) + t * Double(b.0 - a.0)) / Double(count))
        }
        let natural = max(1, Double(count) * 0.075)
        let length = min(next - line.time, min(max((next - line.time) * 0.85, natural * 0.8), natural * 1.6))
        guard length > 0 else { return 1 }
        return Self.sweep(line.text, at: min(1, (position - line.time) / length))
    }

    /// Where the light is along `text` when `fraction` of the line's time has gone. Words aren't sung at an even
    /// pace: each takes time by its syllables, and the last one is held longer, as singers end a line. So the
    /// light hurries over "in a" and lingers on "dark".
    public static func sweep(_ text: String, at fraction: Double) -> Double {
        let chars = Array(text)
        // Words with the space after them: (first character, characters, weight).
        var words: [(start: Int, length: Int, weight: Double)] = []
        var i = 0
        while i < chars.count {
            let start = i
            while i < chars.count, !chars[i].isWhitespace { i += 1 }
            let word = String(chars[start..<i])
            while i < chars.count, chars[i].isWhitespace { i += 1 }
            // Punctuation on its own ("—", "...") is passed over, not sung.
            let sung = word.contains { $0.isLetter || $0.isNumber }
            if !word.isEmpty { words.append((start, i - start, sung ? Double(syllables(word)) : 0.1)) }
        }
        guard !words.isEmpty, fraction > 0 else { return fraction <= 0 ? 0 : 1 }
        if words.count > 1, let last = words.lastIndex(where: { $0.weight >= 1 }) { words[last].weight *= 1.6 }
        let total = words.reduce(0) { $0 + $1.weight }
        var elapsed = fraction * total
        for word in words {
            if elapsed < word.weight {
                return (Double(word.start) + elapsed / word.weight * Double(word.length)) / Double(chars.count)
            }
            elapsed -= word.weight
        }
        return 1
    }

    /// Syllables as groups of vowels: right for Spanish, close for English (a silent "e" counts, "time" = 2,
    /// a small error; dropping it would cut "noche" or "madre" short). Text without vowels (numbers, CJK)
    /// counts by its length, at least 1.
    public static func syllables(_ word: String) -> Int {
        let vowels = Set("aeiouyáéíóúàèìòùäëïöüâêîôûãõ")
        let letters = Array(word.lowercased())
        var groups = 0, inVowel = false
        for c in letters {
            let v = vowels.contains(c)
            if v, !inVowel { groups += 1 }
            inVowel = v
        }
        return groups > 0 ? groups : max(1, letters.filter(\.isLetter).count / 2)
    }

    /// The line being sung at `position`; nil before the first one.
    public func index(at position: TimeInterval) -> Int? {
        lines.lastIndex { $0.time <= position }
    }
}
