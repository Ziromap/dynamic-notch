import IslaCore
import SwiftUI

/// How Calendario shows your events. `list` is today and tomorrow; the rest are pages you turn.
enum CalendarMode: String, CaseIterable {
    case list, week, month, year

    var name: String {
        switch self {
        case .list: tr("Lista", "List")
        case .week: tr("Semana", "Week")
        case .month: tr("Mes", "Month")
        case .year: tr("Año", "Year")
        }
    }

    var unit: Calendar.Component { self == .week ? .weekOfYear : self == .year ? .year : .month }
}

/// Calendario by weeks, months or years. The month: each day with a dot per calendar that has something on it, and
/// beside it the chosen day. The week: a column a day. The year: its months, to jump to one.
struct CalendarPages: View {
    let calendar: CalendarMonitor
    let mode: CalendarMode
    let openMonth: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Only the month, across the whole island. The dots stay: they say there's something, not what.
    @Binding var hidesEvents: Bool

    var body: some View {
        TimelineView(.everyMinute) { context in // at midnight, today moves on
            let today = Calendar.current.startOfDay(for: context.date)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 2) {
                    arrow("chevron.left", [tr("Mes anterior", "Previous month"), tr("Semana anterior", "Previous week"), tr("Año anterior", "Previous year")][unitIndex]) { turn(-1) }
                    arrow("chevron.right", [tr("Mes siguiente", "Next month"), tr("Semana siguiente", "Next week"), tr("Año siguiente", "Next year")][unitIndex]) { turn(1) }
                    ZStack(alignment: .leading) {
                        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1).fixedSize()
                            .accessibilityAddTraits(.isHeader)
                            .id(start).transition(Self.fade)
                    }
                    .padding(.leading, 4)
                    // Only when there's somewhere to come back from. After the title, so the arrows never move.
                    if !(Calendar.current.isDate(today, equalTo: start, toGranularity: mode.unit) && (mode == .year || calendar.selected == today)) {
                        Button { move { calendar.select(today) } } label: {
                            Text(tr("Hoy", "Today")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                                .padding(.horizontal, 10).frame(height: 24).background(.white.opacity(0.1), in: Capsule())
                        }
                        .buttonStyle(PressScale())
                        .help(tr("Ir a hoy", "Go to today")).accessibilityLabel(tr("Ir a hoy", "Go to today"))
                        .padding(.leading, 8)
                        .transition(.opacity)
                    }
                }
                .frame(height: 24)
                switch mode {
                case .week: ZStack(alignment: .top) { week(today: today).id(start).transition(Self.fade) }
                case .year: ZStack(alignment: .top) { year(today: today).id(start).transition(Self.fade) }
                // Hiding the events, the list leaves to the right and each day slides to its new place, as one move.
                default: HStack(alignment: .top, spacing: 16) {
                    ZStack(alignment: .top) { grid(today: today).id([AnyHashable(month), reduceMotion && hidesEvents]).transition(Self.fade) }
                    if !hidesEvents {
                        ZStack(alignment: .topLeading) {
                            DayPane(events: calendar.monthEvents[calendar.selected] ?? [], title: dayTitle(today: today)).id(calendar.selected).transition(Self.fade)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(reduceMotion ? Self.fade : .move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .overlay(alignment: .topTrailing) { eventsButton }
                }
            }
        }
        // Reads the month; nothing is read while it isn't on screen, nor for the year, which shows no events.
        .onChange(of: mode, initial: true) { if mode == .year { calendar.closeMonth() } else { calendar.openMonth() } }
        .onDisappear { calendar.closeMonth() }
        .task { // QA: turns a page every 2 s
            while QA.env["ISLA_CALENDAR"]?.contains("turn") == true, (try? await Task.sleep(for: .seconds(2))) != nil { turn(1) }
            while QA.env["ISLA_CALENDAR"]?.contains("toggle") == true, (try? await Task.sleep(for: .seconds(2))) != nil { move { hidesEvents.toggle() } }
        }
    }

    /// Out, then in, as a whole: animated number by number, a new month looked scrambled.
    private static let fade = AnyTransition.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.18).delay(0.1)),
                                                       removal: .opacity.animation(.easeIn(duration: 0.1)))

    private var month: Date { Calendar.current.dateInterval(of: .month, for: calendar.page)?.start ?? calendar.page }

    private var unitIndex: Int { mode == .week ? 1 : mode == .year ? 2 : 0 }
    /// Where the page starts: its week, month or year.
    private var start: Date { Calendar.current.dateInterval(of: mode.unit, for: calendar.page)?.start ?? calendar.page }
    private var weekDays: [Date] { (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }.map(Calendar.current.startOfDay) }

    /// "Diciembre 2026", "Dic 2026 – Ene 2027" for a week between two months, "2026".
    private var title: String {
        func name(_ date: Date, _ style: Date.FormatStyle.Symbol.Month) -> String {
            let month = date.formatted(.dateTime.month(style)).replacingOccurrences(of: ".", with: "")
            return month.prefix(1).uppercased() + month.dropFirst()
        }
        func year(_ date: Date) -> String { date.formatted(.dateTime.year()) }
        guard mode != .year else { return year(start) }
        if mode == .week, let last = weekDays.last, !Calendar.current.isDate(start, equalTo: last, toGranularity: .month) {
            let first = name(start, .abbreviated) + (year(start) == year(last) ? "" : " " + year(start))
            return first + " – " + name(last, .abbreviated) + " " + year(last)
        }
        return name(start, .wide) + " " + year(start)
    }

    /// The chosen day, with its month and year when the page shows others.
    private func dayTitle(today: Date) -> String {
        let day = calendar.selected, c = Calendar.current
        if day == today { return tr("Hoy", "Today") }
        var style = Date.FormatStyle.dateTime.weekday(.wide).day()
        if !c.isDate(day, equalTo: month, toGranularity: .month) { style = style.month(.wide) }
        if !c.isDate(day, equalTo: month, toGranularity: .year) { style = style.year() }
        let name = day.formatted(style)
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    private func move(_ change: () -> Void) {
        withAnimation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.3, dampingFraction: 1), change)
    }

    private func turn(_ by: Int) {
        guard let next = Calendar.current.date(byAdding: mode.unit, value: by, to: start) else { return }
        move { calendar.turn(to: next) }
    }

    private func arrow(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .help(label).accessibilityLabel(label)
    }

    /// On the line of the weekdays, in the same place whether the events show or not.
    private var eventsButton: some View {
        let label = hidesEvents ? tr("Mostrar eventos", "Show events") : tr("Ocultar eventos", "Hide events")
        return Button { move { hidesEvents.toggle() } } label: {
            Image(systemName: "sidebar.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                .frame(width: 24, height: 20).contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .help(label).accessibilityLabel(label)
        .offset(y: -2)
    }

    private func grid(today: Date) -> some View {
        let c = Calendar.current, names = c.veryShortStandaloneWeekdaySymbols, weeks = Agenda.weeks(of: month)
        // Alone, six weeks share the height of five: the island grows no taller.
        let height: CGFloat = hidesEvents ? min(34, 170 / CGFloat(weeks.count)) : 29
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(names[(i + c.firstWeekday - 1) % 7]).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.4))
                        .frame(minWidth: 28, maxWidth: hidesEvents ? .infinity : 28).frame(height: 16)
                }
            }
            .accessibilityHidden(true) // each day says its own
            ForEach(weeks, id: \.first) { week in
                HStack(spacing: 0) { ForEach(week, id: \.self) { day($0, today: today, height: height) } }
            }
        }
    }

    private func day(_ date: Date, today: Date, height: CGFloat) -> some View {
        let c = Calendar.current, chosen = c.isDate(date, inSameDayAs: calendar.selected), isToday = date == today
        let inMonth = c.isDate(date, equalTo: month, toGranularity: .month)
        let events = calendar.monthEvents[date] ?? []
        let dots = events.reduce(into: [AgendaEvent]()) { found, event in if !found.contains(where: { $0.calendarID == event.calendarID }) { found.append(event) } }.prefix(3)
        // Alone, the month brings the events back when you ask for a day's.
        return Button { move { calendar.select(date); hidesEvents = false } } label: {
            VStack(spacing: 2) {
                Text(date.formatted(.dateTime.day())).font(.system(size: 15, weight: isToday || chosen ? .bold : .medium, design: .rounded))
                    .fixedSize().scaleEffect(hidesEvents ? 1 : 0.8) // scaled, it grows smoothly; a font size would jump
                    .foregroundStyle(isToday ? .white : chosen ? .black : .white.opacity(inMonth ? 0.9 : 0.3))
                    .frame(width: hidesEvents ? 32 : 22, height: hidesEvents ? 22 : 20)
                    .background(isToday ? .red : .white.opacity(chosen ? 0.9 : 0), in: Capsule())
                HStack(spacing: 2) {
                    ForEach(dots) { Circle().fill($0.tint).frame(width: 4, height: 4) }
                }
                .frame(height: 4).opacity(inMonth ? 1 : 0.4)
            }
            .frame(minWidth: 28, maxWidth: hidesEvents ? .infinity : 28).frame(height: height).contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide)) + (isToday ? ", " + tr("hoy", "today") : ""))
        .accessibilityValue(events.isEmpty ? "" : events.count == 1 ? tr("1 evento", "1 event") : tr("\(events.count) eventos", "\(events.count) events"))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

// MARK: - Week and year

extension CalendarPages {
    private static let perDay = 4

    fileprivate func week(today: Date) -> some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(weekDays, id: \.self) { date in
                let events = calendar.monthEvents[date] ?? [], shown = Agenda.fitting(events, limit: Self.perDay)
                let isToday = date == today, chosen = date == calendar.selected
                VStack(spacing: 4) {
                    Button { move { calendar.select(date) } } label: {
                        VStack(spacing: 1) {
                            Text(date.formatted(.dateTime.weekday(.abbreviated)).replacingOccurrences(of: ".", with: "").capitalized)
                                .font(.system(size: 10, weight: .semibold)).foregroundStyle(isToday ? .red : .white.opacity(0.45))
                            Text(date.formatted(.dateTime.day())).font(.system(size: 14, weight: isToday || chosen ? .bold : .medium, design: .rounded))
                                .foregroundStyle(isToday ? .white : chosen ? .black : .white.opacity(0.9))
                                .frame(width: 28, height: 22)
                                .background(isToday ? .red : .white.opacity(chosen ? 0.9 : 0), in: Capsule())
                        }
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide)) + (isToday ? ", " + tr("hoy", "today") : ""))
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                    ForEach(shown) { event in
                        Button { CalendarMonitor.open(event) } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(event.title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white).lineLimit(2).multilineTextAlignment(.leading)
                                if !event.isAllDay {
                                    Text(event.start.formatted(date: .omitted, time: .shortened)).font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 8).padding(.trailing, 3).padding(.vertical, 3)
                            .background(alignment: .leading) { Capsule().fill(event.tint).frame(width: 3).padding(.vertical, 3).padding(.leading, 2) }
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressScale())
                        .help([event.title, event.calendarName].compactMap { $0 }.joined(separator: " · "))
                    }
                    if events.count > shown.count {
                        // The rest are in the month, beside the day.
                        Button("+\(events.count - shown.count)") { move { calendar.select(date); hidesEvents = false; openMonth() } }
                            .buttonStyle(PressScale())
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                            .accessibilityLabel(tr("\(events.count - shown.count) eventos más", "\(events.count - shown.count) more events"))
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(minHeight: 110, alignment: .top)
    }

    fileprivate func year(today: Date) -> some View {
        let c = Calendar.current // 13 months in some years of some calendars
        let months = (0..<13).compactMap { c.date(byAdding: .month, value: $0, to: start) }.filter { c.isDate($0, equalTo: start, toGranularity: .year) }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
            ForEach(months, id: \.self) { month in
                let now = c.isDate(month, equalTo: today, toGranularity: .month), name = month.formatted(.dateTime.month(.wide))
                Button { move { calendar.turn(to: month); openMonth() } } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name.prefix(1).uppercased() + name.dropFirst()).font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(now ? .red : .white.opacity(0.9)).lineLimit(1)
                        MiniMonth(month: month, today: now ? today : nil)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(month.formatted(.dateTime.month(.wide).year()))
            }
        }
    }
}

/// A month's days, small. Drawn in one go: as views, a year would be some 400 of them.
private struct MiniMonth: View {
    let month: Date
    let today: Date?

    var body: some View {
        Canvas { context, size in
            let c = Calendar.current, cell = CGSize(width: size.width / 7, height: size.height / 6)
            for (row, week) in Agenda.weeks(of: month).enumerated() {
                for (column, day) in week.enumerated() where c.isDate(day, equalTo: month, toGranularity: .month) {
                    let center = CGPoint(x: (CGFloat(column) + 0.5) * cell.width, y: (CGFloat(row) + 0.5) * cell.height), isToday = day == today
                    if isToday { context.fill(Path(ellipseIn: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12)), with: .color(.red)) }
                    context.draw(Text("\(c.component(.day, from: day))").font(.system(size: 7.5, weight: isToday ? .bold : .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(isToday ? 1 : 0.6)), at: center)
                }
            }
        }
        .frame(height: 68)
        .accessibilityHidden(true)
    }
}

/// What's on the chosen day.
private struct DayPane: View {
    let events: [AgendaEvent]
    let title: String
    private static let limit = 5

    var body: some View {
        let shown = Agenda.fitting(events, limit: Self.limit)
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                .frame(height: 16).padding(.leading, 4).accessibilityAddTraits(.isHeader)
            if events.isEmpty {
                Text(tr("Sin eventos", "No events")).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.45)).padding(.leading, 4)
            }
            ForEach(shown) { event in
                Button { CalendarMonitor.open(event) } label: {
                    HStack(spacing: 8) {
                        Capsule().fill(event.tint).frame(width: 3, height: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(event.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                            Text(time(event)).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScale())
                .help(event.calendarName ?? "")
            }
            if events.count > shown.count, let first = events.first {
                Button(tr("y \(events.count - shown.count) más", "and \(events.count - shown.count) more")) { CalendarMonitor.open(first) }
                    .buttonStyle(PressScale())
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55)).padding(.leading, 4)
            }
        }
    }

    private func time(_ event: AgendaEvent) -> String {
        event.isAllDay ? tr("Todo el día", "All day")
            : event.start.formatted(date: .omitted, time: .shortened) + " – " + event.end.formatted(date: .omitted, time: .shortened)
    }
}

/// A new event in one phrase. What was understood is shown as you type; ↩ creates it.
struct EventComposer: View {
    @Bindable var calendar: CalendarMonitor
    /// The day it's for when the phrase doesn't say.
    let day: Date?
    let close: () -> Void
    @FocusState private var focused: Bool

    private static let dayFirst: Bool = {
        let format = DateFormatter.dateFormat(fromTemplate: "dM", options: 0, locale: .current) ?? "d/M"
        return (format.firstIndex(of: "d") ?? format.startIndex) <= (format.firstIndex(of: "M") ?? format.endIndex)
    }()

    private var event: QuickEvent? {
        var gregorian = Calendar(identifier: .gregorian) // what people write, whatever calendar the Mac shows
        gregorian.timeZone = .current
        return QuickEvent(calendar.draft, now: Date(), day: day, dayFirst: Self.dayFirst, calendar: gregorian)
    }

    var body: some View {
        let event = event
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("", text: $calendar.draft, prompt: Text(tr("Reunión mañana 3 pm", "Meeting tomorrow 3 pm")).foregroundStyle(.white.opacity(0.45)))
                    .textFieldStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                    .focused($focused)
                    .onSubmit { create(event) }
                    .onExitCommand(perform: close)
                    .onAppear { focused = !calendar.isDemo } // a recording never takes the keyboard
                    .onChange(of: calendar.draft) { if !calendar.draft.isEmpty { calendar.outcome = nil } }
                    .accessibilityLabel(tr("Nuevo evento", "New event"))
                if event != nil {
                    Button { create(event) } label: {
                        Text(tr("Crear", "Create")).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 5).background(.white.opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(PressScale())
                }
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                        .frame(width: 24, height: 24).background(.white.opacity(0.1), in: Circle())
                }
                .buttonStyle(PressScale())
                .help(tr("Cerrar", "Close")).accessibilityLabel(tr("Cerrar", "Close"))
            }
            HStack(spacing: 8) {
                Text(status(event)).lineLimit(1)
                if calendar.draft.isEmpty, calendar.outcome == .created || calendar.outcome == .stuck {
                    Button(tr("Deshacer", "Undo")) { calendar.undoCreate(); AccessibilityNotification.Announcement(status(nil)).post() }.buttonStyle(PressScale()).foregroundStyle(.white)
                }
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(calendar.outcome == .failed || calendar.outcome == .stuck ? .orange : .white.opacity(0.55))
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onDisappear { calendar.outcome = nil }
    }

    private func create(_ event: QuickEvent?) {
        guard let event else { return }
        calendar.create(event)
        AccessibilityNotification.Announcement(status(event)).post()
        focused = !calendar.isDemo // ready for another one
    }

    private func status(_ event: QuickEvent?) -> String {
        switch calendar.outcome {
        case .created: return tr("Añadido a «\(calendar.createdIn)»", "Added to “\(calendar.createdIn)”")
        case .undone: return tr("Evento eliminado", "Event removed")
        case .failed: return tr("No se pudo guardar en tu calendario", "Couldn’t save it to your calendar")
        case .stuck: return tr("No se pudo eliminar de tu calendario", "Couldn’t remove it from your calendar")
        case nil: break
        }
        guard let event else {
            return calendar.draft.isEmpty ? tr("Escribe qué, qué día y a qué hora", "Write what, which day and at what time")
                                          : tr("Falta el nombre del evento", "The event needs a name")
        }
        return event.title + " · " + Self.when(event)
    }

    private static func when(_ event: QuickEvent) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
        if !Calendar.current.isDate(event.start, equalTo: Date(), toGranularity: .year) { style = style.year() }
        let day = event.start.formatted(style)
        if event.isAllDay, case let last = event.end.addingTimeInterval(-1), !Calendar.current.isDate(last, inSameDayAs: event.start) {
            return day + " – " + last.formatted(style)
        }
        if event.isAllDay { return day + " · " + tr("todo el día", "all day") }
        return day + " · " + event.start.formatted(date: .omitted, time: .shortened) + " – " + event.end.formatted(date: .omitted, time: .shortened)
    }
}
