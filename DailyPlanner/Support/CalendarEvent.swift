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
        /// Wall-clock minutes of the day, within its hours: 1440 and over
        /// are the next morning.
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

    /// Classifies `events` against `day`'s `hours` (its day from the day
    /// start, into the next morning), dropping those that don't overlap them.
    /// Timed minutes count from `day`'s midnight, so an event at 00:30 the
    /// next morning is 1470, as a block there is.
    ///
    /// The all-day row is the date's: all-day events overlapping `day`'s own
    /// midnight to midnight, and timed events covering all of `hours`.
    /// EventKit's end-date convention for all-day events (next midnight or
    /// 23:59:59) doesn't matter; the overlap test holds for both.
    init(events: [CalendarEvent], on day: CalendarDay, hours: TimelineHours, calendar: Calendar = .current) {
        let window = Self.interval(of: day, hours: hours, calendar: calendar)
        let date = Self.interval(of: day, calendar: calendar)
        var timed: [Timed] = []
        var allDay: [CalendarEvent] = []

        for event in events {
            if event.isAllDay {
                if Self.overlaps(event, date) { allDay.append(event) }
                continue
            }
            guard Self.overlaps(event, window) else { continue }

            // A timed event covering the whole day (a conference's middle day)
            // would take a column over the whole range, so it joins the row.
            if event.start <= window.start && event.end >= window.end {
                allDay.append(event)
                continue
            }

            let start = event.start < window.start
                ? hours.startMinute : Self.wallMinute(of: event.start, on: day, calendar: calendar)
            // `>=`: the window's own end reads as its end, not a minute of the next day.
            var end = event.end >= window.end
                ? hours.endMinute : Self.wallMinute(of: event.end, on: day, calendar: calendar)
            // Zero-length events, and the repeated hour on the fall-back day
            // (02:30 CEST → 02:15 CET runs backwards on the wall clock), fall
            // back to the real duration, at least one minute like `Block`.
            if end <= start {
                let realMinutes = Int(event.end.timeIntervalSince(event.start) / 60)
                end = min(hours.endMinute, start + max(1, realMinutes))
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
    /// Also the EventKit fetch window.
    static func interval(of day: CalendarDay, calendar: Calendar = .current) -> DateInterval {
        DateInterval(start: day.start(in: calendar), end: day.next.start(in: calendar))
    }

    /// The instants `day`'s `hours` run between: 6:00 to 6:00 the next
    /// morning for the default day.
    static func interval(of day: CalendarDay, hours: TimelineHours, calendar: Calendar = .current) -> DateInterval {
        let start = instant(minute: hours.startMinute, on: day, calendar: calendar)
        let end = instant(minute: hours.endMinute, on: day, calendar: calendar)
        return DateInterval(start: start, end: max(start, end))
    }

    /// The instant at wall-clock `minute` of `day` (1440 and over are the
    /// days after). An hour a DST change skips moves on to the next that
    /// exists.
    static func instant(minute: Int, on day: CalendarDay, calendar: Calendar = .current) -> Date {
        let date = day.adding(days: minute / (24 * 60)).start(in: calendar)
        let rest = minute % (24 * 60)
        guard rest > 0 else { return date }
        return calendar.date(bySettingHour: rest / 60, minute: rest % 60, second: 0, of: date, matchingPolicy: .nextTime)
            ?? date.addingTimeInterval(TimeInterval(rest) * 60)
    }

    /// `date`'s wall-clock minute counted from `day`'s midnight, through
    /// `TimelineGeometry.minute(of:)`, never `date - midnight`, so on a DST
    /// day it lines up with the hour grid and with blocks.
    private static func wallMinute(of date: Date, on day: CalendarDay, calendar: Calendar) -> Int {
        day.distance(to: CalendarDay(date, calendar: calendar)) * 24 * 60 + TimelineGeometry.minute(of: date, calendar: calendar)
    }

    /// A zero-length event belongs to the interval containing its start;
    /// otherwise one exactly at the boundary would overlap neither.
    private static func overlaps(_ event: CalendarEvent, _ interval: DateInterval) -> Bool {
        event.end <= event.start
            ? interval.start <= event.start && event.start < interval.end
            : event.start < interval.end && event.end > interval.start
    }
}
