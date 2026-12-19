import AppKit
import EventKit
import IslaCore

/// Upcoming events from the user's calendars (EventKit). Access is asked for only when you open the
/// Calendario tab. Nothing polls: it re-reads when calendars change, and otherwise sleeps until the
/// next moment that matters (an event about to start, starting or ending).
@MainActor @Observable
final class CalendarMonitor {
    enum Access { case unknown, granted, denied }

    private(set) var access: Access = .unknown
    private(set) var events: [AgendaEvent] = []
    /// The event starting within 5 minutes, shown beside the notch.
    private(set) var soon: AgendaEvent?
    /// Called once per event when it's 5 minutes away (the island opens with the meeting).
    @ObservationIgnored var onSoon: ((AgendaEvent) -> Void)?
    @ObservationIgnored private var announced: Set<Announced> = []
    private struct Announced: Hashable { var title: String; var start: Date }
    /// Reminders have their own permission, asked for from the Calendario tab's button.
    private(set) var reminderAccess: Access = .unknown
    private(set) var reminders: [AgendaReminder] = []
    @ObservationIgnored private var reminderFetch: Any?
    /// Results of an older fetch that finish late must not overwrite a newer one.
    @ObservationIgnored private var reminderGeneration = 0

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var wakeTask: Task<Void, Never>?
    @ObservationIgnored private var isDemo = false

    func start() {
        access = Self.currentAccess
        reminderAccess = Self.access(for: .reminder)
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        // A new time zone, a clock jump or a new day moves every boundary we were sleeping towards.
        for name in [NSNotification.Name.NSSystemTimeZoneDidChange, .NSSystemClockDidChange, .NSCalendarDayChanged] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reload() }
            }
        }
        reload()
    }

    /// Picks up access turned on or off in System Settings since we last looked.
    func refreshAccess() {
        guard !isDemo else { return }
        let events = Self.currentAccess, reminders = Self.access(for: .reminder)
        guard events != access || reminders != reminderAccess else { return }
        access = events
        reminderAccess = reminders
        if events != .granted { self.events = [] }
        if reminders != .granted { self.reminders = [] }
        reload()
    }

    /// Same rule as the calendar: only from the packaged app, only when you press the button.
    func requestReminderAccess() {
        refreshAccess()
        guard reminderAccess == .unknown,
              Bundle.main.object(forInfoDictionaryKey: "NSRemindersFullAccessUsageDescription") != nil else { return }
        Task {
            let granted = (try? await store.requestFullAccessToReminders()) ?? false
            reminderAccess = granted ? .granted : .denied
            if granted { reload() }
        }
    }

    /// Marks it done in Reminders. It leaves the list right away; if saving fails it comes back.
    func complete(_ reminder: AgendaReminder) {
        reminders.removeAll { $0.id == reminder.id }
        guard !isDemo else { return }
        guard let item = store.calendarItem(withIdentifier: reminder.id) as? EKReminder else { return reload() }
        item.isCompleted = true
        do { try store.save(item, commit: true) } catch { reload() }
    }

    /// Shows the system prompt the first time. Only from a packaged app: asking without the Info.plist
    /// explanation would make macOS end the process.
    func requestAccess() {
        refreshAccess()
        guard access == .unknown,
              Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") != nil else { return }
        Task {
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            access = granted ? .granted : .denied
            if granted { reload() }
        }
    }

    /// QA hook: fake events for screenshots.
    func demo() {
        let now = Date()
        isDemo = true
        access = .granted
        events = [
            AgendaEvent(id: "1", title: tr("Reunión de diseño", "Design review"), start: now.addingTimeInterval(240), end: now.addingTimeInterval(2040),
                        meetingURL: URL(string: "https://meet.google.com/abc-defg-hij"), color: [0.2, 0.6, 1]),
            AgendaEvent(id: "2", title: tr("Comida con Ana", "Lunch with Ana"), start: now.addingTimeInterval(7200), end: now.addingTimeInterval(10800),
                        location: "Café Central", color: [1, 0.6, 0.1]),
            AgendaEvent(id: "3", title: tr("Entrega del proyecto", "Project deadline"), start: Calendar.current.startOfDay(for: now),
                        end: Calendar.current.startOfDay(for: now).addingTimeInterval(86400), isAllDay: true, color: [0.4, 0.8, 0.4]),
        ]
        reminderAccess = .granted
        reminders = [
            AgendaReminder(id: "r1", title: tr("Pagar la luz", "Pay the electricity bill"), due: now.addingTimeInterval(-86400)),
            AgendaReminder(id: "r2", title: tr("Llamar al dentista", "Call the dentist"), due: now.addingTimeInterval(3 * 3600), hasTime: true,
                           color: [0.2, 0.6, 1]),
        ]
        refreshSoon()
    }

    static func open(_ event: AgendaEvent) {
        // Calendar's own link to an event; falls back to opening the app.
        let encoded = event.itemID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
        if let url = URL(string: "ical://ekevent/\(encoded)?method=show&options=more"), NSWorkspace.shared.open(url) { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
    }

    static func openPrivacySettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }

    private static var currentAccess: Access { access(for: .event) }

    private static func access(for type: EKEntityType) -> Access {
        switch EKEventStore.authorizationStatus(for: type) {
        case .fullAccess: .granted
        case .notDetermined: .unknown
        default: .denied
        }
    }

    private func reload() {
        guard !isDemo else { return }
        reloadReminders()
        reloadEvents()
    }

    /// Incomplete reminders due by the end of today, overdue included.
    private func reloadReminders() {
        if let reminderFetch { store.cancelFetchRequest(reminderFetch) }
        guard reminderAccess == .granted else { return }
        reminderGeneration += 1
        let generation = reminderGeneration
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date()
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: tomorrow, calendars: nil)
        // @Sendable: EventKit calls back on its own queue; a closure inferred as main-actor would trap there.
        reminderFetch = store.fetchReminders(matching: predicate) { @Sendable [weak self] found in
            // Arrives on a background queue: copy into plain values before hopping to the main actor.
            let items = (found ?? []).map { reminder in
                let components = reminder.dueDateComponents
                let color = reminder.calendar.color.usingColorSpace(.sRGB) ?? .systemOrange
                return AgendaReminder(id: reminder.calendarItemIdentifier, title: reminder.title ?? tr("Sin título", "Untitled"),
                                      due: components.flatMap { calendar.date(from: $0) },
                                      hasTime: components?.hour != nil,
                                      color: [color.redComponent, color.greenComponent, color.blueComponent].map(Double.init))
            }
            Task { @MainActor in
                guard let self, generation == self.reminderGeneration else { return }
                self.reminders = items
            }
        }
    }

    /// Today and tomorrow, across all calendars.
    private func reloadEvents() {
        guard access == .granted else { return refreshSoon() }
        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: 2, to: Calendar.current.startOfDay(for: now)) ?? now
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-86400), end: end, calendars: nil)
        events = store.events(matching: predicate).filter { $0.status != .canceled }.map { event in
            let color = event.calendar.color.usingColorSpace(.sRGB) ?? .systemRed
            return AgendaEvent(id: "\(event.calendarItemIdentifier)@\(event.startDate.timeIntervalSince1970)",
                               itemID: event.calendarItemIdentifier, title: event.title ?? tr("Sin título", "Untitled"),
                               start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
                               location: event.location?.isEmpty == false ? event.location : nil,
                               meetingURL: Agenda.meetingURL(in: [event.url?.absoluteString, event.location, event.notes]),
                               color: [color.redComponent, color.greenComponent, color.blueComponent].map(Double.init))
        }
        refreshSoon()
    }

    private func refreshSoon() {
        let now = Date()
        soon = Agenda.soon(events, now: now)
        // Every event entering the 5-minute window, once. Keyed by title and start, so the same meeting
        // in two calendars (or re-synced under a new id) is announced once; past ones are forgotten.
        announced = announced.filter { $0.start > now.addingTimeInterval(-Agenda.lead) }
        for event in Agenda.startingSoon(events, now: now) {
            let key = Announced(title: event.title, start: event.start)
            guard !announced.contains(key) else { continue }
            announced.insert(key)
            onSoon?(event)
        }
        wakeTask?.cancel()
        // Wake at the next event boundary, or at midnight so the "today and tomorrow" window moves on.
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? now
        let next = min(Agenda.nextChange(events, now: now) ?? midnight, midnight)
        wakeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(1, next.timeIntervalSinceNow + 0.5)))
            guard !Task.isCancelled, let self else { return }
            if self.access == .granted { self.reloadEvents() } else { self.refreshSoon() }
        }
    }
}
