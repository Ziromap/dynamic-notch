import Foundation

/// The names people type for a currency instead of its code, in Spanish and English, and what they may have meant.
public enum Currencies {
    /// Signs that mean one currency wherever you are. "$" and "C$" depend on the region: see `code(forSign:local:)`.
    static let signs: [String: String] = [
        "€": "EUR", "£": "GBP", "¥": "JPY", "₡": "CRC", "₲": "PYG", "₩": "KRW", "₹": "INR", "₽": "RUB", "₺": "TRY",
        "₪": "ILS", "₫": "VND", "₴": "UAH", "₦": "NGN", "₱": "PHP", "฿": "THB",
        "US$": "USD", "R$": "BRL", "MX$": "MXN", "CA$": "CAD", "A$": "AUD", "AU$": "AUD", "NZ$": "NZD", "HK$": "HKD",
        "NT$": "TWD", "RD$": "DOP",
    ]

    /// Regions that write their own money with a plain "$". Anywhere else it's the US dollar.
    static let dollarSign: Set<String> = ["MXN", "COP", "CLP", "ARS", "UYU", "DOP", "CAD", "AUD", "NZD", "HKD", "SGD", "TWD"]

    static func code(forSign sign: String, local: String?) -> String? {
        let upper = sign == "a$" ? sign : sign.uppercased() // "10 a$": "a", then the sign
        return switch upper {
        case "$": local.flatMap { dollarSign.contains($0) ? $0 : nil } ?? "USD"
        case "C$": local == "CAD" ? "CAD" : "NIO"
        default: signs[upper]
        }
    }

    /// Words that name several currencies but usually mean one. "peso", "corona" or "dinar" don't: the local one
    /// if there is one, or a suggestion for each.
    private static let usual: [String: String] = [
        "dolar": "USD", "dolares": "USD", "dollar": "USD", "dollars": "USD", "euro": "EUR", "euros": "EUR",
        "cordoba": "NIO", "cordobas": "NIO",
        "cordoba nicaraguense": "NIO", "cordobas nicaraguenses": "NIO", // macOS calls it "córdoba oro"
        "franco": "CHF", "francos": "CHF", "franc": "CHF", "francs": "CHF",
        "yen": "JPY", "yenes": "JPY", "yuan": "CNY", "yuanes": "CNY", "renminbi": "CNY", "rupia": "INR", "rupias": "INR",
        "rupee": "INR", "rupees": "INR", "real": "BRL", "reales": "BRL", "won": "KRW", "rublo": "RUB", "rublos": "RUB",
        "ruble": "RUB", "rubles": "RUB", "lira": "TRY", "liras": "TRY", "colon": "CRC", "colones": "CRC",
        "esterlina": "GBP", "esterlinas": "GBP", "sterling": "GBP", "sol": "PEN", "soles": "PEN",
        "dolar americano": "USD", "dolares americanos": "USD", "american dollar": "USD", "american dollars": "USD",
        "bolivar": "VES", "bolivares": "VES", "zloty": "PLN", "rand": "ZAR",
    ]

    static func fold(_ text: String) -> String {
        text.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "en"))
    }

    /// Every name of each currency in use, singular and plural: "cordoba nicaraguense", "nicaraguan cordobas"… → NIO.
    private static let names: [String: String] = {
        var names: [String: String] = [:]
        for language in ["es", "en"] {
            for code in Locale.commonISOCurrencyCodes {
                let style = Decimal.FormatStyle.Currency(code: code, locale: Locale(identifier: language))
                    .presentation(.fullName).precision(.fractionLength(0))
                for amount in [1, 2] as [Decimal] {
                    let name = fold(amount.formatted(style)).trimmingCharacters(in: .letters.inverted) // without the amount
                    if name.count > 2, name != code.lowercased() { names[name] = names[name] ?? code }
                }
            }
        }
        return names
    }()

    /// Each word of a name with the currencies that carry it: "peso" → MXN, COP… Only its noun: the first word in
    /// Spanish, the last in English; the other end is a country ("mexicano", "mexican"), a hint for suggestions.
    private static let words: [String: Set<String>] = {
        var words: [String: Set<String>] = [:]
        for (name, code) in names { for word in name.split(separator: " ") where word.count > 2 { words[String(word), default: []].insert(code) } }
        return words
    }()

    /// The currency a whole name means ("córdobas", "dólares canadienses", "Swiss francs"), or nil if it could be several.
    static func code(named name: String, local: String?) -> String? {
        let name = fold(name)
        if let code = names[name] { return code }
        let owners = words[name] ?? []
        if let local, owners.contains(local) { return local } // "pesos" in Mexico, "dólares" in Canada
        if let code = usual[name] { return code }
        return owners.count == 1 ? owners.first : nil
    }

    /// `wide`: every currency with that word ("dólares" → USD, CAD…), to match it with the word beside it.
    /// Currencies a mistyped word may have meant, likeliest first: "NIIO" → NIO, "cordova" → NIO, "pesos" → MXN, COP…
    static func guesses(for word: String, among codes: Set<String>, local: String?, wide: Bool = false) -> [String] {
        let typed = fold(word)
        guard typed.count > 1 else { return [] }
        var scores: [String: Int] = [:]
        func add(_ code: String, _ score: Int) { if codes.contains(code) { scores[code] = min(scores[code] ?? .max, score) } }
        for code in codes {
            let lower = code.lowercased()
            if typed.count <= 5 {
                if typed.count == 2 ? lower.hasPrefix(typed) : distance(typed, lower) == 1 { add(code, 1) }
            }
        }
        // A short word a letter off another short word says little: only longer ones.
        let reach = typed.count >= 7 ? 2 : typed.count >= 4 ? 1 : 0
        for (name, owners) in words where abs(name.count - typed.count) <= reach {
            let off = distance(typed, name)
            if off <= reach { for code in wide ? Array(owners) : usual[name].map({ [$0] }) ?? Array(owners) { add(code, off) } }
        }
        for (name, code) in usual where abs(name.count - typed.count) <= reach {
            let off = distance(typed, name)
            if off <= reach { add(code, off) }
        }
        // Yours first, then the ones used most, then by code: always the same order.
        let common = ["USD", "EUR", "MXN", "GBP", "CAD", "BRL", "COP", "ARS", "CLP", "PEN", "CHF", "JPY", "CNY"]
        func rank(_ code: String) -> Int { code == local ? -1 : common.firstIndex(of: code) ?? common.count }
        return scores.keys.sorted { (scores[$0]!, rank($0), $0) < (scores[$1]!, rank($1), $1) }
    }

    /// Whether some name starts like this: still being typed, so not a mistake yet. A whole word isn't.
    static func isPrefix(_ word: String) -> Bool {
        let typed = fold(word)
        if words[typed] != nil || usual[typed] != nil { return false }
        return words.keys.contains { $0.hasPrefix(typed) } || usual.keys.contains { $0.hasPrefix(typed) }
    }

    /// Letters to add, remove, change or swap with the next one to turn `a` into `b`.
    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        guard !a.isEmpty, !b.isEmpty else { return max(a.count, b.count) }
        var rows = [Array(0...b.count)]
        for i in 1...a.count {
            var row = [i]
            for j in 1...b.count {
                var best = min(rows[i - 1][j] + 1, row[j - 1] + 1, rows[i - 1][j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { best = min(best, rows[i - 2][j - 2] + 1) }
                row.append(best)
            }
            rows.append(row)
        }
        return rows[a.count][b.count]
    }
}

extension Calculator {
    /// A currency to use instead of a word the calculator couldn't read, and the expression with it in place.
    public struct Suggestion: Equatable, Sendable {
        public let code: String
        public let expression: String
    }

    /// The word that isn't a unit, currency, function or keyword, if that's why the expression has no result.
    public func unknownWord(in text: String) -> String? { unknownRange(in: text).map { String(text[$0]) } }

    /// Whether the text ends in that word and it may just be half typed ("10 kilom").
    public func isStillTyping(_ word: String, in text: String) -> Bool {
        guard text.hasSuffix(word) else { return false }
        let typed = Currencies.fold(word)
        return Currencies.isPrefix(word) || Self.keywords.contains { $0.hasPrefix(typed) }
            || unitNames.contains { $0.lowercased().hasPrefix(typed) && $0.lowercased() != typed }
    }

    private static let keywords: Set = ["to", "in", "as", "a", "en", "xor", "mod", "pi", "e", "tau", "ans", "sqrt", "cbrt", "abs", "round", "floor",
                                        "ceil", "ln", "log", "log2", "exp", "sin", "cos", "tan", "asin", "acos", "atan", "min", "max", "pow", "hypot"]

    private func unknownRange(in text: String) -> Range<String.Index>? {
        guard (try? evaluate(text)) == nil else { return nil }
        // Whole words only: the x of 0xFF or the digits of log2 aren't words of their own.
        var from = text.startIndex
        while let range = text.range(of: #"(?<![\p{L}\p{N}])\p{L}{2,}\$?(?![\p{L}\p{N}])"#, options: .regularExpression, range: from..<text.endIndex) {
            let word = String(text[range])
            if !Self.keywords.contains(word.lowercased()), unit(named: word) == nil { return range }
            from = range.upperBound
        }
        return nil
    }

    /// Up to `limit` currencies the unknown word may have meant, none while it's still being typed.
    /// Each one gives a result when used.
    public func suggestions(for text: String, limit: Int = 4) -> [Suggestion] {
        guard !rates.isEmpty, (try? evaluate(text)) == nil else { return [] }
        if let word = unknownWord(in: text) {
            guard !isStillTyping(word, in: text) else { return [] }
        } else if mentionsCurrency(in: text),
                  let pounds = text.range(of: #"\b(libras?|pounds?)\b"#, options: [.regularExpression, .caseInsensitive]) {
            let fixed = text.replacingCharacters(in: pounds, with: "GBP") // "100 libras a euros": a weight until told otherwise
            return (try? evaluate(fixed)) == nil ? [] : [Suggestion(code: "GBP", expression: fixed)]
        } else { return [] }
        var found: [Suggestion] = []
        for fix in fixes(text) where found.count < limit {
            // Another word wrong too: the same one again gets the same currency, a different one its likeliest.
            var expression = fix.expression
            for _ in 0..<3 {
                guard let next = unknownWord(in: expression) else { break }
                let more = fixes(expression)
                guard let step = Currencies.fold(next) == Currencies.fold(fix.word) ? more.first(where: { $0.code == fix.code }) : more.first else { break }
                expression = step.expression
            }
            if (try? evaluate(expression)) != nil { found.append(Suggestion(code: fix.code, expression: expression)) }
        }
        return found
    }

    /// The first unknown word replaced by each currency it may be. With another word of a name beside it, both count
    /// and both go: "dólares canadiences" → CAD.
    private func fixes(_ text: String) -> [(word: String, code: String, expression: String)] {
        guard let range = unknownRange(in: text) else { return [] }
        let word = String(text[range]), codes = Set(rates.keys)
        func using(_ guesses: [String], _ range: Range<String.Index>) -> [(word: String, code: String, expression: String)] {
            guesses.map { (word, $0, text.replacingCharacters(in: range, with: $0)) }
        }
        let own = Currencies.guesses(for: word, among: codes, local: local, wide: true)
        let before = text.range(of: #"\p{L}{3,}\s+$"#, options: .regularExpression, range: text.startIndex..<range.lowerBound)
        let after = text.range(of: #"^\s+\p{L}{3,}"#, options: .regularExpression, range: range.upperBound..<text.endIndex)
        for beside in [before, after].compactMap({ $0 }) {
            let other = text[beside].trimmingCharacters(in: .whitespaces)
            let both = Set(Currencies.guesses(for: other, among: codes, local: local, wide: true))
            let shared = own.filter(both.contains)
            if !shared.isEmpty { return using(shared, min(beside.lowerBound, range.lowerBound)..<max(beside.upperBound, range.upperBound)) }
        }
        return using(Currencies.guesses(for: word, among: codes, local: local), range)
    }

    /// Whether the text names a currency by code, name or sign, with or without rates to use it.
    public func mentionsCurrency(in text: String) -> Bool {
        if text.contains(where: { $0 == "$" || Currencies.signs[String($0)] != nil }) { return true }
        let plain = Calculator() // without rates: "cup" is a cup, not a reason to go online
        let codes = Set(Locale.commonISOCurrencyCodes)
        return text.split { !$0.isLetter }.map(String.init).contains { word in
            word.count > 2 && plain.unit(named: word) == nil
                && (codes.contains(word.uppercased()) || Currencies.code(named: word, local: local) != nil)
        }
    }
}
