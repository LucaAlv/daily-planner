import Foundation
import Testing

/// plan-calendar-events D7: what VoiceOver hears after Add to …, in `de_DE` so
/// times read "10:00" on any machine.
struct PlanAnnouncementTests {
    let de = Locale(identifier: "de_DE")

    var berlin: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }

    func date(_ hour: Int, _ minute: Int = 0) -> Date {
        berlin.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: hour, minute: minute))!
    }

    func event(_ id: String, _ start: Int, _ end: Int, availability: CalendarEvent.Availability = .busy) -> CalendarEvent {
        CalendarEvent(
            id: id, title: id, calendarTitle: "Work", calendarColor: nil,
            start: date(start / 60, start % 60), end: date(end / 60, end % 60), isAllDay: false, availability: availability
        )
    }

    func busy(_ events: CalendarEvent...) -> [DayEvents.Timed] {
        DayEvents(events: events, on: CalendarDay(year: 2026, month: 10, day: 30), hours: TimelineHours(start: 0, end: 24), calendar: berlin).busyTimed
    }

    func added(at start: Int = 600, minutes: Int = 60, day: String = "Tomorrow", _ busy: [DayEvents.Timed]) -> String {
        PlanAnnouncement.added(
            title: "Read chapter 4", dayName: day, start: start, minutes: minutes, busy: busy, locale: de
        )
    }

    @Test func saysWhereTheTaskWent() {
        #expect(added([]) == "Read chapter 4 added to Tomorrow at 10:00")
        #expect(added(day: "Today", []) == "Read chapter 4 added to Today at 10:00")
    }

    @Test func eventsThatDontOverlapAreNotNamed() {
        #expect(added(busy(event("Standup", 570, 600), event("Dentist", 660, 720))) == "Read chapter 4 added to Tomorrow at 10:00")
    }

    @Test func namesOneOverlappingEvent() {
        #expect(added(at: 960, busy(event("Design review", 930, 1020))) == "Read chapter 4 added to Tomorrow at 16:00, overlapping Design review")
    }

    @Test func namesTheFirstOfSeveral() {
        let events = busy(event("A", 600, 630), event("B", 615, 645), event("C", 630, 700))
        #expect(added(events) == "Read chapter 4 added to Tomorrow at 10:00, overlapping A and 2 more")
        #expect(PlanAnnouncement.overlap(start: 600, minutes: 60, busy: events) == ", overlapping A and 2 more")
    }

    @Test func sameStartNamesTheLongerThenTheLowerID() {
        #expect(PlanAnnouncement.overlap(start: 600, minutes: 30, busy: busy(event("short", 600, 630), event("long", 600, 700)))
            == ", overlapping long and 1 more")
        #expect(PlanAnnouncement.overlap(start: 600, minutes: 30, busy: busy(event("b", 600, 630), event("a", 600, 630)))
            == ", overlapping a and 1 more")
    }

    @Test func freeEventsAreNeverNamed() {
        #expect(added(busy(event("Gym", 600, 660, availability: .free))) == "Read chapter 4 added to Tomorrow at 10:00")
    }

    @Test func overlapIsEmptyWithoutAnOverlap() {
        #expect(PlanAnnouncement.overlap(start: 600, minutes: 30, busy: []) == "")
        // Touching isn't overlapping.
        #expect(PlanAnnouncement.overlap(start: 600, minutes: 30, busy: busy(event("a", 630, 660))) == "")
    }

    @Test func failureSaysWhetherItIsStillInTheBacklog() {
        #expect(PlanAnnouncement.couldntAdd(title: "Read chapter 4", stillInBacklog: true) == "Couldn't add Read chapter 4. It's still in the backlog.")
        #expect(PlanAnnouncement.couldntAdd(title: "Read chapter 4", stillInBacklog: false) == "Couldn't add Read chapter 4.")
    }

    /// anytime-blocks E15: an anytime add names no time.
    @Test func anytimeAddNamesTheDayAndNoTime() {
        #expect(PlanAnnouncement.addedAnytime(title: "Run", dayName: "Today") == "Run added to Today, anytime")
        #expect(PlanAnnouncement.addedAnytime(title: "Run", dayName: "Tomorrow") == "Run added to Tomorrow, anytime")
    }
}
