import Foundation

/// A calendar event, free of EventKit so the rules below can be tested.
public struct AgendaEvent: Equatable, Sendable, Identifiable {
    /// Unique per occurrence (a daily meeting repeats its calendar item id).
    public var id: String
    /// Calendar's own item id, for opening the event there.
    public var itemID: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var location: String?
    public var meetingURL: URL?
    /// Calendar color as RGB 0…1.
    public var color: [Double]
    /// The calendar it's in.
    public var calendarID: String
    public var calendarName: String?

    public init(id: String, itemID: String? = nil, title: String, start: Date, end: Date, isAllDay: Bool = false, location: String? = nil,
                meetingURL: URL? = nil, color: [Double] = [1, 0.27, 0.23], calendarID: String = "", calendarName: String? = nil) {
        self.id = id; self.itemID = itemID ?? id; self.title = title; self.start = start; self.end = end; self.isAllDay = isAllDay
        self.location = location; self.meetingURL = meetingURL; self.color = color
        self.calendarID = calendarID; self.calendarName = calendarName
    }
}

public enum Agenda {
    /// How early the island announces an event, like a Live Activity.
    public static let lead: TimeInterval = 5 * 60

    /// Events not over yet, day by day; within a day all-day ones first, then by start time.
    public static func upcoming(_ events: [AgendaEvent], now: Date, limit: Int, calendar: Calendar = .current) -> [AgendaEvent] {
        func key(_ e: AgendaEvent) -> (Date, Int, Date) {
            (calendar.startOfDay(for: max(e.start, now)), e.isAllDay ? 0 : 1, e.start)
        }
        return Array(events.filter { $0.end > now }.sorted { key($0) < key($1) }.prefix(limit))
    }

    /// `upcoming`, split into today and tomorrow. One already under way counts as today's; an all-day one is in each day it lasts.
    public static func byDay(_ events: [AgendaEvent], now: Date, calendar: Calendar = .current) -> [(day: Date, events: [AgendaEvent])] {
        let today = calendar.startOfDay(for: now), sorted = upcoming(events, now: now, limit: .max, calendar: calendar)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today), let after = calendar.date(byAdding: .day, value: 2, to: today) else { return [] }
        let next = sorted.filter { $0.start < after && ($0.start >= tomorrow || $0.isAllDay && $0.end > tomorrow) }
        return [(day: today, events: sorted.filter { $0.start < tomorrow }), (day: tomorrow, events: next)].filter { !$0.events.isEmpty }
    }

    /// The ones that fit: with too many, all-day events give way so a meeting isn't left out.
    public static func fitting(_ events: [AgendaEvent], limit: Int) -> [AgendaEvent] {
        guard events.count > limit else { return events }
        let allDay = events.filter(\.isAllDay), timed = events.filter { !$0.isAllDay }
        let kept = timed.prefix(limit - min(allDay.count, 2))
        return Array(allDay.prefix(limit - kept.count)) + kept
    }

    /// The timed event starting within `lead`, if any (all-day events are never "about to start").
    public static func soon(_ events: [AgendaEvent], now: Date, lead: TimeInterval = lead) -> AgendaEvent? {
        startingSoon(events, now: now, lead: lead).first
    }

    /// Every timed event starting within `lead`, soonest first.
    public static func startingSoon(_ events: [AgendaEvent], now: Date, lead: TimeInterval = lead) -> [AgendaEvent] {
        events.filter { !$0.isAllDay && $0.start > now && $0.start.timeIntervalSince(now) <= lead }
            .sorted { $0.start < $1.start }
    }

    /// Next moment the answer of `upcoming`/`soon` can change, so the app can sleep until then.
    public static func nextChange(_ events: [AgendaEvent], now: Date, lead: TimeInterval = lead) -> Date? {
        events.flatMap { [$0.start.addingTimeInterval(-lead), $0.start, $0.end] }.filter { $0 > now }.min()
    }

    /// Google Calendar on the day of an event.
    public static func googleDay(of date: Date, calendar: Calendar = .current) -> URL {
        var gregorian = Calendar(identifier: .gregorian) // whatever calendar the Mac shows
        gregorian.timeZone = calendar.timeZone
        let day = gregorian.dateComponents([.year, .month, .day], from: date)
        return URL(string: "https://calendar.google.com/calendar/r/day/\(day.year!)/\(day.month!)/\(day.day!)")!
    }

    /// First video-call link found in the event's URL, location or notes. The host must *be* a call
    /// service (or its subdomain), and punctuation around the link in prose is left out.
    public static func meetingURL(in texts: [String?]) -> URL? {
        let pattern = #"https://([\w-]+\.)*(zoom\.us|meet\.google\.com|teams\.microsoft\.com|teams\.live\.com|webex\.com|facetime\.apple\.com)(?=[/?#\s]|$)[^\s<>"]*"#
        for text in texts.compactMap({ $0 }) {
            guard let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { continue }
            let link = String(text[range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?)]}'"))
            if let url = URL(string: link) { return url }
        }
        return nil
    }
}

/// A reminder (to-do), free of EventKit.
public struct AgendaReminder: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var due: Date?
    /// The due date has a time of day, not just a day.
    public var hasTime: Bool
    public var color: [Double]

    public init(id: String, title: String, due: Date?, hasTime: Bool = false, color: [Double] = [1, 0.6, 0.1]) {
        self.id = id; self.title = title; self.due = due; self.hasTime = hasTime; self.color = color
    }
}

extension Agenda {
    /// Like Reminders' "Hoy" list: due today or overdue, oldest first; undated ones stay out.
    public static func dueToday(_ reminders: [AgendaReminder], now: Date, calendar: Calendar = .current) -> [AgendaReminder] {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return [] }
        return reminders.filter { ($0.due ?? .distantFuture) < tomorrow }.sorted { $0.due! < $1.due! }
    }
}
