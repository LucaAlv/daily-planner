#if DEBUG
import Foundation
import SwiftData

/// Sample blocks for today, so the timeline can be checked in the running app
/// before Plan Tomorrow can create blocks. Launch with `-seedToday`.
/// Remove once Plan Tomorrow exists (see docs/TODOS.md).
///
/// `-seedEvents` adds sample calendar events without touching EventKit, since
/// nothing on the command line can create events on a simulator.
enum DebugSeed {
    static let launchArgument = "-seedToday"
    static let eventsArgument = "-seedEvents"

    /// (title, start relative to now rounded down to 15 minutes or nil for
    /// anytime, minutes, done). The anytime samples come last, and more of
    /// them than the strip shows at once, so it scrolls.
    private static let samples: [(String, Int?, Int, Bool)] = [
        ("Morning run", -240, 45, true),
        ("Write weekly review", -150, 60, false),
        ("Call the bank", -120, 30, false),
        ("Draft proposal", -30, 90, false),
        ("Water the plants", 75, 15, false),
        ("Take out the trash", 90, 15, false),
        ("Groceries", 120, 45, false),
        ("Buy stamps", nil, 15, false),
        ("Read a chapter", nil, 30, true),
        ("Call the plumber", nil, 60, false),
        ("Renew library card", nil, 15, false),
    ]

    static var blockCount: Int { samples.count }
    static var anytimeCount: Int { samples.count { $0.1 == nil } }

    /// Seeds only a store with no todos and no blocks, so sample data never
    /// mixes with real tasks. Times are relative to `now` (missed, current,
    /// upcoming, done, an overlap and two short back-to-back blocks), shifted
    /// to stay within the day. Returns whether it seeded.
    @discardableResult
    static func seedTodayIfEmpty(in context: ModelContext, now: Date) throws -> Bool {
        guard try context.fetchCount(FetchDescriptor<Todo>()) == 0,
              try context.fetchCount(FetchDescriptor<Block>()) == 0
        else { return false }

        let anchor = anchorMinute(now: now)
        for (index, (title, offset, minutes, done)) in samples.enumerated() {
            let todo = Todo(title: title, estimateMinutes: minutes, backlogSortIndex: Double(index))
            context.insert(todo)
            let block = Block(todo: todo, day: now, startMinute: offset.map { anchor + $0 }, plannedMinutes: minutes)
            context.insert(block)
            if done { block.markDone(at: now) }
        }
        try context.save()
        return true
    }

    /// Now rounded down to 15 minutes, slid so the whole set of timed samples
    /// fits between 00:00 and 24:00.
    private static func anchorMinute(now: Date) -> Int {
        let anchor = TimelineGeometry.minute(of: now) / 15 * 15
        let timed = samples.compactMap { sample in sample.1.map { (start: $0, minutes: sample.2) } }
        let earliest = timed.map { anchor + $0.start }.min() ?? 0
        let latest = timed.map { anchor + $0.start + $0.minutes }.max() ?? 0
        return anchor + (earliest < 0 ? -earliest : min(0, 24 * 60 - latest))
    }

    // MARK: Calendar events

    typealias SampleCalendar = (title: String, color: CalendarEvent.RGB)

    static let work: SampleCalendar = ("Work", .init(red: 0.2, green: 0.47, blue: 0.96))
    static let home: SampleCalendar = ("Home", .init(red: 0.2, green: 0.72, blue: 0.35))
    static let holidays: SampleCalendar = ("Holidays", .init(red: 0.65, green: 0.35, blue: 0.85))

    /// Events around the sample blocks: a long one beside the done and missed
    /// blocks, one running now, two overlapping, a free one, and more all-day
    /// events than the row shows at once. Relative to `now`, like the blocks.
    static func events(now: Date) -> [CalendarEvent] {
        let anchor = anchorMinute(now: now)
        return [
            event("Offsite prep", on: now, start: anchor - 270, minutes: 180),
            event("Standup", on: now, start: anchor - 30, minutes: 30),
            event("Dentist", calendar: home, on: now, start: anchor + 60, minutes: 60),
            event("Design review", on: now, start: anchor + 75, minutes: 60),
            event("Lunch with Sam", calendar: home, on: now, start: anchor + 150, minutes: 60, availability: .free),
            allDayEvent("Founders' Day", calendar: holidays, on: now),
            allDayEvent("Team offsite", on: now),
            allDayEvent("Sam's visit", calendar: home, on: now),
        ]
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
            isAllDay: false, availability: availability
        )
    }

    static func allDayEvent(_ title: String, calendar: SampleCalendar = work, on day: Date) -> CalendarEvent {
        let interval = DayEvents.interval(of: day)
        return CalendarEvent(
            id: "\(title)@allDay", title: title, calendarTitle: calendar.title, calendarColor: calendar.color,
            start: interval.start, end: interval.end, isAllDay: true, availability: .free
        )
    }
}
#endif
