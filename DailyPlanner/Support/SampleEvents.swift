#if DEBUG
import Foundation

/// Sample calendar events for previews and `-seedEvents`, which shows them in
/// the running app without touching EventKit, since nothing on the command line
/// can create events on a simulator.
enum SampleEvents {
    static let launchArgument = "-seedEvents"
    /// `-seedAllDayEvents N`: N visible all-day events today (0 to 6) in place
    /// of the usual three, to check the all-day row at its sizes.
    static let allDayCountKey = "seedAllDayEvents"

    /// Today's visible all-day events, in order; `-seedAllDayEvents` takes a
    /// prefix.
    private static let allDayTitles: [(title: String, calendar: CalendarInfo)] = [
        ("Founders' Day", holidays), ("Team offsite", work), ("Sam's visit", home),
        ("Book fair", work), ("Quarter close", work), ("School holidays", home),
    ]

    typealias SampleCalendar = CalendarInfo

    static let work = CalendarInfo(
        id: "sample.work", title: "Work", color: .init(red: 0.2, green: 0.47, blue: 0.96), accountID: "sample.icloud", accountTitle: "iCloud", kind: .other
    )
    static let home = CalendarInfo(
        id: "sample.home", title: "Home", color: .init(red: 0.2, green: 0.72, blue: 0.35), accountID: "sample.icloud", accountTitle: "iCloud", kind: .other
    )
    static let holidays = CalendarInfo(
        id: "sample.holidays", title: "Holidays", color: .init(red: 0.65, green: 0.35, blue: 0.85),
        accountID: "sample.subscribed", accountTitle: "Subscribed Calendars", kind: .subscription
    )
    /// Hidden until turned on in Settings, like a real birthday calendar.
    static let birthdays = CalendarInfo(
        id: "sample.birthdays", title: "Birthdays", color: .init(red: 0.55, green: 0.55, blue: 0.58),
        accountID: "sample.other", accountTitle: "Other", kind: .birthday
    )

    /// What the stub store lists in Settings: "3 of 4 shown" by default.
    static let calendars = [work, home, holidays, birthdays]

    /// Today's events, then tomorrow's (`tomorrowEvents`). The stub store
    /// returns all of them for every day, and `DayEvents` keeps the ones on it.
    static func events(now: Date, allDayCount: Int? = nil) -> [CalendarEvent] {
        todayEvents(now: now, allDayCount: allDayCount) + tomorrowEvents(now: now)
    }

    /// A long event, one running now, two overlapping, a free one, and more
    /// all-day events than the row shows at once. Relative to `now`, slid late
    /// or early in the day so the timed ones stay on it.
    static func todayEvents(now: Date, allDayCount: Int? = nil) -> [CalendarEvent] {
        let rounded = TimelineGeometry.minute(of: now) / 15 * 15
        let anchor = min(max(rounded, 4 * 60), 24 * 60 - 165)
        let count = min(max(allDayCount ?? 3, 0), allDayTitles.count)
        let allDay = allDayTitles.prefix(count).map { allDayEvent($0.title, calendar: $0.calendar, on: now) }
        return allDay + [
            event("Offsite prep", on: now, start: anchor - 270, minutes: 180),
            event("Standup", on: now, start: anchor - 30, minutes: 30),
            event("Dentist", calendar: home, on: now, start: anchor + 60, minutes: 60),
            designReview(on: now, start: anchor + 75),
            event("Lunch with Sam", calendar: home, on: now, start: anchor + 150, minutes: 60, availability: .free),
            allDayEvent("Sam's birthday", calendar: birthdays, on: now),
        ]
    }

    /// The day after `now`, at fixed times, so the capacity bar reads a round
    /// number (plan-calendar-events E5): on the default 06:00–24:00 range,
    /// 3h busy (Standup 30m, Dentist 1h, and Design review with the 1:1 over it,
    /// 1h 30m once merged) leaves 15h free. The free Gym and the all-day
    /// events don't count. Ids differ from today's: the timed ones start at
    /// 1440 and over, and `allDayEvent` ids include the day.
    static func tomorrowEvents(now: Date) -> [CalendarEvent] {
        let day = 24 * 60
        return [
            event("Gym", calendar: home, on: now, start: day + 7 * 60, minutes: 60, availability: .free),
            event("Standup", on: now, start: day + 9 * 60 + 30, minutes: 30),
            event("Dentist", calendar: home, on: now, start: day + 11 * 60, minutes: 60),
            designReview(on: now, start: day + 14 * 60),
            event("1:1 with Alex", on: now, start: day + 14 * 60 + 30, minutes: 60),
            allDayEvent("Sam's visit", calendar: home, on: tomorrow(of: now), availability: .busy),
            allDayEvent("Founders' Day", calendar: holidays, on: tomorrow(of: now), availability: .unknown),
        ]
    }

    private static func tomorrow(of now: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
    }

    /// An event with every detail the event view shows, and notes long
    /// enough to scroll.
    static func designReview(on day: Date, start: Int) -> CalendarEvent {
        var event = event("Design review", on: day, start: start, minutes: 60)
        event.location = "Room 4.12, Main Building"
        event.url = URL(string: "https://example.com/review")
        event.notes = """
            Join: https://meet.example.com/design-review

            Agenda
            1. Timeline drag and drop
            2. The capacity bar on Plan
            3. Calendar settings

            Please read the plan before the meeting: https://example.com/plan
            """
        return event
    }

    /// A timed event at wall-clock minutes of `day`; `start` past the day's
    /// ends, or `minutes` running over them, are fine.
    static func event(
        _ title: String, calendar: SampleCalendar = work, on day: Date, start: Int, minutes: Int,
        availability: CalendarEvent.Availability = .busy
    ) -> CalendarEvent {
        // By wall clock, never minutes after midnight: on a DST day those miss
        // the hour grid, and 23:45 would land on the next day.
        let dayMinutes = 24 * 60
        let dayOffset = start < 0 ? -1 : start / dayMinutes
        let wallMinute = start - dayOffset * dayMinutes
        let onDay = Calendar.current.date(byAdding: .day, value: dayOffset, to: Calendar.current.startOfDay(for: day))!
        let startDate = Calendar.current.date(bySettingHour: wallMinute / 60, minute: wallMinute % 60, second: 0, of: onDay)!
        return CalendarEvent(
            id: "\(title)@\(start)", title: title, calendarTitle: calendar.title, calendarColor: calendar.color,
            start: startDate, end: startDate.addingTimeInterval(Double(minutes) * 60),
            isAllDay: false, availability: availability, calendarID: calendar.id
        )
    }

    static func allDayEvent(
        _ title: String, calendar: SampleCalendar = work, on day: Date,
        availability: CalendarEvent.Availability = .free
    ) -> CalendarEvent {
        let interval = DayEvents.interval(of: CalendarDay(day))
        return CalendarEvent(
            // The day is in the id: tomorrow repeats today's titles.
            id: "\(title)@allDay@\(interval.start.timeIntervalSinceReferenceDate)", title: title,
            calendarTitle: calendar.title, calendarColor: calendar.color,
            start: interval.start, end: interval.end, isAllDay: true, availability: availability, calendarID: calendar.id
        )
    }
}
#endif
