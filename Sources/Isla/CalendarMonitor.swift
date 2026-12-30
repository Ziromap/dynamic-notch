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

    /// An account ("iCloud", "Google"…) with its calendars, for the filter.
    struct Account: Identifiable, Equatable { var id: String; var name: String; var calendars: [Item] }
    struct Item: Identifiable, Equatable { var id: String; var name: String; var color: [Double] }
    private(set) var filter: [Account] = []
    /// Turned off in the filter: neither listed nor announced. The hidden ones are kept, so a new calendar shows up by itself.
    private(set) var hidden = Set(UserDefaults.standard.stringArray(forKey: "hiddenCalendars") ?? [])
    /// Every calendar's, so turning one on or off doesn't read them all again.
    @ObservationIgnored private var everyEvent: [AgendaEvent] = []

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
        if events != .granted { self.events = []; everyEvent = []; filter = [] }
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

    func show(_ ids: [String], _ visible: Bool) {
        if visible { hidden.subtract(ids) } else { hidden.formUnion(ids) }
        if !isDemo { UserDefaults.standard.set(hidden.sorted(), forKey: "hiddenCalendars") }
        events = everyEvent.filter { !hidden.contains($0.calendarID) }
        refreshSoon(announce: false) // you're looking at the list: no alert on top of it
    }

    func showAll() { show(Array(hidden), true) }

    /// QA hook: fake events for screenshots. `filtered`: one calendar turned off.
    func demo(filtered: Bool = false) {
        let now = Date()
        isDemo = true
        access = .granted
        let work = Item(id: "work", name: tr("Trabajo", "Work"), color: [0.2, 0.6, 1])
        let personal = Item(id: "personal", name: "Personal", color: [1, 0.6, 0.1])
        let project = Item(id: "project", name: tr("Proyectos", "Projects"), color: [0.4, 0.8, 0.4])
        let holidays = Item(id: "holidays", name: tr("Festivos", "Holidays"), color: [0.75, 0.45, 0.95])
        filter = [Account(id: "g", name: "Google", calendars: [work, project]), Account(id: "i", name: "iCloud", calendars: [personal, holidays])]
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? now
        everyEvent = [
            AgendaEvent(id: "1", title: tr("Reunión de diseño", "Design review"), start: now.addingTimeInterval(240), end: now.addingTimeInterval(2040),
                        meetingURL: URL(string: "https://meet.google.com/abc-defg-hij"), color: work.color, calendarID: work.id, calendarName: work.name),
            AgendaEvent(id: "2", title: tr("Comida con Ana", "Lunch with Ana"), start: now.addingTimeInterval(7200), end: now.addingTimeInterval(10800),
                        location: "Café Central", color: personal.color, calendarID: personal.id, calendarName: personal.name),
            AgendaEvent(id: "3", title: tr("Entrega del proyecto", "Project deadline"), start: Calendar.current.startOfDay(for: now),
                        end: Calendar.current.startOfDay(for: now).addingTimeInterval(86400), isAllDay: true, color: project.color, calendarID: project.id, calendarName: project.name),
            AgendaEvent(id: "4", title: tr("Día festivo", "Public holiday"), start: tomorrow, end: tomorrow.addingTimeInterval(86400), isAllDay: true,
                        color: holidays.color, calendarID: holidays.id, calendarName: holidays.name),
            AgendaEvent(id: "5", title: tr("Llamada con el cliente", "Client call"), start: tomorrow.addingTimeInterval(36000), end: tomorrow.addingTimeInterval(37800),
                        color: work.color, calendarID: work.id, calendarName: work.name),
        ]
        hidden = filtered ? [holidays.id] : []
        events = everyEvent.filter { !hidden.contains($0.calendarID) }
        reminderAccess = .granted
        reminders = [
            AgendaReminder(id: "r1", title: tr("Pagar la luz", "Pay the electricity bill"), due: now.addingTimeInterval(-86400)),
            AgendaReminder(id: "r2", title: tr("Llamar al dentista", "Call the dentist"), due: now.addingTimeInterval(3 * 3600), hasTime: true,
                           color: [0.2, 0.6, 1]),
        ]
        refreshSoon(announce: QA.env["ISLA_EXPANDED"] == nil) // open for a capture: the alert would cover the tab
    }

    /// Where clicking an event takes you.
    enum Opener: String, CaseIterable { case apple, google, outlook }
    static var opener: Opener { UserDefaults.standard.string(forKey: "calendarApp").flatMap(Opener.init(rawValue:)) ?? .apple }

    /// System Settings › Internet Accounts: Google, Microsoft and others added there show up here by themselves.
    static func openAccounts() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension")!)
    }

    static func open(_ event: AgendaEvent) {
        switch opener {
        case .google: NSWorkspace.shared.open(Agenda.googleDay(of: event.start)); return
        case .outlook:
            // Outlook has no public link to a day: its app if it's here, or its calendar on the web.
            if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.microsoft.Outlook") {
                NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
            } else { NSWorkspace.shared.open(URL(string: "https://outlook.office.com/calendar/")!) }
            return
        case .apple: break
        }
        // Calendar's own link to an event; falls back to opening the app.
        let encoded = event.itemID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
        if let url = URL(string: "ical://ekevent/\(encoded)?method=show&options=more"), NSWorkspace.shared.open(url) { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
    }

    static func openPrivacySettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }

    /// The accounts with calendars on this Mac ("iCloud", "Google"…), for Ajustes.
    var accounts: [String] {
        guard access == .granted, !isDemo else { return [] }
        return store.sources.filter { [.calDAV, .exchange, .mobileMe].contains($0.sourceType) && !$0.calendars(for: .event).isEmpty }.map(\.title)
    }

    /// Google, Outlook or another account is already here, not just iCloud.
    var hasOtherAccounts: Bool { isDemo || accounts.contains { $0 != "iCloud" } }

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

    private static func rgb(_ color: NSColor) -> [Double] {
        let color = color.usingColorSpace(.sRGB) ?? .systemRed
        return [color.redComponent, color.greenComponent, color.blueComponent].map(Double.init)
    }

    /// Today and tomorrow, across the calendars you see.
    private func reloadEvents() {
        guard access == .granted, !isDemo else { return refreshSoon() }
        let calendars = store.calendars(for: .event)
        filter = Dictionary(grouping: calendars) { $0.source?.sourceIdentifier ?? "" }.map { id, calendars in
            let source = calendars[0].source
            return Account(id: id, name: source?.sourceType == .local ? tr("En este Mac", "On My Mac") : source?.title ?? tr("Otros", "Other"),
                           calendars: calendars.map { Item(id: $0.calendarIdentifier, name: $0.title, color: Self.rgb($0.color)) }
                               .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
        }.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: 2, to: Calendar.current.startOfDay(for: now)) ?? now
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-86400), end: end, calendars: nil)
        everyEvent = store.events(matching: predicate).filter { $0.status != .canceled }.map { event in
            AgendaEvent(id: "\(event.calendarItemIdentifier)@\(event.startDate.timeIntervalSince1970)",
                               itemID: event.calendarItemIdentifier, title: event.title ?? tr("Sin título", "Untitled"),
                               start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
                               location: event.location?.isEmpty == false ? event.location : nil,
                               meetingURL: Agenda.meetingURL(in: [event.url?.absoluteString, event.location, event.notes]),
                               color: Self.rgb(event.calendar.color), calendarID: event.calendar.calendarIdentifier, calendarName: event.calendar.title)
        }
        events = everyEvent.filter { !hidden.contains($0.calendarID) }
        refreshSoon()
    }

    private func refreshSoon(announce: Bool = true) {
        let now = Date()
        soon = Agenda.soon(events, now: now)
        // Every event entering the 5-minute window, once. Keyed by title and start, so the same meeting
        // in two calendars (or re-synced under a new id) is announced once; past ones are forgotten.
        announced = announced.filter { $0.start > now.addingTimeInterval(-Agenda.lead) }
        for event in Agenda.startingSoon(events, now: now) {
            let key = Announced(title: event.title, start: event.start)
            guard !announced.contains(key) else { continue }
            announced.insert(key)
            if announce { onSoon?(event) }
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
