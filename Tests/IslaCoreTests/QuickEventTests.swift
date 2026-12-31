import Foundation
import Testing
@testable import IslaCore

private let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = .gmt; c.firstWeekday = 2; return c }()
private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    utc.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}
private let now = date(2026, 12, 30, 10, 20) // Wednesday

/// "title | start | end", dates as "12-31 15:00"; "all" for an all-day one.
private func read(_ text: String, day: Date? = nil, dayFirst: Bool = true) -> String? {
    guard let e = QuickEvent(text, now: now, day: day, dayFirst: dayFirst, calendar: utc) else { return nil }
    func f(_ d: Date) -> String {
        let c = utc.dateComponents([.month, .day, .hour, .minute], from: d)
        return String(format: "%02d-%02d", c.month!, c.day!) + (e.isAllDay ? "" : String(format: " %02d:%02d", c.hour!, c.minute!))
    }
    return e.isAllDay ? "\(e.title) | \(f(e.start)) | all" : "\(e.title) | \(f(e.start)) | \(f(e.end))"
}

@Suite struct QuickEventTests {
    @Test(arguments: [
        ("Reunión mañana 3 pm", "Reunión | 12-31 15:00 | 12-31 16:00"),
        ("reunión con Ana mañana a las 3", "Reunión con Ana | 12-31 15:00 | 12-31 16:00"),
        ("Dentista el viernes a las 9:30", "Dentista | 01-01 09:30 | 01-01 10:30"),
        ("Gimnasio mañana a las 7 de la mañana", "Gimnasio | 12-31 07:00 | 12-31 08:00"),
        ("Cena mañana a las 8 de la noche", "Cena | 12-31 20:00 | 12-31 21:00"),
        ("Taller de 9 a 11 el lunes", "Taller | 01-04 09:00 | 01-04 11:00"),
        ("Taller lunes de 11 a 1 pm", "Taller | 01-04 11:00 | 01-04 13:00"),
        ("Cumpleaños de Luis 5 de enero", "Cumpleaños de Luis | 01-05 | all"),
        ("Pago 15/1", "Pago | 01-15 | all"),
        ("Pagar la tarjeta el 15", "Pagar la tarjeta | 01-15 | all"),
        ("Yoga pasado mañana 18:00 por 2 horas", "Yoga | 01-01 18:00 | 01-01 20:00"),
        ("Yoga mañana 6 p. m. 1 hora y media", "Yoga | 12-31 18:00 | 12-31 19:30"),
        ("Llamar a mamá en 2 horas", "Llamar a mamá | 12-30 12:20 | 12-30 13:20"),
        ("Comprar 3 manzanas mañana", "Comprar 3 manzanas | 12-31 | all"),
        ("Almuerzo mañana al mediodía", "Almuerzo | 12-31 12:00 | 12-31 13:00"),
        ("Estudiar mañana por la tarde", "Estudiar | 12-31 15:00 | 12-31 16:00"),
        ("Fiesta esta noche", "Fiesta | 12-30 20:00 | 12-30 21:00"),
        ("Vacaciones mañana todo el día", "Vacaciones | 12-31 | all"),
        ("Fiesta hoy de 10 pm a 2 am", "Fiesta | 12-30 22:00 | 12-31 02:00"),
        ("Revisión en 3 días", "Revisión | 01-02 | all"),
    ])
    func spanish(_ text: String, _ expected: String) { #expect(read(text) == expected) }

    @Test(arguments: [
        ("Meeting tomorrow 3pm", "Meeting | 12-31 15:00 | 12-31 16:00"),
        ("Lunch with Ana friday 1-2:30pm", "Lunch with Ana | 01-01 13:00 | 01-01 14:30"),
        ("Call from 9 to 10:30 on monday", "Call | 01-04 09:00 | 01-04 10:30"),
        ("Dentist on January 5th at 4", "Dentist | 01-05 16:00 | 01-05 17:00"),
        ("Standup tomorrow at 9am for 15 min", "Standup | 12-31 09:00 | 12-31 09:15"),
        ("Dinner tonight", "Dinner | 12-30 20:00 | 12-30 21:00"),
        ("Trip 2027-02-03", "Trip | 02-03 | all"),
        ("Break in 30 min", "Break | 12-30 10:50 | 12-30 11:50"),
        ("Launch day after tomorrow at noon", "Launch | 01-01 12:00 | 01-01 13:00"),
    ])
    func english(_ text: String, _ expected: String) { #expect(read(text) == expected) }

    @Test(arguments: [
        ("Fiesta mañana 22:00 a 2:00", "Fiesta | 12-31 22:00 | 01-01 02:00"),
        ("Guardia mañana de 10 pm a 6", "Guardia | 12-31 22:00 | 01-01 06:00"),
        ("Turno mañana 23:00-7:00", "Turno | 12-31 23:00 | 01-01 07:00"),
        ("Fiesta mañana de 10 a 2 am", "Fiesta | 12-31 22:00 | 01-01 02:00"),
        ("Correr mañana por la mañana a las 7", "Correr | 12-31 07:00 | 12-31 08:00"),
        ("Cena mañana por la noche a las 9", "Cena | 12-31 21:00 | 12-31 22:00"),
        ("Gym tomorrow morning at 7", "Gym | 12-31 07:00 | 12-31 08:00"),
        ("Drinks friday night at 10", "Drinks | 01-01 22:00 | 01-01 23:00"),
        ("Dinner tomorrow night", "Dinner | 12-31 20:00 | 12-31 21:00"),
        ("Party saturday night", "Party | 01-02 20:00 | 01-02 21:00"),
        ("Cena para 4 a las 9 pm", "Cena para 4 | 12-30 21:00 | 12-30 22:00"),
        ("Reserva para 2 mañana a las 8:30", "Reserva para 2 | 12-31 08:30 | 12-31 09:30"),
        ("Reunión mañana a las 3 y media", "Reunión | 12-31 15:30 | 12-31 16:30"),
        ("Reunión mañana a las cinco", "Reunión | 12-31 17:00 | 12-31 18:00"),
        ("Reunión mañana a las 4 menos cuarto", "Reunión | 12-31 15:45 | 12-31 16:45"),
        ("Call tomorrow half past 3", "Call | 12-31 15:30 | 12-31 16:30"),
        ("Dentist Tuesday, January 5th at 10am", "Dentist | 01-05 10:00 | 01-05 11:00"),
        ("Boda sábado 16 de enero", "Boda | 01-16 | all"),
        ("Lunch fri 1pm", "Lunch | 01-01 13:00 | 01-01 14:00"),
        ("Paseo al mar mañana", "Paseo al mar | 12-31 | all"),
        ("Meeting tomorrow @ 3", "Meeting | 12-31 15:00 | 12-31 16:00"),
        ("Work tomorrow 9 to 5", "Work | 12-31 09:00 | 12-31 17:00"),
        ("Lunch tomorrow 12-1", "Lunch | 12-31 12:00 | 12-31 13:00"),
        ("Visita mañana entre 3 y 5", "Visita | 12-31 15:00 | 12-31 17:00"),
        ("Leer capítulos 3-5 mañana", "Leer capítulos 3-5 | 12-31 | all"),
        ("Vuelo mañana 18h", "Vuelo | 12-31 18:00 | 12-31 19:00"),
        ("Meeting next week", "Meeting | 01-06 | all"),
        ("Taller el martes de la próxima semana", "Taller | 01-05 | all"),
        ("Brindis mañana a medianoche", "Brindis | 01-01 00:00 | 01-01 01:00"),
        ("Dentista 5 enero 10-11", "Dentista | 01-05 10:00 | 01-05 11:00"),
        ("Meeting jan 5 9 to 11", "Meeting | 01-05 09:00 | 01-05 11:00"),
        ("Cita 12 de enero 3 a 4", "Cita | 01-12 15:00 | 01-12 16:00"),
        ("Cena mañana noche a las 9", "Cena | 12-31 21:00 | 12-31 22:00"),
        ("Fiesta sábado noche de 10 a 3", "Fiesta | 01-02 22:00 | 01-03 03:00"),
        ("Dinner tonight 8-10", "Dinner | 12-30 20:00 | 12-30 22:00"),
        ("Party saturday night 10-2", "Party | 01-02 22:00 | 01-03 02:00"),
        ("Cena mañana a las 8", "Cena | 12-31 20:00 | 12-31 21:00"),
        ("Taller mañana de 9 de la mañana a 5 de la tarde", "Taller | 12-31 09:00 | 12-31 17:00"),
        ("Clase mañana 5 pm 1 hora 30 minutos", "Clase | 12-31 17:00 | 12-31 18:30"),
    ])
    func everydayPhrases(_ text: String, _ expected: String) { #expect(read(text) == expected) }

    @Test func severalDays() {
        for (text, title, first, last) in [("Vacaciones del 5 al 10 de enero", "Vacaciones", date(2027, 1, 5), date(2027, 1, 11)),
                                           ("Trip January 5-10", "Trip", date(2027, 1, 5), date(2027, 1, 11)),
                                           ("Viaje del 28 de enero al 3 de febrero", "Viaje", date(2027, 1, 28), date(2027, 2, 4)),
                                           ("Feria del 5 al 10", "Feria", date(2027, 1, 5), date(2027, 1, 11)),
                                           ("Vacaciones del 28 al 3 de febrero", "Vacaciones", date(2027, 1, 28), date(2027, 2, 4)),
                                           ("Conferencia del 5/1 al 8/1", "Conferencia", date(2027, 1, 5), date(2027, 1, 9)),
                                           ("Viaje del viernes al domingo", "Viaje", date(2027, 1, 1), date(2027, 1, 4)),
                                           ("Trip friday to sunday", "Trip", date(2027, 1, 1), date(2027, 1, 4))] {
            let event = QuickEvent(text, now: now, calendar: utc)
            #expect(event?.title == title && event?.start == first && event?.end == last && event?.isAllDay == true, "\(text)")
        }
    }

    @Test func aPastHourIsTheNextOne() {
        #expect(read("Correr a las 8") == "Correr | 12-30 20:00 | 12-30 21:00") // it's 10:20
        #expect(read("Correr 8 am") == "Correr | 12-31 08:00 | 12-31 09:00")
        #expect(read("Correr de 8 a 9") == "Correr | 12-30 20:00 | 12-30 21:00")
    }

    @Test func theChosenDayIsTheDefault() {
        let day = date(2027, 1, 20)
        #expect(read("Dentista 3 pm", day: day) == "Dentista | 01-20 15:00 | 01-20 16:00")
        #expect(read("Aniversario", day: day) == "Aniversario | 01-20 | all")
        #expect(read("Dentista mañana 3 pm", day: day) == "Dentista | 12-31 15:00 | 12-31 16:00") // the phrase wins
    }

    @Test func slashesFollowTheRegion() {
        #expect(read("Pago 5/1") == "Pago | 01-05 | all")
        #expect(read("Payment 1/5", dayFirst: false) == "Payment | 01-05 | all")
        #expect(read("Pago 31/2") == "Pago 31/2 | 12-30 | all") // no such day: left in the title
    }

    @Test func digitsOfOtherScriptsStayInTheTitle() {
        for text in ["Reunión ٥ de enero", "Cita ٥/١", "Cita el ٥", "Cita a las ٥"] { #expect(QuickEvent(text, now: now, calendar: utc) != nil) }
    }

    @Test func noTitleNoEvent() {
        for text in ["", "   ", "mañana", "mañana 3 pm", "el viernes"] { #expect(read(text) == nil, "\(text)") }
    }

    @Test func monthPagesAreWholeWeeks() {
        let weeks = Agenda.weeks(of: date(2026, 12, 15), calendar: utc)
        #expect(weeks.count == 5 && weeks.allSatisfy { $0.count == 7 })
        #expect(weeks.first?.first == date(2026, 11, 30) && weeks.last?.last == date(2027, 1, 3))
        var sunday = utc; sunday.firstWeekday = 1
        #expect(Agenda.weeks(of: date(2026, 2, 1), calendar: sunday).count == 4)
        #expect(Agenda.weeks(of: date(2026, 8, 1), calendar: utc).count == 6)
    }

    @Test func eventsFallOnTheirDays() {
        let trip = AgendaEvent(id: "trip", title: "", start: date(2026, 12, 30), end: date(2027, 1, 1), isAllDay: true)
        let call = AgendaEvent(id: "call", title: "", start: date(2026, 12, 31, 9), end: date(2026, 12, 31, 10))
        let mark = AgendaEvent(id: "mark", title: "", start: date(2027, 1, 1), end: date(2027, 1, 1)) // no length
        let days = [date(2026, 12, 30), date(2026, 12, 31), date(2027, 1, 1), date(2027, 1, 2)]
        let found = Agenda.events([call, mark, trip], on: days, calendar: utc)
        #expect(days.map { found[$0]?.map(\.id) ?? [] } == [["trip"], ["trip", "call"], ["mark"], []])
    }
}
