import Foundation

/// An event written in one phrase, in Spanish or English: "Reunión mañana 3 pm", "Lunch with Ana friday 1-2:30pm".
/// What it understood is always shown before anything is created.
public struct QuickEvent: Equatable, Sendable {
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool

    /// `day`: the one it's for when the phrase names none. `dayFirst`: 5/1 is January 5.
    /// nil without a title. Without a time it lasts all day.
    public init?(_ text: String, now: Date, day: Date? = nil, dayFirst: Bool = true, calendar: Calendar = .current) {
        var phrase = Phrase(text)
        phrase.spellOutHours()
        let today = calendar.startOfDay(for: now)
        var date: Date?, lastDay: Date?, time: (start: Clock, end: Clock?)?, length: TimeInterval?, moment: Date?

        // "en 2 horas", "in 30 min", "en 3 días"
        if let m = phrase.take(#"\b(?:en|dentro de|in)\s+(\d{1,3}|una?|an?|media|half an)\s*(minutos?|mins?|minutes?|horas?|hrs?|h|hours?|dias?|days?|semanas?|weeks?)\b(\s+y media)?"#),
           let n = Self.number(m[1]) {
            switch m[2].first {
            case "m": moment = now.addingTimeInterval(n * 60)
            case "h": moment = now.addingTimeInterval((n + (m[3].isEmpty ? 0 : 0.5)) * 3600)
            case "d": date = calendar.date(byAdding: .day, value: Int(n), to: today)
            default: date = calendar.date(byAdding: .day, value: Int(n) * 7, to: today)
            }
        }
        let allDay = phrase.take(#"\b(?:todo el dia|all day)\b"#) != nil
        // "por 2 horas", "for 30 min", "1 hora y media", "1 h 30 min", "2h". "18h" and "a las 8h" are hours of the day.
        if let m = phrase.take(#"(?<!\blas )(?<!\bla )(?<!\bat )(?:\b(por|durante|for)\s+)?\b(\d{1,3}(?:[.,]\d)?|una?|an?|media|half an)\s*(minutos?|mins?|minutes?|horas?|hrs?|h|hours?)\b(?:(\s+y media)|(?:\s+(?:y|and))?\s*(\d{1,2})\s*min(?:utos?|utes?|s)?\b)?"#,
                               where: { !$0[1].isEmpty || $0[3] != "h" || (Self.number($0[2]) ?? 0) <= 12 }), let n = Self.number(m[2]) {
            let seconds = m[3].hasPrefix("m") ? n * 60 : (n + (m[4].isEmpty ? 0 : 0.5)) * 3600 + (Double(m[5]) ?? 0) * 60
            if seconds > 0, seconds <= 86400 { length = seconds }
        }

        // Dates before times: the 5 of "5/1" or "5 de enero" isn't an hour.
        if date == nil { (date, lastDay) = Self.explicitDate(&phrase, today: today, dayFirst: dayFirst, calendar: calendar) }

        // Times.
        let clock = #"(\d{1,2})(?:([:.h])(\d{2}))?\s*(a\.?\s?m\b\.?|p\.?\s?m\b\.?|h\b)?(?:\s*(?:de|por|in|at) ?(?:la|the)? ?(manana|madrugada|tarde|noche|morning|afternoon|evening|night)\b)?"#
        let dayWords = "hoy|manana|today|tomorrow|" + Self.weekdays.keys.sorted().joined(separator: "|")
        // Right after a day, or after something already taken.
        let afterDay = #"(?:(?<=\b(?:"# + dayWords + #")\s)|(?<=\|\s{1,2}))"#
        // The part of the day: "mañana por la noche a las 9", "sábado noche", "tonight", "friday evening".
        // First the ones that don't hang from an hour, as in "de 9 de la mañana a 5 de la tarde".
        let parts = #"\b(?:(?:por|en|de|in|this|esta)\s+(?:la |the )?(manana|madrugada|tarde|noche|morning|afternoon|evening)|(tonight))\b"#
        var part = allDay ? nil : phrase.take(#"(?<![0-9]\s)(?<![0-9]\s?h\s)"# + parts)
            ?? phrase.take(#"(?<=\b(?:"# + dayWords + #")\s)(morning|afternoon|evening|night|tarde|noche)\b()"#)
        if !allDay {
            // "de 3 a 5 pm", "from 9 to 10:30", "3-5pm", "entre 3 y 5"; a bare "9 to 5" only right after a day.
            let to = #"\s*(\ba\b|\bhasta\b|\bto\b|\btill?\b|\buntil\b|\by\b|\band\b|-|–)\s*(las?\s+)?"#
            let range = phrase.take(#"(?:\b(de|desde|from|entre|between)\s+(?:las?\s+)?)?\b"# + clock + to + clock + #"(?![\d/])"#, where: { m in
                let between = m[1] == "entre" || m[1] == "between", first = !m[5].isEmpty || !m[6].isEmpty || m[3] == ":"
                if ["y", "and"].contains(m[7]) { return between }
                if !m[1].isEmpty || first { return true }
                return m[8].isEmpty && (!m[11].isEmpty || !m[12].isEmpty || m[10] == ":") // "cena para 4 a las 9" isn't one
            }) ?? phrase.take(afterDay + "()" + clock + to + clock + #"(?![\d/])"#, where: { !["y", "and"].contains($0[7]) && $0[8].isEmpty })
            if let m = range, var from = Clock(m[2], m[4], m[5], m[6]), let to = Clock(m[9], m[11], m[12], m[13]) {
                if from.guessed, !to.guessed { // "11 a 1 pm", "10 a 2 am": the closest hour before it
                    from.hour %= 12
                    if from.minutes + 720 < to.minutes || from.minutes >= to.minutes { from.hour += 12 }
                    from.guessed = false
                }
                time = (from, to)
            } else if let m = phrase.take(#"(?:\b(?:(?:a|sobre|para|desde|hacia) las?|at|around)\s+|@\s*)"# + clock) ?? phrase.take(#"(?<![\d/.,:$€-])\b"# + clock + #"(?![\d/])"#, where: { m in
                !m[4].isEmpty || !m[5].isEmpty || m[2] == ":" || m[2] == "h"
            }), let at = Clock(m[1], m[3], m[4], m[5]) {
                time = (at, nil)
            } else if phrase.take(#"\b(?:al? )?(?:mediodia|noon|midday)\b"#) != nil { time = (Clock(12), nil)
            } else if phrase.take(#"\b(?:a |at )?(?:la )?(?:medianoche|midnight)\b"#) != nil { time = (Clock(24), nil) }

            if part == nil, time == nil || time?.start.guessed == true { part = phrase.take(parts) }
            // "Cena a las 8" is in the evening.
            if part == nil, time?.start.guessed == true, phrase.has(#"\b(?:cena|cenar|dinner)\b"#) { part = ["", "night", ""] }
            if let m = part {
                let part = m[1].isEmpty ? "night" : m[1]
                if m[0].hasPrefix("esta") || m[0].hasPrefix("this") || m[0] == "tonight", date == nil { date = today }
                if let at = time {
                    if at.start.guessed { time = (at.start.moved(to: part), at.end) }
                } else {
                    time = (Clock(["manana": 9, "morning": 9, "madrugada": 5, "tarde": 15, "afternoon": 15][part] ?? 20), nil)
                }
            }
        }

        if date == nil { (date, lastDay) = Self.namedDays(&phrase, today: today, calendar: calendar) }
        if date == nil { date = Self.namedDay(&phrase, today: today, calendar: calendar) } else { phrase.dropWeekday(Self.weekdays) }

        guard let title = phrase.title else { return nil }
        self.title = title
        if let moment, time == nil, !allDay {
            // To the minute; "in 2 hours" isn't about seconds.
            start = calendar.dateInterval(of: .minute, for: moment)?.start ?? moment
            end = start.addingTimeInterval(length ?? 3600)
            isAllDay = false
            return
        }
        let base = calendar.startOfDay(for: date ?? day ?? now)
        guard let time else {
            start = base
            if let length { // "yoga 1 h" with no hour: it can't be placed, so it starts at the next full hour
                let hour = (calendar.component(.hour, from: now) + 1) % 24
                let next = calendar.date(bySettingHour: base == today ? hour : 9, minute: 0, second: 0, of: base) ?? base
                start = next > now || base != today ? next : calendar.date(byAdding: .day, value: 1, to: next) ?? next
                end = start.addingTimeInterval(length)
                isAllDay = false
            } else {
                end = calendar.date(byAdding: .day, value: 1, to: max(lastDay ?? base, base)) ?? base.addingTimeInterval(86400)
                isAllDay = true
            }
            return
        }
        var at = time.start, first = base
        if date == nil, base == today, at.on(base, calendar) <= now {
            // Already gone and no day named: tonight's 8 if you just wrote 8, or tomorrow.
            if at.guessed, at.hour < 12, Clock(at.hour + 12, at.minute).on(base, calendar) > now { at.hour += 12 } else {
                first = calendar.date(byAdding: .day, value: 1, to: base) ?? base
            }
        }
        start = at.on(first, calendar)
        if var to = time.end {
            if to.guessed { // the first time it's that hour after the start
                to.hour %= 12
                while to.minutes <= at.minutes { to.hour += 12 }
            } else if to.minutes <= at.minutes { to.hour += 24 } // past midnight
            end = to.on(first, calendar)
        } else { end = start.addingTimeInterval(length ?? 3600) }
        isAllDay = false
    }

    private static func number(_ word: String) -> Double? {
        switch word {
        case "un", "una", "a", "an": 1
        case "media", "half an": 0.5
        default: Double(word.replacingOccurrences(of: ",", with: "."))
        }
    }

    // MARK: Days

    private static let months = ["ene": 1, "jan": 1, "feb": 2, "mar": 3, "abr": 4, "apr": 4, "may": 5, "jun": 6, "jul": 7,
                                 "ago": 8, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dic": 12, "dec": 12]
    private static let monthNames = "enero|january|jan|ene|febrero|february|feb|marzo|march|abril|april|abr|apr|mayo|may|junio|june|jun|julio|july|jul|agosto|august|ago|aug|septiembre|setiembre|september|sept|sep|octubre|october|oct|noviembre|november|nov|diciembre|december|dic|dec"

    private static let weekdays = ["domingo": 1, "sunday": 1, "lunes": 2, "monday": 2, "martes": 3, "tuesday": 3, "miercoles": 4, "wednesday": 4,
                                   "jueves": 5, "thursday": 5, "viernes": 6, "friday": 6, "sabado": 7, "saturday": 7]
    /// Not "mar": it's the sea, too.
    private static let shortWeekdays = ["dom": 1, "sun": 1, "lun": 2, "mon": 2, "tue": 3, "tues": 3, "mie": 4, "wed": 4,
                                        "jue": 5, "thu": 5, "thur": 5, "thurs": 5, "vie": 6, "fri": 6, "sab": 7, "sat": 7]

    /// "5 de enero", "January 5th, 2027", "5/1", "2027-01-05", "el 15"; and "del 5 al 10 de enero", with its last day.
    private static func explicitDate(_ phrase: inout Phrase, today: Date, dayFirst: Bool, calendar: Calendar) -> (Date?, last: Date?) {
        /// The next time that date comes, unless it says the year. nil if there's no such day.
        func make(_ day: Int, _ month: Int, _ year: Int?) -> Date? {
            let this = calendar.component(.year, from: today)
            for year in year.map({ [$0 < 100 ? 2000 + $0 : $0] }) ?? Array(this...this + 8) { // February 29 can be 8 years away
                let parts = DateComponents(year: year, month: month, day: day)
                if let date = calendar.date(from: parts), calendar.component(.day, from: date) == day, calendar.component(.month, from: date) == month,
                   date >= today || year != this { return date }
            }
            return nil
        }
        let on = #"\b(?:(?:el|on|the|para el)\s+)*(?:dia\s+)?"#
        var found: Date?
        func keep(_ date: Date?) -> Bool { found = date; return date != nil }
        func month(_ name: String) -> Int { months[String(name.prefix(3))] ?? 9 } // "setiembre"

        // Several days.
        var last: Date?
        /// The last day is the first one with that number after the start, unless it says its month.
        func keep(from first: Date?, to day: Int, _ lastMonth: Int? = nil) -> Bool {
            guard let first, let end = (0...12).lazy.compactMap({ ahead -> Date? in
                guard let start = calendar.dateInterval(of: .month, for: first)?.start, let page = calendar.date(byAdding: .month, value: ahead, to: start) else { return nil }
                let c = calendar.dateComponents([.year, .month], from: page)
                guard lastMonth == nil || c.month == lastMonth else { return nil }
                return make(day, c.month!, c.year!)
            }).first(where: { $0 > first }) else { return false }
            (found, last) = (first, end)
            return true
        }
        let through = #"\s*(?:\bal?\b|\bhasta(?: el)?\b|\bto\b|-|–)\s*"#
        if phrase.take(#"\b(?:del?\s+|from\s+)?(\d{1,2})(?:\s+(?:de\s+)?("# + monthNames + #"))?"# + through + #"(\d{1,2})\s+(?:de\s+|of\s+)?("# + monthNames + #")\b(?:,?\s+(?:de |del )?(\d{4})\b)?"#, where: {
            let first = Int($0[1])!, last = Int($0[3])!, end = month($0[4]), year = Int($0[5])
            // "del 28 al 3 de enero" starts in December.
            let start = !$0[2].isEmpty ? month($0[2]) : first > last ? (end + 10) % 12 + 1 : end
            return keep(from: make(first, start, year.map { start > end ? $0 - 1 : $0 }), to: last, end)
        }) != nil || phrase.take(#"(?<![0-9]\s)(?<![0-9]\sde\s)\b(?:from\s+)?("# + monthNames + #")\.?\s+(\d{1,2})(?:st|nd|rd|th)?"# + through + "(?:(" + monthNames + #")\s+)?(\d{1,2})(?:st|nd|rd|th)?\b(?![:.]\d|\s*[ap]\.?m)(?:,?\s+(\d{4})\b)?"#, where: {
            keep(from: make(Int($0[2])!, month($0[1]), Int($0[5])), to: Int($0[4])!, month($0[3].isEmpty ? $0[1] : $0[3]))
        }) != nil || phrase.take(#"\b(?:del?\s+|from\s+)?(\d{1,2})/(\d{1,2})"# + through + #"(\d{1,2})/(\d{1,2})\b(?!/)"#, where: { m in
            let n = m.dropFirst().map { Int($0)! }
            return dayFirst ? keep(from: make(n[0], n[1], nil), to: n[2], n[3]) : keep(from: make(n[1], n[0], nil), to: n[3], n[2])
        }) != nil || phrase.take(#"\bdel\s+(\d{1,2})\s+al\s+(\d{1,2})\b"#, where: { m in
            keep(from: next(Int(m[1])!), to: Int(m[2])!)
        }) != nil { return (found, last) }

        /// The next 15th there is.
        func next(_ day: Int) -> Date? {
            (0...12).lazy.compactMap { ahead -> Date? in
                guard let month = calendar.date(byAdding: .month, value: ahead, to: today) else { return nil }
                let c = calendar.dateComponents([.year, .month], from: month)
                return make(day, c.month!, c.year!)
            }.first { $0 >= today }
        }
        _ = phrase.take(#"\b(\d{4})-(\d{1,2})-(\d{1,2})\b"#, where: { keep(make(Int($0[3])!, Int($0[2])!, Int($0[1])!)) })
            ?? phrase.take(on + #"(\d{1,2})(?:st|nd|rd|th)?(?:\s+(?:de|of))?\s+("# + monthNames + #")\b\.?(?:,?\s+(?:de |del )?(\d{4})\b)?"#, where: {
                keep(make(Int($0[1])!, month($0[2]), Int($0[3])))
            })
            ?? phrase.take(on + "(" + monthNames + #")\.?\s+(\d{1,2})(?:st|nd|rd|th)?\b(?![:.]\d|\s*[ap]\.?m)(?:,?\s+(\d{4})\b)?"#, where: {
                keep(make(Int($0[2])!, month($0[1]), Int($0[3])))
            })
            ?? phrase.take(on + #"(\d{1,2})/(\d{1,2})(?:/(\d{4}|\d{2}))?\b"#, where: { m in
                let a = Int(m[1])!, b = Int(m[2])!
                return keep(make(dayFirst ? a : b, dayFirst ? b : a, Int(m[3])))
            })
            ?? phrase.take(#"\b(?:el(?:\s+dia)?|on the)\s+(\d{1,2})(?:st|nd|rd|th)?\b(?![:.]\d|\s*[ap]\.?m)"#, where: { keep(next(Int($0[1])!)) })
        return (found, nil)
    }

    /// "del viernes al domingo", "friday to sunday".
    private static func namedDays(_ phrase: inout Phrase, today: Date, calendar: Calendar) -> (Date?, last: Date?) {
        let names = weekdays.merging(shortWeekdays) { a, _ in a }, day = "(" + names.keys.sorted { $0.count > $1.count }.joined(separator: "|") + ")"
        guard let m = phrase.take(#"\b(?:(?:del?|from|el)\s+)*"# + day + #"\s*(?:\bal?\b|\bhasta(?: el)?\b|\bto\b|-|–)\s*"# + day + #"\b"#),
              let first = names[m[1]], let last = names[m[2]] else { return (nil, nil) }
        let ahead = (first - calendar.component(.weekday, from: today) + 6) % 7 + 1
        return (calendar.date(byAdding: .day, value: ahead, to: today), calendar.date(byAdding: .day, value: ahead + (last - first + 7) % 7, to: today))
    }

    /// "hoy", "mañana", "pasado mañana", "el viernes", "next monday".
    private static func namedDay(_ phrase: inout Phrase, today: Date, calendar: Calendar) -> Date? {
        func plus(_ days: Int) -> Date? { calendar.date(byAdding: .day, value: days, to: today) }
        if phrase.take(#"\b(?:pasado manana|(?:the )?day after tomorrow)\b"#) != nil { return plus(2) }
        if phrase.take(#"\b(?:manana|tomorrow)\b"#) != nil { return plus(1) }
        if phrase.take(#"\b(?:hoy|today)\b"#) != nil { return today }
        let nextWeek = phrase.take(#"\b(?:de )?(?:la (?:proxima semana|semana que viene|semana proxima)|next week)\b"#) != nil
        let lead = #"\b(?:(?:el|este|proximo|on|this|next|para el)\s+)*("#
        // Short ones only where a day goes: at the end or beside an hour or date already taken.
        guard let m = phrase.take(lead + weekdays.keys.sorted().joined(separator: "|") + #")\b(?:\s+(?:que viene|proximo))?"#)
                ?? phrase.take(#"(?<!\bthe )"# + lead + shortWeekdays.keys.sorted().joined(separator: "|") + #")\b\.?(?=[\s,]*(?:\||$))"#),
              let weekday = weekdays[m[1]] ?? shortWeekdays[m[1]] else { return nextWeek ? plus(7) : nil }
        let ahead = (weekday - calendar.component(.weekday, from: today) + 7) % 7
        if nextWeek { // that day of the week starting next monday
            let monday = (9 - calendar.component(.weekday, from: today)) % 7
            return plus((monday == 0 ? 7 : monday) + (weekday + 5) % 7)
        }
        return plus(ahead == 0 ? 7 : ahead) // written on a friday, "friday" is the next one
    }

    // MARK: Hours

    private struct Clock {
        var hour: Int, minute: Int
        /// Morning or afternoon wasn't said: 1–7 is taken as the afternoon.
        var guessed = false
        var minutes: Int { hour * 60 + minute }

        init(_ hour: Int, _ minute: Int = 0) { self.hour = hour; self.minute = minute }

        /// nil if there's no such time (25:00, 13 pm).
        init?(_ hour: String, _ minute: String, _ half: String, _ part: String) {
            guard var h = Int(hour), h < 24, let m = minute.isEmpty ? 0 : Int(minute), m < 60 else { return nil }
            let pm = half.hasPrefix("p") || ["tarde", "noche", "afternoon", "evening", "night"].contains(part)
            let am = half.hasPrefix("a") || ["manana", "madrugada", "morning"].contains(part)
            if !part.isEmpty, half.isEmpty || half == "h" {
                h = Self.hour(h, in: part)
            } else if pm || am {
                guard h <= 12 || !half.hasPrefix("a") else { return nil }
                if h == 12 { h = pm ? 12 : 0 } else if pm, h < 12 { h += 12 }
            } else if h > 0, h <= 12, half != "h", !hour.hasPrefix("0") {
                guessed = true
                if h < 8 { h += 12 }
            }
            self.hour = h; self.minute = m
        }

        /// "3 de la tarde", "12 de la noche" (the midnight that ends the day), "2 de la noche".
        private static func hour(_ h: Int, in part: String) -> Int {
            guard h <= 12 else { return h }
            switch part {
            case "manana", "madrugada", "morning": return h == 12 && part != "manana" ? 0 : h // "12 de la mañana" is noon in Spain
            case "noche", "night": return h == 12 ? 24 : h < 5 ? h : h + 12
            default: return h % 12 + 12
            }
        }

        /// The same hour, once the part of the day is known.
        func moved(to part: String) -> Clock { Clock(Self.hour((hour - 1) % 12 + 1, in: part), minute) }

        /// Past 24, it's the next day.
        func on(_ day: Date, _ calendar: Calendar) -> Date {
            let day = hour < 24 ? day : calendar.date(byAdding: .day, value: hour / 24, to: day) ?? day, hour = hour % 24
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day.addingTimeInterval(Double(minutes * 60))
        }
    }

    /// The text as written beside a lowercase copy with no accents, where words are looked for. What's understood
    /// is taken out of both; what's left is the title.
    private struct Phrase {
        private var original: String
        private var folded: String

        /// \d also takes digits of other scripts, which Int doesn't read.
        private static func latin(_ pattern: String) -> String { pattern.replacingOccurrences(of: #"\d"#, with: "[0-9]") }

        init(_ text: String) {
            original = text.precomposedStringWithCanonicalMapping
            // Letter by letter, so both keep the same length.
            folded = original.map { c -> String in
                let plain = String(c).folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US"))
                if c.isWhitespace, c.utf16.count == 1 { return " " }
                return plain.utf16.count == c.utf16.count ? plain : String(c)
            }.joined()
        }

        /// The first match that `accept` takes, with its groups ("" when missing), removed from the phrase.
        mutating func take(_ pattern: String, where accept: ([String]) -> Bool = { _ in true }) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: Self.latin(pattern)) else { return nil }
            let text = folded as NSString
            for match in regex.matches(in: folded, range: NSRange(location: 0, length: text.length)) {
                let groups = (0..<match.numberOfRanges).map { match.range(at: $0).location == NSNotFound ? "" : text.substring(with: match.range(at: $0)) }
                guard accept(groups) else { continue }
                folded = text.replacingCharacters(in: match.range, with: " | ")
                original = (original as NSString).replacingCharacters(in: match.range, with: " | ")
                return groups
            }
            return nil
        }

        func has(_ pattern: String) -> Bool { folded.range(of: pattern, options: .regularExpression) != nil }

        private mutating func rewrite(_ pattern: String, _ text: ([String]) -> String?) {
            guard let regex = try? NSRegularExpression(pattern: Self.latin(pattern)) else { return }
            for match in regex.matches(in: folded, range: NSRange(location: 0, length: folded.utf16.count)).reversed() {
                let whole = folded as NSString
                let groups = (0..<match.numberOfRanges).map { match.range(at: $0).location == NSNotFound ? "" : whole.substring(with: match.range(at: $0)) }
                guard let new = text(groups) else { continue }
                folded = whole.replacingCharacters(in: match.range, with: new)
                original = (original as NSString).replacingCharacters(in: match.range, with: new)
            }
        }

        /// "a las cinco y media", "half past 3", "a las 3 menos cuarto": in figures, for the rest to read.
        mutating func spellOutHours() {
            let words = ["una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8, "nueve": 9, "diez": 10, "once": 11, "doce": 12,
                         "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12]
            rewrite(#"\b(las?|at|past|quarter to)\s+("# + words.keys.sorted().joined(separator: "|") + #")\b"#) { m in words[m[2]].map { "\(m[1]) \($0)" } }
            rewrite(#"\b(\d{1,2})\s+(y media|y cuarto|menos cuarto)\b(?!\s*(?:h|kilo|docena))"#) { m in
                guard let h = Int(m[1]), h > 0, h < 24 else { return nil }
                return m[2] == "y media" ? "\(h):30" : m[2] == "y cuarto" ? "\(h):15" : "\(h == 1 ? 12 : h - 1):45"
            }
            rewrite(#"\b(?:at\s+)?(?:a\s+)?(half past|quarter past|quarter to)\s+(\d{1,2})\b"#) { m in
                guard let h = Int(m[2]), h > 0, h < 24 else { return nil }
                return "at " + (m[1] == "half past" ? "\(h):30" : m[1] == "quarter past" ? "\(h):15" : "\(h == 1 ? 12 : h - 1):45")
            }
        }

        /// "martes 5 de enero": the date already says which.
        mutating func dropWeekday(_ names: [String: Int]) {
            let day = "(?:" + names.keys.sorted().joined(separator: "|") + ")"
            _ = take(#"\b(?:(?:el|on|this|este)\s+)*"# + day + #"\b(?=[\s,]*\|)"#) ?? take(#"(?<=\| {0,3},? {0,3})"# + day + #"\b"#)
        }

        /// What's left, without the little words that hung from what was taken ("el", "a las", "on").
        var title: String? {
            var text = " " + original + " "
            let loose = #"(?i)[\s,;–-]+(?:(?:el|la|las|a|al|de|del|en|para|por|on|at|in|for|from|the|y|and|entre|between|sobre|desde|hasta)[\s,;–-]+)*\|"#
            text = text.replacingOccurrences(of: loose, with: " |", options: .regularExpression)
            text = text.replacingOccurrences(of: "|", with: " ").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,;:–-.@"))
            guard let first = text.first else { return nil }
            return first.uppercased() + text.dropFirst()
        }
    }
}

extension Agenda {
    /// The weeks a month's page shows, whole: from the first day of the week of its 1st to the end of its last week.
    public static func weeks(of month: Date, calendar: Calendar = .current) -> [[Date]] {
        guard let span = calendar.dateInterval(of: .month, for: month),
              var day = calendar.dateInterval(of: .weekOfMonth, for: span.start)?.start else { return [] }
        var weeks: [[Date]] = []
        while day < span.end {
            weeks.append((0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: day) }.map(calendar.startOfDay))
            guard let next = calendar.date(byAdding: .day, value: 7, to: day) else { break }
            day = next
        }
        return weeks
    }

    /// What's on each of those days: all-day events first, then by hour. One that lasts several is in all of them.
    public static func events(_ events: [AgendaEvent], on days: [Date], calendar: Calendar = .current) -> [Date: [AgendaEvent]] {
        let sorted = events.sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) }
        return days.reduce(into: [:]) { found, day in
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return }
            let here = sorted.filter { $0.start < next && ($0.end > day || $0.start >= day) }
            if !here.isEmpty { found[day] = here }
        }
    }
}
