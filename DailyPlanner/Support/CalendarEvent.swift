import Foundation

/// A calendar event reduced to what the timeline needs. The app builds it from
/// EventKit (`CalendarEventStore`); tests and previews build it by hand.
nonisolated struct CalendarEvent: Equatable, Sendable, Identifiable {
    /// sRGB components, 0...1.
    struct RGB: Equatable, Sendable {
        let red, green, blue: Double
    }

    /// EventKit's "Show As". `.unknown` is EventKit's `.notSupported`, from
    /// calendars without availability, which count as busy (`DayEvents.busy`).
    enum Availability: Sendable {
        case busy, free, tentative, unavailable, unknown
    }

    /// Unique per occurrence: recurring events share EventKit identifiers.
    let id: String
    let title: String
    let calendarTitle: String
    let calendarColor: RGB?
    let start: Date
    let end: Date
    let isAllDay: Bool
    let availability: Availability
    /// `EKCalendar.calendarIdentifier`, for the calendar selection. Nil for
    /// events built by hand, which then always show.
    var calendarID: String? = nil
    /// For the event details, which then need no EventKit. Part of equality,
    /// so an edited location redraws Today.
    var location: String? = nil
    var url: URL? = nil
    var notes: String? = nil

    /// The first and last day an all-day event covers, as start-of-days, and
    /// how many days that is. EventKit ends an all-day event either at the
    /// next midnight or at 23:59:59, so an end exactly at a midnight belongs
    /// to the day before. Also fine for a timed event.
    func allDayDays(calendar: Calendar = .current) -> (first: Date, last: Date, count: Int) {
        let first = calendar.startOfDay(for: start)
        let endDay = calendar.startOfDay(for: end)
        let last = end > start && end == endDay
            ? calendar.date(byAdding: .day, value: -1, to: endDay)!
            : max(endDay, first)
        let count = (calendar.dateComponents([.day], from: first, to: last).day ?? 0) + 1
        return (first, last, count)
    }
}

/// One day's events, split into timed ones for the timeline and all-day ones
/// for the row above it.
///
/// Timed events become wall-clock minutes through `TimelineGeometry.minute(of:)`,
/// never `date - startOfDay`, so on a DST day they line up with the hour grid
/// and with blocks.
nonisolated struct DayEvents: Equatable, Sendable {
    struct Timed: Equatable, Sendable, Identifiable {
        let event: CalendarEvent
        /// Wall-clock minutes within the day: 0 ≤ start < end ≤ 1440.
        let startMinute: Int
        let endMinute: Int

        var id: String { event.id }
        var span: Range<Int> { startMinute..<endMinute }

        /// Whether it takes free time (plan-calendar-events D3): anything but
        /// "Show As: Free", and not a zero-length event. Tested on the event,
        /// not the span, which always has a minute: on the fall-back day an
        /// event in the repeated hour runs backwards on the wall clock but
        /// still has a real duration.
        var isBusy: Bool { event.availability != .free && event.end > event.start }
    }

    static let empty = DayEvents(timed: [], allDay: [])

    /// By start, then longer first, then id, like `BlockLayout`.
    let timed: [Timed]
    /// All-day events and timed events that cover the whole day, by start,
    /// then title, then id.
    let allDay: [CalendarEvent]

    var isEmpty: Bool { timed.isEmpty && allDay.isEmpty }

    /// The timed events that take free time, in `timed` order. Nothing in the
    /// all-day row counts: not all-day events whatever their Show As (a visit
    /// or a deadline is a marker, not hours you can't work in), and not a timed
    /// event covering the whole day, so a multi-day one counts on its first
    /// and last days only. Built from `timed`, so the lane and the capacity
    /// bar can't disagree about where an event is.
    var busyTimed: [Timed] { timed.filter(\.isBusy) }

    /// `busyTimed`'s spans, for `DayCapacity`, which merges overlaps.
    var busy: [Range<Int>] { busyTimed.map(\.span) }

    private init(timed: [Timed], allDay: [CalendarEvent]) {
        self.timed = timed
        self.allDay = allDay
    }

    /// Classifies `events` against `day`, dropping those that don't overlap it.
    ///
    /// All-day events are never turned into minutes, so EventKit's end-date
    /// convention for them (next midnight or 23:59:59) doesn't matter; the
    /// overlap test holds for both.
    init(events: [CalendarEvent], on day: Date, calendar: Calendar = .current) {
        let interval = Self.interval(of: day, calendar: calendar)
        let dayStart = interval.start
        let nextStart = interval.end
        let dayMinutes = 24 * 60
        var timed: [Timed] = []
        var allDay: [CalendarEvent] = []

        for event in events {
            // A zero-length event belongs to the day containing its start;
            // otherwise one at exactly 00:00 would overlap neither day.
            let overlaps = event.end <= event.start
                ? dayStart <= event.start && event.start < nextStart
                : event.start < nextStart && event.end > dayStart
            guard overlaps else { continue }

            // A timed event covering the whole day (a conference's middle day)
            // would take a column over the whole range, so it joins the row.
            if event.isAllDay || (event.start <= dayStart && event.end >= nextStart) {
                allDay.append(event)
                continue
            }

            let start = event.start < dayStart ? 0 : TimelineGeometry.minute(of: event.start, calendar: calendar)
            // `>=`: the next midnight's `minute(of:)` is 0.
            var end = event.end >= nextStart ? dayMinutes : TimelineGeometry.minute(of: event.end, calendar: calendar)
            // Zero-length events, and the repeated hour on the fall-back day
            // (02:30 CEST → 02:15 CET runs backwards on the wall clock), fall
            // back to the real duration, at least one minute like `Block`.
            if end <= start {
                let realMinutes = Int(event.end.timeIntervalSince(event.start) / 60)
                end = min(dayMinutes, start + max(1, realMinutes))
            }
            timed.append(Timed(event: event, startMinute: start, endMinute: end))
        }

        self.timed = timed.sorted {
            ($0.startMinute, -$0.endMinute, $0.id) < ($1.startMinute, -$1.endMinute, $1.id)
        }
        self.allDay = allDay.sorted {
            ($0.start, $0.title, $0.id) < ($1.start, $1.title, $1.id)
        }
    }

    /// `day`'s local midnight to the next one: 23 or 25 hours on a DST day.
    /// Also the EventKit fetch window, and the one place calendar events turn
    /// a day into instants.
    static func interval(of day: Date, calendar: Calendar = .current) -> DateInterval {
        let start = calendar.startOfDay(for: day)
        // By calendar day, never `+ 86400` (see `DayClock.day(after:)`).
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        return DateInterval(start: start, end: end)
    }
}
