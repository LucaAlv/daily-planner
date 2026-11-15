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
/// `events(on:)` is synchronous and cached for the last two days asked for
/// (`CalendarEventCache`: today and the planned day), so a view can call it
/// from `body` and have events at the first render. `revision` goes up when
/// the cached events change: on `EKEventStoreChanged`, and on `refresh()` when
/// the app returns to the foreground. A time zone change always bumps it,
/// because the same events move on the wall clock. Views read both through
/// `events(on:)`.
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
    /// The event calendars, for Settings. Empty without full access, and
    /// until Settings first asks (`listCalendars()`).
    private(set) var calendars: [CalendarInfo] = []
    private(set) var selection: CalendarSelection

    /// Nil in the preview stub.
    @ObservationIgnored private let store: EKEventStore?
    /// The Mac can show Today in several windows, and each asks on appear.
    @ObservationIgnored private var isRequesting = false
    /// Reads reorder it, so an observed property would redraw in a loop.
    @ObservationIgnored private var cache = CalendarEventCache()
    /// An `EKEventStoreChanged` burst (one edit can post it more than once, a
    /// sync posts many) refetches once, on the next main-queue turn.
    @ObservationIgnored private var refetchScheduled = false
    @ObservationIgnored private let defaults: UserDefaults
    /// Settings has shown the list, so changes keep it current. Until then
    /// nothing reads `calendars`, so launch doesn't build it.
    @ObservationIgnored private var isListingCalendars = false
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
        // The store lives as long as the app, so the observers are never removed.
        _ = notificationCenter.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            // `queue: .main` guarantees the main thread, whoever posted.
            MainActor.assumeIsolated { self?.scheduleRefetch() }
        }
        #if os(macOS)
        // The Mac's `scenePhase` doesn't change on an app switch, so a grant
        // made in System Settings would otherwise wait for a relaunch. This
        // also covers launch, so the app's `scenePhase` handler skips the
        // store on the Mac.
        _ = notificationCenter.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        #endif
        _ = notificationCenter.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
            // The cached days were fetched against the old zone: views ask
            // again with their new day starts.
            MainActor.assumeIsolated {
                self?.cache.removeAll()
                self?.revision += 1
            }
        }
    }

    #if DEBUG
    /// Preview stub: no `EKEventStore`, no observers, access granted unless
    /// told otherwise. Its fetch returns the `fixedEvents` from shown
    /// calendars for every day, through the same cache as EventKit's;
    /// `DayEvents` drops the ones off the day. The selection lives in its own
    /// defaults suite, so `-seedEvents` and previews never touch the real one
    /// but still go through the whole Settings flow.
    init(
        fixedEvents: [CalendarEvent], calendars: [CalendarInfo] = SampleEvents.calendars,
        access: CalendarAccess = .granted, defaults: UserDefaults = UserDefaults(suiteName: "SampleEvents")!
    ) {
        store = nil
        self.access = access
        isListingCalendars = true
        self.defaults = defaults
        selection = CalendarSelection(stored: defaults.object(forKey: CalendarSelection.defaultsKey))
        self.calendars = calendars
        self.fixedEvents = fixedEvents
    }
    #endif

    /// `day`'s events, all-day ones included, or none without full access.
    /// Cancelled events, declined invitations and calendars turned off in
    /// Settings are left out. Cached for the last two days asked for, so
    /// calling it from `body` is cheap; a day not cached is fetched here,
    /// synchronously.
    func events(on day: Date) -> [CalendarEvent] {
        // Read before the cache, so the caller observes both and redraws
        // when a refetch changes the events.
        _ = revision
        guard access == .granted else { return [] }
        let start = Calendar.current.startOfDay(for: day)
        if let cached = cache.events(on: start) { return cached }
        let events = fetch(start)
        cache.store(events, on: start)
        return events
    }

    /// Loads the calendar list for Settings and keeps it current from then on.
    func listCalendars() {
        isListingCalendars = true
        loadCalendars()
    }

    /// Shows or hides a calendar's events, and redraws every timeline at once.
    func setShown(_ shown: Bool, for calendar: CalendarInfo) {
        selection.setShown(shown, for: calendar.id)
        defaults.set(selection.stored, forKey: CalendarSelection.defaultsKey)
        cache.removeAll()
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
            cache.removeAll()
            access = status
        }
        loadCalendars()
        refetch()
    }

    private func becomeGranted() {
        store?.reset()
        cache.removeAll()
        access = .granted
        loadCalendars()
    }

    /// Reads the event calendars for Settings; none without full access.
    /// Assigns only on a change, so a refresh doesn't redraw Settings.
    private func loadCalendars() {
        guard let store, isListingCalendars else { return }
        let loaded = access == .granted ? store.calendars(for: .event).map(Self.calendarInfo) : []
        if loaded != calendars { calendars = loaded }
    }

    private static func calendarInfo(_ calendar: EKCalendar) -> CalendarInfo {
        CalendarInfo(
            id: calendar.calendarIdentifier, title: calendar.title, color: rgb(calendar.cgColor),
            accountID: calendar.source?.sourceIdentifier ?? "", accountTitle: calendar.source?.title ?? "",
            kind: kind(of: calendar)
        )
    }

    private static func kind(of calendar: EKCalendar) -> CalendarInfo.Kind {
        switch calendar.type {
        case .birthday: .birthday
        case .subscription: .subscription
        default: .other
        }
    }

    /// Refetches each cached day (at most two) and bumps `revision` once, only
    /// if any changed, so a sync burst or a same-state foreground doesn't
    /// redraw. One revision for both days: a change to tomorrow redraws Today
    /// too, which then compares equal and draws nothing new.
    private func refetch() {
        guard store != nil, access == .granted else { return }
        if cache.refetchAll({ fetch($0) }) { revision += 1 }
    }

    /// Notifications already queued on the main queue collapse into one round,
    /// with no delay anyone sees. A calendar added in Calendar.app also shows
    /// up in Settings.
    private func scheduleRefetch() {
        guard !refetchScheduled else { return }
        refetchScheduled = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.refetchScheduled = false
                self.loadCalendars()
                self.refetch()
            }
        }
    }

    /// `day`'s events from EventKit, or in the preview stub (no store) the
    /// fixed ones from shown calendars. DEBUG logs each fetch with its day, so
    /// the cache's misses can be told apart.
    private func fetch(_ day: Date) -> [CalendarEvent] {
        #if DEBUG
        let started = ContinuousClock.now
        #endif
        guard let store else {
            #if DEBUG
            let events = fixedEvents.filter { selection.isShown(calendarID: $0.calendarID, in: calendars) }
            logFetch(of: day, since: started)
            return events
            #else
            return []
            #endif
        }
        // Birthday calendars are hidden by the selection's default rule;
        // subscribed ones such as holidays show.
        let calendars = store.calendars(for: .event).filter {
            selection.isShown(id: $0.calendarIdentifier, kind: Self.kind(of: $0))
        }
        // An empty list isn't passed on: the predicate may read it as "all".
        // With every calendar off, Today shows none.
        guard !calendars.isEmpty else { return [] }
        let interval = DayEvents.interval(of: day)
        let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: calendars)
        let events = store.events(matching: predicate).compactMap(Self.calendarEvent)
        #if DEBUG
        logFetch(of: day, since: started)
        logCalendarFactsOnce(from: store, calendars: calendars, start: interval.start)
        #endif
        return events
    }

    #if DEBUG
    private func logFetch(of day: Date, since started: ContinuousClock.Instant) {
        let elapsed = ContinuousClock.now - started
        let name = day.formatted(date: .abbreviated, time: .omitted)
        Self.logger.notice("Calendar fetch of \(name, privacy: .public): \(elapsed.formatted(.units(allowed: [.milliseconds], fractionalPart: .show(length: 1))), privacy: .public)")
    }
    #endif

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
    /// No titles. E6's one-off check (plan-calendar-events): which kinds of
    /// calendar report "not supported" (`.unknown`) for *timed* events, which
    /// the busy rule counts as busy. Only subscribed calendars should; if a
    /// personal one (local, calDAV, exchange) shows up, raise it before
    /// shipping. Deleted by the next commit, before anything ships.
    ///
    /// A single day rarely holds such an event, so this looks ahead with its
    /// own query. It retries on later fetches until one matches, then stops.
    private func logCalendarFactsOnce(from store: EKEventStore, calendars: [EKCalendar], start: Date) {
        guard !loggedCalendarFacts else { return }
        let lookAheadDays = 60
        let end = Calendar.current.date(byAdding: .day, value: lookAheadDays, to: start)!
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
        let matching = store.events(matching: predicate).filter { !$0.isAllDay && $0.availability == .notSupported }
        let types = calendars.map { Self.typeName($0.type) }.sorted().joined(separator: ", ")
        guard !matching.isEmpty else {
            Self.logger.notice("Calendar facts: no timed event with availability not supported in the next \(lookAheadDays, privacy: .public) days, calendars: \(types, privacy: .public)")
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
