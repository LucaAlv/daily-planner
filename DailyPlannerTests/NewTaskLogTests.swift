import Foundation
import SwiftData
import Testing

/// A fixed Europe/Berlin calendar, so the cases mean the same on any machine.
private let berlin: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
}()

@Suite("New task log default")
struct NewTaskLogDefaultTests {
    /// Monday 2026-11-30, an ordinary day.
    let day = CalendarDay(year: 2026, month: 11, day: 30)

    /// A Berlin wall-clock instant, `days` after `day`.
    func at(_ hour: Int, _ minute: Int = 0, days: Int = 0) -> Date {
        let midnight = berlin.date(from: DateComponents(year: 2026, month: 11, day: 30))!
        let date = berlin.date(byAdding: .day, value: days, to: midnight)!
        return berlin.date(bySettingHour: hour, minute: minute, second: 0, of: date)!
    }

    func log(_ start: Int, _ minutes: Int, on page: CalendarDay? = nil, today: CalendarDay? = nil, now: Date) -> Bool? {
        Todo.logDefault(
            day: page ?? day, startMinute: start, minutes: minutes, today: today ?? day, now: now, calendar: berlin
        )
    }

    @Test("No toggle on a later day")
    func laterDay() {
        #expect(log(9 * 60, 30, on: day.next, now: at(10)) == nil)
    }

    @Test("No toggle for a caller whose today is another day, as Plan's after midnight")
    func otherToday() {
        #expect(log(23 * 60, 30, today: day.next, now: at(0, 30, days: 1)) == nil)
    }

    @Test("No toggle for a slot starting at or after now")
    func startsLater() {
        #expect(log(10 * 60, 30, now: at(10)) == nil)
        #expect(log(10 * 60 + 15, 30, now: at(10, 5)) == nil)
    }

    @Test("Done by default once the slot has ended")
    func ended() {
        #expect(log(9 * 60, 30, now: at(11)) == true)
    }

    @Test("Done by default when it ends at the first line at or after now")
    func endsAtNextLine() {
        // Dragged at 9:58: 9:30 – 10:00 is just finishing.
        #expect(log(9 * 60 + 30, 30, now: at(9, 58)) == true)
    }

    @Test("Not done by default when it runs past the next line")
    func runsOn() {
        #expect(log(9 * 60 + 30, 60, now: at(9, 58)) == false)
        #expect(log(9 * 60 + 30, 45, now: at(10)) == false)
    }

    @Test("The night after midnight still logs on the evening's day")
    func nightAfterMidnight() {
        #expect(log(23 * 60 + 30, 30, now: at(0, 30, days: 1)) == true)
        #expect(log(24 * 60, 60, now: at(0, 30, days: 1)) == false)
        #expect(log(24 * 60 + 30, 30, now: at(0, 30, days: 1)) == nil)
    }

    @Test("No toggle while the clock is behind the day")
    func clockBehind() {
        #expect(log(9 * 60, 30, now: at(10, days: 2)) == nil)
    }
}

@Suite("Timeline instant")
struct TimelineInstantTests {
    func berlinDate(month: Int, day: Int, hour: Int, minute: Int = 0) -> Date {
        berlin.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test("A minute in the hour spring-forward skips is the next that exists")
    func skippedHour() {
        let day = CalendarDay(year: 2026, month: 3, day: 29)
        #expect(TimelineGeometry.instant(minute: 2 * 60 + 30, on: day, calendar: berlin)
            == berlinDate(month: 3, day: 29, hour: 3))
        #expect(TimelineGeometry.instant(minute: 10 * 60, on: day, calendar: berlin)
            == berlinDate(month: 3, day: 29, hour: 10))
    }

    // Value: protects=whole-day minutes land on a midnight (the rest == 0 path), as a log ending at midnight needs; fails_when=instant(minute:) adds a day too few or too many for 0 or 1440, or its early return drops the day offset; why_new=only 1470 was checked; seam=none; no_claim=DST at midnight
    @Test("Minutes from 1440 on are the next day's")
    func nextDay() {
        let day = CalendarDay(year: 2026, month: 11, day: 30)
        #expect(TimelineGeometry.instant(minute: 24 * 60 + 30, on: day, calendar: berlin)
            == berlinDate(month: 12, day: 1, hour: 0, minute: 30))
        #expect(TimelineGeometry.instant(minute: 0, on: day, calendar: berlin)
            == berlinDate(month: 11, day: 30, hour: 0))
        #expect(TimelineGeometry.instant(minute: 24 * 60, on: day, calendar: berlin)
            == berlinDate(month: 12, day: 1, hour: 0))
    }
}

@Suite("Create planned as a log")
struct CreatePlannedLogTests {
    let store: Store

    init() throws { store = try Store() }

    var today: CalendarDay { store.day(0) }

    func create(
        _ title: String = "Cleaned my room", on day: CalendarDay? = nil, start: Int, minutes: Int, done: Bool = true
    ) throws -> Block? {
        try Todo.createPlanned(
            title: title, on: day ?? today, startMinute: start, minutes: minutes, today: today, done: done,
            now: store.now, in: store.context
        )
    }

    @Test("A log is a done block with its range as the actual time, ending at its end")
    func logIsDone() throws {
        let block = try #require(try create(start: 9 * 60 + 30, minutes: 30))
        let end = TimelineGeometry.instant(minute: 10 * 60, on: today)
        #expect(block.outcome == .done)
        #expect(block.actualMinutes == 30)
        #expect(block.completedAt == end)
        #expect(block.todo?.completedAt == end)
        #expect(!block.isUndecided)
        let backlog = Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today)
        #expect(backlog.isEmpty)
    }

    @Test("A log still running at now is completed now")
    func completedAtNow() throws {
        // Store's now is noon.
        let block = try #require(try create(start: 11 * 60 + 30, minutes: 60))
        #expect(block.completedAt == store.now)
        #expect(block.actualMinutes == 60)
    }

    @Test("A log for a slot at or after now, or on a later day, writes nothing")
    func refusesLaterSlots() throws {
        #expect(try create(start: 12 * 60, minutes: 30) == nil)
        #expect(try create(start: 13 * 60, minutes: 30) == nil)
        #expect(try create(on: store.day(1), start: 9 * 60, minutes: 30) == nil)
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }

    // Value: protects=a log needs now on the day or in its night; fails_when=createPlanned's done guard drops the minute(of:on:) nil check, so a clock off the day logs work; why_new=refusesLaterSlots keeps now on the day; seam=none; no_claim=plans (done: false), which don't read now
    @Test("A log while the clock is off the day writes nothing")
    func refusesClockOffDay() throws {
        for now in [store.instant(2), store.instant(-1)] {
            let block = try Todo.createPlanned(
                title: "Stale", on: today, startMinute: 9 * 60, minutes: 30, today: today, done: true,
                now: now, calendar: .localGregorian, in: store.context
            )
            #expect(block == nil)
        }
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }

    // Value: protects=a log in the night after midnight stays on the evening's day and completes at the right instant, and the night's now still bounds it; fails_when=the done guard compares now's calendar day to the page's, the end instant ignores minutes past 1440, or the night guard accepts a start at or after now's minute 1470 (`<=`, or a check that only runs before midnight); why_new=every log case runs at noon, and refusesLaterSlots refuses only before midnight; seam=none; no_claim=a log made after the day start (6:00), which the Timeline puts on the new day
    @Test("A log in the night after midnight ends on the next calendar day; one at or after now writes nothing")
    func logsAfterMidnight() throws {
        let calendar = Calendar.localGregorian
        let night = calendar.date(bySettingHour: 0, minute: 30, second: 0, of: store.day(1).start(in: calendar))!
        func log(_ title: String, start: Int, minutes: Int) throws -> Block {
            try #require(try Todo.createPlanned(
                title: title, on: today, startMinute: start, minutes: minutes, today: today, done: true,
                now: night, calendar: calendar, in: store.context
            ))
        }
        let film = try log("Film", start: 23 * 60, minutes: 60)
        #expect(film.day == today)
        #expect(film.completedAt == store.day(1).start(in: calendar))
        let dishes = try log("Dishes", start: 24 * 60, minutes: 45)
        #expect(dishes.completedAt == night)
        #expect(dishes.actualMinutes == 45)
        // Now is minute 1470: a start there or later hasn't begun.
        for start in [24 * 60 + 30, 24 * 60 + 45] {
            let refused = try Todo.createPlanned(
                title: "Sleep", on: today, startMinute: start, minutes: 30, today: today, done: true,
                now: night, calendar: calendar, in: store.context
            )
            #expect(refused == nil)
        }
        #expect(try store.fetch(FetchDescriptor<Todo>()).count == 2)
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 2)
    }

    @Test("A log made after today's review doesn't reopen the day; a plan in the past does")
    func logKeepsReviewedDay() throws {
        store.review(day: 0)
        _ = try create(start: 9 * 60, minutes: 30)
        func due() throws -> [CalendarDay] {
            DayReview.unreviewedDays(
                blocks: try store.fetch(), reviews: try store.fetch(), today: today, includingToday: true
            )
        }
        #expect(try due().isEmpty)
        _ = try create("Missed call", start: 10 * 60, minutes: 30, done: false)
        #expect(try due() == [today])
    }
}
