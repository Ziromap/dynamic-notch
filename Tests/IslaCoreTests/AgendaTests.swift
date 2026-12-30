import Foundation
import Testing
@testable import IslaCore

private let now = Date(timeIntervalSince1970: 1_000_000)
private func event(_ id: String, in minutes: Double, for length: Double = 30, allDay: Bool = false) -> AgendaEvent {
    let start = now.addingTimeInterval(minutes * 60)
    return AgendaEvent(id: id, title: id, start: start, end: start.addingTimeInterval(length * 60), isAllDay: allDay)
}

private let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = .gmt; return c }() // now = 13:46 UTC

@Test func upcomingSkipsEndedAndPutsAllDayFirst() {
    let events = [event("later", in: 90), event("over", in: -60), event("now", in: -10), event("day", in: -300, for: 1440, allDay: true)]
    #expect(Agenda.upcoming(events, now: now, limit: 3, calendar: utc).map(\.id) == ["day", "now", "later"])
}

@Test func tomorrowsAllDayEventsComeAfterToday() {
    let events = [event("vacaciones", in: 11 * 60, for: 1440, allDay: true), event("reunion", in: 60)]
    #expect(Agenda.upcoming(events, now: now, limit: 4, calendar: utc).map(\.id) == ["reunion", "vacaciones"])
}

@Test func soonOnlyWithinFiveMinutesBeforeStart() {
    #expect(Agenda.soon([event("a", in: 4)], now: now)?.id == "a")
    #expect(Agenda.soon([event("a", in: 6)], now: now) == nil)
    #expect(Agenda.soon([event("a", in: -1)], now: now) == nil) // already started
    #expect(Agenda.soon([event("d", in: 2, allDay: true)], now: now) == nil)
}

@Test func nextChangeIsTheNearestBoundary() {
    let e = event("a", in: 20)
    #expect(Agenda.nextChange([e], now: now) == e.start.addingTimeInterval(-300))
    #expect(Agenda.nextChange([], now: now) == nil)
}

@Test func findsVideoCallLinks() {
    #expect(Agenda.meetingURL(in: [nil, "Sala 3", "Notas: https://us02web.zoom.us/j/123?pwd=x gracias"])?.host == "us02web.zoom.us")
    #expect(Agenda.meetingURL(in: ["https://meet.google.com/abc-defg-hij"])?.absoluteString == "https://meet.google.com/abc-defg-hij")
    #expect(Agenda.meetingURL(in: ["https://example.com/zoom.us"]) == nil)
    #expect(Agenda.meetingURL(in: ["https://zoom.us.evil.com/x", "https://notzoom.us/j/1"]) == nil)
    #expect(Agenda.meetingURL(in: ["Enlace (https://meet.google.com/abc-defg-hij)."])?.absoluteString
        == "https://meet.google.com/abc-defg-hij")
    #expect(Agenda.meetingURL(in: ["HTTPS://Zoom.us/j/9"]) != nil)
}

@Test func remindersDueTodayIncludeOverdueButNotUndatedOrLater() {
    let reminders = [
        AgendaReminder(id: "later", title: "", due: now.addingTimeInterval(2 * 86400)),
        AgendaReminder(id: "undated", title: "", due: nil),
        AgendaReminder(id: "today", title: "", due: now.addingTimeInterval(3600), hasTime: true),
        AgendaReminder(id: "overdue", title: "", due: now.addingTimeInterval(-3 * 86400)),
    ]
    #expect(Agenda.dueToday(reminders, now: now, calendar: utc).map(\.id) == ["overdue", "today"])
}

@Test func everyMeetingInTheWindowIsSoon() {
    let now = Date(timeIntervalSinceReferenceDate: 0)
    let a = AgendaEvent(id: "a", title: "A", start: now.addingTimeInterval(240), end: now.addingTimeInterval(3600))
    let b = AgendaEvent(id: "b", title: "B", start: now.addingTimeInterval(240), end: now.addingTimeInterval(3600))
    let later = AgendaEvent(id: "c", title: "C", start: now.addingTimeInterval(600), end: now.addingTimeInterval(3600))
    #expect(Agenda.startingSoon([later, b, a], now: now).map(\.id).sorted() == ["a", "b"])
}

@Test func googleOpensOnTheDay() {
    var utc = Calendar(identifier: .buddhist); utc.timeZone = TimeZone(identifier: "UTC")!
    #expect(Agenda.googleDay(of: Date(timeIntervalSince1970: 1_798_588_800), calendar: utc).absoluteString
            == "https://calendar.google.com/calendar/r/day/2026/12/30")
}

@Test func splitsTheAgendaByDay() {
    let events = [event("manana", in: 20 * 60), event("festivo", in: 11 * 60, for: 1440, allDay: true), event("hoy", in: 60),
                  event("en curso", in: -20 * 60, for: 30 * 60), event("pasado", in: -60)]
    let days = Agenda.byDay(events, now: now, calendar: utc)
    #expect(days.map { $0.events.map(\.id) } == [["en curso", "hoy"], ["festivo", "manana"]])
    #expect(days.first?.day == utc.startOfDay(for: now))
    #expect(Agenda.byDay([], now: now, calendar: utc).isEmpty)
    // A conference today and tomorrow is in both; one that starts the day after, in neither.
    let long = [event("congreso", in: -300, for: 2 * 1440, allDay: true),
                AgendaEvent(id: "pasado mañana", title: "", start: utc.startOfDay(for: now).addingTimeInterval(2 * 86400), end: now.addingTimeInterval(3 * 86400), isAllDay: true)]
    #expect(Agenda.byDay(long, now: now, calendar: utc).map { $0.events.map(\.id) } == [["congreso"], ["congreso"]])
}

@Test func aFullDayStillShowsTheMeeting() {
    let birthdays = (1...7).map { event("dia\($0)", in: -300, for: 1440, allDay: true) }
    let shown = Agenda.fitting(birthdays + [event("reunion", in: 2)], limit: 6)
    #expect(shown.count == 6 && shown.last?.id == "reunion")
    #expect(Agenda.fitting(birthdays, limit: 6).count == 6)
    #expect(Agenda.fitting((1...9).map { event("\($0)", in: Double($0)) }, limit: 6).map(\.id) == ["1", "2", "3", "4", "5", "6"])
}
