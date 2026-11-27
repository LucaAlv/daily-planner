import Foundation
import Testing

@Suite("Calendar events")
struct CalendarEventTests {
    /// A fixed Europe/Berlin calendar, so the DST cases mean something on any
    /// machine. Normal day: Friday 2026-10-30.
    let berlin: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    /// A Berlin wall-clock instant.
    func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, month: Int = 10) -> Date {
        berlin.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    /// An instant at a fixed UTC offset, for the repeated hour on the fall-back
    /// day, which wall-clock components can't pick.
    func date(_ day: Int, _ hour: Int, _ minute: Int, offsetHours: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: offsetHours * 3600)!
        return calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
    }

    func event(
        _ id: String, _ start: Date, _ end: Date, allDay: Bool = false, title: String? = nil,
        availability: CalendarEvent.Availability = .busy
    ) -> CalendarEvent {
        CalendarEvent(
            id: id, title: title ?? id, calendarTitle: "Work", calendarColor: nil,
            start: start, end: end, isAllDay: allDay, availability: availability
        )
    }

    /// A day of 2026, October unless given.
    func calendarDay(_ day: Int, month: Int = 10) -> CalendarDay {
        CalendarDay(year: 2026, month: month, day: day)
    }

    /// The day midnight to midnight, as before the day start existed.
    func day(_ day: Int, month: Int = 10, _ events: CalendarEvent...) -> DayEvents {
        DayEvents(events: events, on: calendarDay(day, month: month), hours: TimelineHours(start: 0, end: 24), calendar: berlin)
    }

    /// The default day: 6:00 to 6:00 the next morning.
    func night(_ day: Int, month: Int = 10, _ events: CalendarEvent...) -> DayEvents {
        DayEvents(events: events, on: calendarDay(day, month: month), hours: .default, calendar: berlin)
    }

    func spans(_ events: DayEvents) -> [Range<Int>] {
        events.timed.map(\.span)
    }

    // MARK: Timed events

    @Test func timedEventBecomesWallClockMinutes() {
        let result = day(30, event("a", date(30, 9, 15), date(30, 10)))
        #expect(spans(result) == [555..<600])
        #expect(result.allDay.isEmpty)
    }

    @Test func eventFromYesterdayStartsAtMidnight() {
        #expect(spans(day(30, event("a", date(29, 22), date(30, 1)))) == [0..<60])
    }

    @Test func eventIntoTomorrowEndsAtMidnight() {
        #expect(spans(day(30, event("a", date(30, 23), date(31, 2)))) == [1380..<1440])
    }

    /// The label still shows the real times, so the event keeps its dates.
    @Test func clippedEventKeepsItsRealTimes() {
        let late = event("a", date(29, 22), date(30, 1))
        #expect(day(30, late).timed.first?.event == late)
    }

    @Test func eventTouchingTheDayIsDropped() {
        let result = day(30, event("before", date(29, 23), date(30)), event("after", date(31), date(31, 1)))
        #expect(result == .empty)
    }

    /// `minute(of:)` of the next midnight is 0, so the end must come from `>=`.
    @Test func eventEndingAtMidnightFillsToTheEndOfTheDay() {
        #expect(spans(day(30, event("a", date(30, 23), date(31)))) == [1380..<1440])
        // 25-hour fall-back day.
        #expect(spans(day(25, event("b", date(25, 20), date(26)))) == [1200..<1440])
        // 23-hour spring-forward day.
        #expect(spans(day(29, month: 3, event("c", date(29, 20, month: 3), date(30, month: 3)))) == [1200..<1440])
    }

    @Test func zeroLengthEventGetsOneMinute() {
        #expect(spans(day(30, event("a", date(30, 10), date(30, 10)))) == [600..<601])
    }

    @Test func zeroLengthEventAtMidnightShowsOnItsOwnDay() {
        let midnight = event("a", date(30), date(30))
        #expect(spans(day(30, midnight)) == [0..<1])
        #expect(day(29, midnight) == .empty)
    }

    /// 2026-03-29: 01:30 CET to 03:30 CEST is one real hour but two on the wall.
    @Test func springForwardUsesWallClock() {
        let result = day(29, month: 3, event("a", date(29, 1, 30, month: 3), date(29, 3, 30, month: 3)))
        #expect(spans(result) == [90..<210])
    }

    /// 2026-10-25: 02:30 CEST to 02:15 CET runs backwards on the wall clock,
    /// so it takes its real 45 minutes from the start.
    @Test func fallBackRepeatedHourFallsBackToRealDuration() {
        let start = date(25, 2, 30, offsetHours: 2)
        let end = date(25, 2, 15, offsetHours: 1)
        #expect(end.timeIntervalSince(start) == 45 * 60)
        #expect(spans(day(25, event("a", start, end))) == [150..<195])
    }

    @Test func timedOrderIsStartThenLongerThenID() {
        let result = day(
            30,
            event("c", date(30, 9), date(30, 10)),
            event("b", date(30, 9), date(30, 10)),
            event("long", date(30, 9), date(30, 11)),
            event("early", date(30, 8), date(30, 8, 30))
        )
        #expect(result.timed.map(\.id) == ["early", "long", "b", "c"])
    }

    // MARK: All-day row

    @Test func allDayEventsGoToTheRow() {
        let single = event("single", date(30), date(31), allDay: true)
        let multi = event("multi", date(28), date(2, month: 11), allDay: true)
        let result = day(30, single, multi)
        #expect(result.timed.isEmpty)
        #expect(result.allDay.map(\.id) == ["multi", "single"])
    }

    /// EventKit's end for a one-day all-day event may be the next midnight or
    /// 23:59:59 on the day; either way it shows on its day only.
    @Test(arguments: [false, true])
    func allDayEventsAreDroppedOffTheirDays(endsAtLastSecond: Bool) {
        let end = endsAtLastSecond ? date(30, 23, 59).addingTimeInterval(59) : date(31)
        let holiday = event("holiday", date(30), end, allDay: true)
        #expect(day(30, holiday).allDay == [holiday])
        #expect(day(29, holiday) == .empty)
        #expect(day(31, holiday) == .empty)
    }

    /// Monday 09:00 to Wednesday 17:00: timed on its first and last days, in
    /// the row on Tuesday.
    @Test func wholeDayTimedEventGoesToTheRow() {
        let conference = event("conference", date(26, 9), date(28, 17))
        #expect(spans(day(26, conference)) == [540..<1440])
        #expect(day(26, conference).allDay.isEmpty)
        #expect(day(27, conference).timed.isEmpty)
        #expect(day(27, conference).allDay == [conference])
        #expect(spans(day(28, conference)) == [0..<1020])
    }

    @Test func allDayOrderIsStartThenTitleThenID() {
        let result = day(
            30,
            event("2", date(30), date(31), allDay: true, title: "Holiday"),
            event("1", date(30), date(31), allDay: true, title: "Holiday"),
            event("3", date(30), date(31), allDay: true, title: "Birthday"),
            event("4", date(29), date(31), allDay: true, title: "Trip")
        )
        #expect(result.allDay.map(\.id) == ["4", "3", "1", "2"])
    }

    // MARK: The day from its day start

    @Test func anEventAfterMidnightShowsInTheNightOfTheEveningBefore() {
        #expect(spans(night(30, event("a", date(31, 0, 30), date(31, 1, 30)))) == [1470..<1530])
    }

    @Test func anEventBeforeTheDayStartBelongsToTheDayBefore() {
        #expect(night(30, event("a", date(30, 5), date(30, 5, 30))).isEmpty)
        #expect(spans(night(29, event("a", date(30, 5), date(30, 5, 30)))) == [1740..<1770])
    }

    @Test func anEventAcrossTheDayStartIsClippedThere() {
        #expect(spans(night(30, event("a", date(30, 5), date(30, 7)))) == [360..<420])
        #expect(spans(night(30, event("b", date(31, 5), date(31, 7)))) == [1740..<1800])
    }

    /// The all-day row is the date's: the next day's all-day event doesn't
    /// show in the night before it.
    @Test func allDayEventsStayOnTheirOwnDate() {
        let result = night(
            30, event("today", date(30), date(31), allDay: true), event("tomorrow", date(31), date(1, month: 11), allDay: true)
        )
        #expect(result.allDay.map(\.id) == ["today"])
    }

    @Test func aTimedEventCoveringTheWholeDayGoesToTheRow() {
        let result = night(30, event("a", date(30, 5), date(31, 7)))
        #expect(result.timed.isEmpty)
        #expect(result.allDay.map(\.id) == ["a"])
    }

    /// 25 October 2026 falls back at 03:00: the night of the 24th still reads
    /// wall-clock times.
    @Test func theNightOfTheFallBackReadsWallClock() {
        #expect(spans(night(24, event("a", date(25, 4), date(25, 5)))) == [1680..<1740])
    }

    @Test func theDaysIntervalRunsFromItsStartToTheNextMorning() {
        let interval = DayEvents.interval(of: calendarDay(30), hours: .default, calendar: berlin)
        #expect(interval.start == date(30, 6))
        #expect(interval.end == date(31, 6))
    }

    // MARK: Day interval

    @Test func intervalIsLocalMidnightToMidnight() {
        let normal = DayEvents.interval(of: calendarDay(30), calendar: berlin)
        #expect(normal.start == date(30))
        #expect(normal.end == date(31))
        #expect(normal.duration == 24 * 3600)
        #expect(DayEvents.interval(of: calendarDay(29, month: 3), calendar: berlin).duration == 23 * 3600)
        #expect(DayEvents.interval(of: calendarDay(25), calendar: berlin).duration == 25 * 3600)
    }

    @Test func noEventsAreEmpty() {
        #expect(day(30) == .empty)
        #expect(DayEvents.empty.isEmpty)
        #expect(!day(30, event("a", date(30, 9), date(30, 10))).isEmpty)
    }
    // MARK: All-day days

    @Test func oneDayAllDayEventEndingAtNextMidnightIsOneDay() {
        let days = event("a", date(30), date(31), allDay: true).allDayDays(calendar: berlin)
        #expect(days.count == 1)
        #expect(days.first == date(30))
        #expect(days.last == date(30))
    }

    @Test func oneDayAllDayEventEndingAt235959IsOneDay() {
        let end = date(31).addingTimeInterval(-1)
        let days = event("a", date(30), end, allDay: true).allDayDays(calendar: berlin)
        #expect(days.count == 1)
        #expect(days.last == date(30))
    }

    @Test func threeDayAllDayEventIsThreeDays() {
        #expect(event("a", date(28), date(31), allDay: true).allDayDays(calendar: berlin).count == 3)
        let end = date(31).addingTimeInterval(-1)
        let days = event("a", date(28), end, allDay: true).allDayDays(calendar: berlin)
        #expect(days.count == 3)
        #expect(days.first == date(28))
        #expect(days.last == date(30))
    }

    @Test func zeroLengthEventIsOneDay() {
        #expect(event("a", date(30), date(30), allDay: true).allDayDays(calendar: berlin).count == 1)
    }

    // MARK: Links in notes

    @Test func urlInNotesBecomesALink() {
        let notes = EventLinks.attributed("Join at https://meet.example.com/abc today")
        let links = notes.runs.compactMap { run in run.link.map { (String(notes[run.range].characters), $0) } }
        #expect(links.count == 1)
        #expect(links.first?.0 == "https://meet.example.com/abc")
        #expect(links.first?.1 == URL(string: "https://meet.example.com/abc"))
        #expect(String(notes.characters) == "Join at https://meet.example.com/abc today")
    }

    @Test func notesWithoutALinkStayPlain() {
        let notes = EventLinks.attributed("Bring the slides")
        #expect(notes.runs.allSatisfy { $0.link == nil })
        #expect(String(notes.characters) == "Bring the slides")
    }

    @Test func detailsAreCompared() {
        let plain = event("a", date(30, 9), date(30, 10))
        var moved = plain
        moved.location = "Room 2"
        #expect(plain != moved)
    }

    // MARK: Busy time (plan-calendar-events D3)

    @Test func busyTimedEventCountsItsSpanAndFreeDoesnt() {
        let result = day(
            30,
            event("busy", date(30, 9), date(30, 10)),
            event("free", date(30, 11), date(30, 12), availability: .free)
        )
        #expect(result.busy == [540..<600])
        #expect(result.busyTimed.map(\.id) == ["busy"])
    }

    @Test(arguments: [CalendarEvent.Availability.busy, .tentative, .unavailable, .unknown])
    func nonFreeTimedEventsCount(availability: CalendarEvent.Availability) {
        #expect(day(30, event("a", date(30, 9), date(30, 10), availability: availability)).busy == [540..<600])
    }

    @Test func eventCrossingMidnightCountsOnBothDays() {
        let late = event("a", date(30, 22), date(31, 1))
        #expect(day(30, late).busy == [1320..<1440])
        #expect(day(31, late).busy == [0..<60])
    }

    /// What the lane draws is what counts: the conference's middle day is in
    /// the all-day row, so it doesn't count there.
    @Test(arguments: [CalendarEvent.Availability.busy, .free])
    func wholeDayTimedEventDoesntCount(availability: CalendarEvent.Availability) {
        let conference = event("conference", date(26, 9), date(28, 17), availability: availability)
        #expect(day(27, conference).busy.isEmpty)
        #expect(day(26, conference).busy == (availability == .busy ? [540..<1440] : []))
        #expect(day(28, conference).busy == (availability == .busy ? [0..<1020] : []))
    }

    @Test func zeroLengthEventDoesntCount() {
        let result = day(30, event("a", date(30, 10), date(30, 10)))
        #expect(spans(result) == [600..<601])
        #expect(result.busy.isEmpty)
    }

    @Test(arguments: [CalendarEvent.Availability.busy, .free, .tentative, .unavailable, .unknown], [false, true])
    func allDayEventsNeverCount(availability: CalendarEvent.Availability, endsAtLastSecond: Bool) {
        let end = endsAtLastSecond ? date(30, 23, 59).addingTimeInterval(59) : date(31)
        let result = day(30, event("a", date(30), end, allDay: true, availability: availability))
        #expect(result.allDay.count == 1)
        #expect(result.busy.isEmpty)
    }

    @Test func busySpansEqualTheLanesSpansOnTheSpringForwardDay() {
        let result = day(29, month: 3, event("a", date(29, 1, 30, month: 3), date(29, 3, 30, month: 3)))
        #expect(result.busy == spans(result))
        #expect(result.busy == [90..<210])
    }

    @Test func fallBackRepeatedHourCountsItsLaneSpan() {
        let start = date(25, 2, 30, offsetHours: 2)
        let end = date(25, 2, 15, offsetHours: 1)
        #expect(day(25, event("a", start, end)).busy == [150..<195])
    }

    // MARK: Capacity from events

    /// The same day as `SampleEvents` gives tomorrow (plan-calendar-events E5).
    private var sampleDay: DayEvents {
        day(
            30,
            event("standup", date(30, 9, 30), date(30, 10)),
            event("dentist", date(30, 11), date(30, 12)),
            event("review", date(30, 14), date(30, 15)),
            event("1:1", date(30, 14, 30), date(30, 15, 30)),
            event("gym", date(30, 7), date(30, 8), availability: .free),
            event("visit", date(30), date(31), allDay: true),
            event("holiday", date(30), date(31), allDay: true, availability: .unknown)
        )
    }

    @Test func eventsReduceFreeTime() {
        let all = DayCapacity(planned: [], counting: 6 * 60..<24 * 60, busy: sampleDay.busy)
        #expect(all.freeMinutes == 15 * 60)
        let working = DayCapacity(planned: [], counting: WorkingHours.default.counted(within: .default), busy: sampleDay.busy)
        #expect(working.freeMinutes == 6 * 60)
    }

    @Test func onTodayOnlyTheRestOfAMeetingCounts() {
        let meeting = day(30, event("a", date(30, 13, 30), date(30, 14, 30)))
        let capacity = DayCapacity(planned: [], counting: 6 * 60..<24 * 60, busy: meeting.busy, from: 14 * 60)
        #expect(capacity.freeMinutes == 10 * 60 - 30)
    }
}
