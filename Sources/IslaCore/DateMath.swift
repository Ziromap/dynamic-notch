import Foundation

/// Herramientas › Fecha: "hoy + 45 días", "días hasta 25/12", "entre 1/3 y 15/8", a Unix timestamp or a date.
public struct DateMath {
    public enum Answer: Equatable, Sendable {
        /// A moment: shown as a date (and its timestamp).
        case date(Date)
        /// Days from today until a date (negative: it already passed).
        case days(Int)
        /// Days between two given dates (negative: given in reverse order).
        case span(Int)
    }

    public let now: Date
    public let calendar: Calendar
    /// Day before month in "1/3" (Spanish); month first in English.
    public let dayFirst: Bool

    public init(now: Date = Date(), calendar: Calendar = .current, dayFirst: Bool) {
        self.now = now
        self.calendar = calendar
        self.dayFirst = dayFirst
    }

    public func evaluate(_ text: String) -> Answer? {
        let words = text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .replacingOccurrences(of: ",", with: " ")
            .split(whereSeparator: \.isWhitespace).map(String.init)
            .filter { !["el", "la", "the", "del"].contains($0) } // "días hasta el 25/12"
        guard !words.isEmpty else { return nil }
        // "entre X y Y", "desde X hasta Y", "between X and Y"
        if ["entre", "between", "from", "desde"].contains(words[0]),
           let split = words.firstIndex(where: { ["y", "and", "to", "a", "hasta", "until"].contains($0) }), split > 1,
           let a = moment(Array(words[1..<split])), let b = moment(Array(words[(split + 1)...])) {
            return .span(daysBetween(a, b))
        }
        // "días hasta X", "days until X", "cuánto falta para X": a date without a year is the next one.
        if let i = words.firstIndex(where: { ["hasta", "until", "till", "para"].contains($0) }), i + 1 < words.count,
           let target = moment(Array(words[(i + 1)...]), next: true) {
            return .days(daysBetween(now, target))
        }
        return moment(words).map(Answer.date)
    }

    /// A base moment and any "+ 3 días - 2 h" after it.
    func moment(_ words: [String], next: Bool = false) -> Date? {
        var rest = words[...]
        guard var date = base(&rest, next: next) else { return nil }
        while let op = rest.first, op == "+" || op == "-" || op.hasPrefix("+") || op.hasPrefix("-") {
            rest.removeFirst()
            var amountText = String(op.dropFirst())
            if amountText.isEmpty { amountText = rest.popFirst() ?? "" } // "+ 45 días"
            let unitText: String
            if let split = amountText.firstIndex(where: \.isLetter) { // "+3d", "+45días"
                unitText = String(amountText[split...]); amountText = String(amountText[..<split])
            } else {
                unitText = rest.popFirst() ?? ""
            }
            guard let amount = Int(amountText), let unit = Self.component(unitText) else { return nil }
            guard let moved = calendar.date(byAdding: unit, value: op.hasPrefix("-") ? -amount : amount, to: date) else { return nil }
            date = moved
        }
        return rest.isEmpty ? date : nil
    }

    private func base(_ rest: inout ArraySlice<String>, next: Bool) -> Date? {
        guard let first = rest.popFirst() else { return nil }
        let today = calendar.startOfDay(for: now)
        var date: Date
        switch first {
        case "ahora", "now": return now
        case "hoy", "today": date = today
        case "manana", "tomorrow": date = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        case "ayer", "yesterday": date = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        default:
            // A Unix timestamp: seconds (9–11 digits) or milliseconds (12–13); longer isn't a date.
            if first.allSatisfy(\.isNumber), (9...13).contains(first.count), let value = Double(first) {
                return Date(timeIntervalSince1970: first.count >= 12 ? value / 1000 : value)
            }
            // ISO 8601 with a time, as the ISO badge copies it.
            if first.contains("t"), let iso = ISO8601DateFormatter().date(from: first.uppercased()) { return iso }
            guard let day = day(first, next: next) else { return nil }
            date = day
        }
        // An optional time: "14:30".
        if let time = rest.first, let (h, m) = Self.clock(time),
           let withTime = calendar.date(bySettingHour: h, minute: m, second: 0, of: date) {
            rest.removeFirst()
            date = withTime
        }
        return date
    }

    /// "25/12", "25/12/2026", "12-25-26", "2026-12-25".
    func day(_ text: String, next: Bool = false) -> Date? {
        let parts = text.split(whereSeparator: { "/-.".contains($0) }).map { Int($0) }
        guard (2...3).contains(parts.count), parts.allSatisfy({ $0 != nil }) else { return nil }
        let n = parts.map { $0! }
        var components = DateComponents()
        if n[0] > 31 { // ISO: year first
            guard n.count == 3 else { return nil }
            (components.year, components.month, components.day) = (n[0], n[1], n[2])
        } else {
            (components.day, components.month) = dayFirst ? (n[0], n[1]) : (n[1], n[0])
            let thisYear = calendar.component(.year, from: now)
            let year = n.count == 3 ? n[2] : thisYear
            // "85" is 1985, "30" is 2030: two digits mean the closest century, up to ten years ahead.
            components.year = year < 100 ? (2000 + year > thisYear + 10 ? 1900 + year : 2000 + year) : year
            if n.count == 2, next, let date = calendar.date(from: components), date < calendar.startOfDay(for: now) {
                components.year = thisYear + 1 // "hasta 1/1" in December: next January
            }
        }
        guard let date = calendar.date(from: components),
              calendar.component(.day, from: date) == components.day,
              calendar.component(.month, from: date) == components.month else { return nil } // no 31/2, no month 13
        return date
    }

    static func clock(_ text: String) -> (Int, Int)? {
        let parts = text.split(separator: ":").map { Int($0) }
        guard parts.count == 2, let h = parts[0], let m = parts[1], (0..<24).contains(h), (0..<60).contains(m) else { return nil }
        return (h, m)
    }

    static func component(_ word: String) -> Calendar.Component? {
        switch word {
        case "d", "dia", "dias", "day", "days": .day
        case "sem", "semana", "semanas", "w", "wk", "week", "weeks": .weekOfYear
        case "mes", "meses", "month", "months": .month
        case "ano", "anos", "yr", "year", "years": .year
        case "h", "hora", "horas", "hour", "hours": .hour
        case "min", "minuto", "minutos", "minute", "minutes": .minute
        default: nil
        }
    }

    public func daysBetween(_ a: Date, _ b: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: a), to: calendar.startOfDay(for: b)).day ?? 0
    }
}
