import CoreGraphics
import EventKit
#if os(macOS)
import AppKit
#endif
import Foundation
import Observation
import os

extension CalendarAccess {
    /// Switches on `.fullAccess`, not the deprecated `.authorized` alias.
    init(_ status: EKAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .fullAccess: self = .granted
        case .writeOnly: self = .unavailable(.writeOnly)
        case .restricted: self = .unavailable(.restricted)
        case .denied: self = .unavailable(.denied)
        @unknown default: self = .unavailable(.denied)
        }
    }
}

/// Reads Apple Calendar events for the timeline, read-only.
///
/// App-lifetime like `DayClock`, and owns the one long-lived `EKEventStore`
/// Apple recommends. Access moves like this:
///
///     notDetermined ──request──▶ granted ◀──refresh()── unavailable
///           │                                              ▲
///           └──────────────────request─────────────────────┘
///
/// Entering `granted` (from the request, or from `refresh()` after a grant in
/// Settings) resets the store once, because a store queried before the first
/// grant can keep returning nothing.
///
/// `events(on:)` is synchronous and cached, so a view can call it from `body`
/// and have events at the first render. `revision` goes up when the cached
/// events change: on `EKEventStoreChanged`, and on `refresh()` when the app
/// returns to the foreground. A time zone change always bumps it, because the
/// same events move on the wall clock. Views read both through `events(on:)`.
///
/// It also owns the calendar list and which of them show (`CalendarSelection`,
/// per device in `UserDefaults`). Hidden calendars are left out of the fetch,
/// so every caller of `events(on:)` follows Settings.
@Observable
final class CalendarEventStore {
    /// Read from the system at init, so a launch with access already granted
    /// fetches on the first render.
    private(set) var access: CalendarAccess
    private(set) var revision = 0
    /// The event calendars, for Settings. Empty without full access.
    private(set) var calendars: [CalendarInfo] = []
    private(set) var selection: CalendarSelection

    /// Nil in the preview stub.
    @ObservationIgnored private let store: EKEventStore?
    /// The Mac can show Today in several windows, and each asks on appear.
    @ObservationIgnored private var isRequesting = false
    /// The last day fetched and its events. One day is enough for Today; Plan
    /// Tomorrow can widen it when it shows events too.
    @ObservationIgnored private var cached: (day: Date, events: [CalendarEvent])?
    /// The cached day's `EKEvent`s by `CalendarEvent.id`, for the event view
    /// on iOS. Replaced on every fetch, even one whose events compare equal,
    /// so details the timeline doesn't map (attendee replies) stay fresh.
    @ObservationIgnored private var ekEvents: [String: EKEvent] = [:]
    @ObservationIgnored private let defaults: UserDefaults
    #if DEBUG
    @ObservationIgnored private var fixedEvents: [CalendarEvent] = []
    @ObservationIgnored private var loggedCalendarFacts = false
    #endif

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Calendar")

    init(notificationCenter: NotificationCenter = .default, defaults: UserDefaults = .standard) {
        let store = EKEventStore()
        self.store = store
        self.defaults = defaults
        access = CalendarAccess(EKEventStore.authorizationStatus(for: .event))
        selection = CalendarSelection(stored: defaults.object(forKey: CalendarSelection.defaultsKey))
        loadCalendars()
        // The store lives as long as the app, so the observers are never removed.
        _ = notificationCenter.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            // `queue: .main` guarantees the main thread, whoever posted.
            MainActor.assumeIsolated {
                // A calendar added in Calendar.app shows up in Settings.
                self?.loadCalendars()
                self?.refetch()
            }
        }
        #if os(macOS)
        // The Mac's `scenePhase` doesn't change on an app switch, so a grant
        // made in System Settings would otherwise wait for a relaunch.
        _ = notificationCenter.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        #endif
        _ = notificationCenter.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refetch()
                self?.revision += 1
            }
        }
    }

    #if DEBUG
    /// Preview stub: access granted, no `EKEventStore`, no observers.
    /// `events(on:)` returns the `fixedEvents` from shown calendars for every
    /// day; `DayEvents` drops the ones off the day. The selection lives in its
    /// own defaults suite, so `-seedEvents` and previews never touch the real
    /// one but still go through the whole Settings flow.
    init(
        fixedEvents: [CalendarEvent], calendars: [CalendarInfo] = SampleEvents.calendars,
        defaults: UserDefaults = UserDefaults(suiteName: "SampleEvents")!
    ) {
        store = nil
        access = .granted
        self.defaults = defaults
        selection = CalendarSelection(stored: defaults.object(forKey: CalendarSelection.defaultsKey))
        self.calendars = calendars
        self.fixedEvents = fixedEvents
    }
    #endif

    /// `day`'s events, all-day ones included, or none without full access.
    /// Cancelled events, declined invitations and calendars turned off in
    /// Settings are left out. Cached per day, so calling it from `body` is cheap.
    func events(on day: Date) -> [CalendarEvent] {
        // Read before the cache, so the caller observes both and redraws
        // when a refetch changes the events.
        _ = revision
        guard access == .granted else { return [] }
        guard let store else {
            #if DEBUG
            return fixedEvents.filter { selection.isShown(calendarID: $0.calendarID, in: calendars) }
            #else
            return []
            #endif
        }
        let start = Calendar.current.startOfDay(for: day)
        if let cached, cached.day == start { return cached.events }
        let fetched = fetch(start, from: store)
        cached = (start, fetched.events)
        ekEvents = fetched.ekEvents
        return fetched.events
    }

    /// The `EKEvent` behind `event`, refreshed, for the event view on iOS. Nil
    /// in the stub, for an event off the cached day, and for one deleted since
    /// the fetch. Not `event(withIdentifier:)`, which returns a recurring
    /// event's first occurrence instead of this one.
    func ekEvent(for event: CalendarEvent) -> EKEvent? {
        guard access == .granted, let ekEvent = ekEvents[event.id], ekEvent.refresh() else { return nil }
        return ekEvent
    }

    /// Shows or hides a calendar's events, and redraws every timeline at once.
    func setShown(_ shown: Bool, for calendar: CalendarInfo) {
        selection.setShown(shown, for: calendar.id)
        defaults.set(selection.stored, forKey: CalendarSelection.defaultsKey)
        cached = nil
        ekEvents = [:]
        revision += 1
    }

    /// Shows the system prompt while access isn't determined; otherwise does
    /// nothing.
    func requestAccessIfNeeded() async {
        guard let store, EKEventStore.authorizationStatus(for: .event) == .notDetermined, !isRequesting else { return }
        isRequesting = true
        defer { isRequesting = false }
        // The completion handler runs on an arbitrary queue, so the closure must
        // not inherit the main actor. `@Sendable` keeps it nonisolated.
        let (granted, error) = await withCheckedContinuation { continuation in
            store.requestFullAccessToEvents { @Sendable granted, error in
                continuation.resume(returning: (granted, error))
            }
        }
        if let error {
            Self.logger.error("Calendar access request failed: \(error.localizedDescription, privacy: .public)")
        }
        // Trust `granted` over a status read, which can lag right after Allow.
        if granted {
            becomeGranted()
        } else {
            access = CalendarAccess(EKEventStore.authorizationStatus(for: .event))
        }
    }

    /// Re-reads the status and refetches. Called when the app returns to the
    /// foreground, which also picks up a grant made in System Settings.
    func refresh() {
        guard store != nil else { return }
        let status = CalendarAccess(EKEventStore.authorizationStatus(for: .event))
        if status == .granted, access != .granted {
            becomeGranted()
        } else if status != access, !(access == .granted && status == .notDetermined) {
            // A status read can lag at `.notDetermined` right after a grant;
            // that never downgrades a granted store.
            cached = nil
            ekEvents = [:]
            access = status
        }
        loadCalendars()
        refetch()
    }

    private func becomeGranted() {
        store?.reset()
        cached = nil
        ekEvents = [:]
        access = .granted
        loadCalendars()
    }

    /// Reads the event calendars for Settings; none without full access.
    /// Assigns only on a change, so a refresh doesn't redraw Settings.
    private func loadCalendars() {
        guard let store else { return }
        let loaded = access == .granted ? store.calendars(for: .event).map(Self.calendarInfo) : []
        if loaded != calendars { calendars = loaded }
    }

    private static func calendarInfo(_ calendar: EKCalendar) -> CalendarInfo {
        let kind: CalendarInfo.Kind = switch calendar.type {
        case .birthday: .birthday
        case .subscription: .subscription
        default: .other
        }
        return CalendarInfo(
            id: calendar.calendarIdentifier, title: calendar.title, color: rgb(calendar.cgColor),
            accountTitle: calendar.source?.title ?? "", kind: kind
        )
    }

    /// Refetches the cached day and bumps `revision` only if its events
    /// changed, so a sync burst or a same-state foreground doesn't redraw Today.
    private func refetch() {
        guard let store, access == .granted, let cached else { return }
        let fetched = fetch(cached.day, from: store)
        ekEvents = fetched.ekEvents
        if fetched.events != cached.events {
            self.cached = (cached.day, fetched.events)
            revision += 1
        }
    }

    private func fetch(_ day: Date, from store: EKEventStore) -> (events: [CalendarEvent], ekEvents: [String: EKEvent]) {
        #if DEBUG
        let started = ContinuousClock.now
        #endif
        // Birthday calendars are hidden by the selection's default rule;
        // subscribed ones such as holidays show.
        let calendars = store.calendars(for: .event).filter { selection.isShown(Self.calendarInfo($0)) }
        // An empty list isn't passed on: the predicate may read it as "all".
        // With every calendar off, Today shows none.
        guard !calendars.isEmpty else { return ([], [:]) }
        let interval = DayEvents.interval(of: day)
        let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: calendars)
        let fetched = store.events(matching: predicate)
        var events: [CalendarEvent] = []
        var ekEvents: [String: EKEvent] = [:]
        for ekEvent in fetched {
            guard let event = Self.calendarEvent(ekEvent) else { continue }
            events.append(event)
            ekEvents[event.id] = ekEvent
        }
        #if DEBUG
        let elapsed = ContinuousClock.now - started
        Self.logger.notice("Calendar fetch: \(events.count, privacy: .public) of \(fetched.count, privacy: .public) events in \(calendars.count, privacy: .public) calendars, \(elapsed.formatted(.units(allowed: [.milliseconds], fractionalPart: .show(length: 1))), privacy: .public)")
        logCalendarFactsOnce(from: store, calendars: calendars, start: interval.start)
        #endif
        return (events, ekEvents)
    }

    /// Nil for events the timeline hides: cancelled ones and declined invitations.
    private static func calendarEvent(_ event: EKEvent) -> CalendarEvent? {
        guard event.status != .canceled else { return nil }
        let declined = event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
        guard !declined, let start = event.startDate, let end = event.endDate else { return nil }
        // `title` is implicitly unwrapped and can be nil; Calendar shows "New Event".
        let title = if let name = event.title, !name.isEmpty { name } else { "New Event" }
        return CalendarEvent(
            // Recurring occurrences share the identifier, so the start makes it unique.
            id: "\(event.calendarItemIdentifier)@\(start.timeIntervalSinceReferenceDate)",
            title: title,
            calendarTitle: event.calendar?.title ?? "",
            calendarColor: rgb(event.calendar?.cgColor),
            start: start,
            end: end,
            isAllDay: event.isAllDay,
            availability: availability(event.availability),
            calendarID: event.calendar?.calendarIdentifier,
            location: event.location.flatMap { $0.isEmpty ? nil : $0 },
            url: event.url,
            notes: event.hasNotes ? event.notes.flatMap { $0.isEmpty ? nil : $0 } : nil
        )
    }

    private static func availability(_ availability: EKEventAvailability) -> CalendarEvent.Availability {
        switch availability {
        case .busy: .busy
        case .free: .free
        case .tentative: .tentative
        case .unavailable: .unavailable
        case .notSupported: .unknown
        @unknown default: .unknown
        }
    }

    /// The colour converted to sRGB explicitly, since calendar colours can come
    /// in other spaces (Display P3, generic RGB) and the components would
    /// otherwise mean something else.
    private static func rgb(_ color: CGColor?) -> CalendarEvent.RGB? {
        guard
            let color,
            let sRGB = CGColorSpace(name: CGColorSpace.sRGB),
            let converted = color.converted(to: sRGB, intent: .defaultIntent, options: nil),
            let components = converted.components, components.count >= 3
        else { return nil }
        return CalendarEvent.RGB(red: Double(components[0]), green: Double(components[1]), blue: Double(components[2]))
    }

    #if DEBUG
    /// No titles. What all-day events and subscribed calendars report as
    /// availability (the all-day busy rule for Plan Tomorrow assumes holidays
    /// aren't `.busy`), and which end-date convention all-day events use.
    ///
    /// A single day rarely holds such an event, so this looks ahead with its
    /// own query. It retries on later fetches until one matches, then stops.
    private func logCalendarFactsOnce(from store: EKEventStore, calendars: [EKCalendar], start: Date) {
        guard !loggedCalendarFacts else { return }
        let lookAheadDays = 60
        let end = Calendar.current.date(byAdding: .day, value: lookAheadDays, to: start)!
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
        let matching = store.events(matching: predicate).filter { $0.isAllDay || $0.calendar?.type == .subscription }
        let types = calendars.map { Self.typeName($0.type) }.sorted().joined(separator: ", ")
        guard !matching.isEmpty else {
            Self.logger.notice("Calendar facts: no all-day or subscribed event in the next \(lookAheadDays, privacy: .public) days, calendars: \(types, privacy: .public)")
            return
        }
        loggedCalendarFacts = true
        Self.logger.notice("Calendar facts: \(matching.count, privacy: .public) events in the next \(lookAheadDays, privacy: .public) days, calendars: \(types, privacy: .public)")
        for fact in Set(matching.map(Self.calendarFact)).sorted() {
            Self.logger.notice("Calendar fact: \(fact, privacy: .public)")
        }
    }

    private static func calendarFact(_ event: EKEvent) -> String {
        let type = event.calendar.map { typeName($0.type) } ?? "no"
        return "\(type) calendar, availability \(availability(event.availability)), \(event.isAllDay ? allDayEnd(event.endDate) : "timed")"
    }

    /// Measured against the end's own day, since a multi-day event ends on a
    /// later one.
    private static func allDayEnd(_ end: Date) -> String {
        let interval = DayEvents.interval(of: end)
        if end == interval.start { return "all-day, ends at midnight" }
        if end == interval.end.addingTimeInterval(-1) { return "all-day, ends 23:59:59" }
        return "all-day, ends \(Int(interval.end.timeIntervalSince(end))) s before midnight"
    }

    private static func typeName(_ type: EKCalendarType) -> String {
        switch type {
        case .local: "local"
        case .calDAV: "calDAV"
        case .exchange: "exchange"
        case .subscription: "subscribed"
        case .birthday: "birthday"
        @unknown default: "other"
        }
    }
    #endif
}
