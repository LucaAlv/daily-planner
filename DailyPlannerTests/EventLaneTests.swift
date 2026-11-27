import Foundation
import Testing

@Suite("Event lane")
struct EventLaneTests {
    /// Timed events from (id, startMinute, endMinute) on 2026-10-30.
    func lane(_ events: [(String, Int, Int)], hours: TimelineHours = .default) -> EventLane {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let day = calendar.date(from: DateComponents(year: 2026, month: 10, day: 30))!
        let minute = { (minutes: Int) in day.addingTimeInterval(TimeInterval(minutes) * 60) }
        let timed = DayEvents(
            events: events.map {
                CalendarEvent(
                    id: $0.0, title: $0.0, calendarTitle: "Work", calendarColor: nil,
                    start: minute($0.1), end: minute($0.2), isAllDay: false, availability: .busy
                )
            },
            on: CalendarDay(year: 2026, month: 10, day: 30), hours: TimelineHours(start: 0, end: 24), calendar: calendar
        ).timed
        return EventLane(events: timed, hours: hours)
    }

    func slot(_ column: Int, of count: Int) -> BlockLayout.Slot {
        BlockLayout.Slot(column: column, columnCount: count)
    }

    @Test func noEventsLeaveTheWholeWidthToBlocks() {
        let empty = lane([])
        #expect(!empty.isReserved)
        let areas = empty.areas(width: 300, gap: 2)
        #expect(areas.blocks == EventLane.Area(x: 0, width: 300))
        #expect(areas.lane == nil)
    }

    /// Events are clipped to the hour range and never widen it, so one at
    /// 05:00 on a 6–24 range draws nothing and mustn't narrow the blocks.
    @Test func eventsOutsideTheHoursReserveNoLane() {
        let early = lane([("early", 5 * 60, 5 * 60 + 30), ("touching", 5 * 60 + 30, 6 * 60)])
        #expect(!early.isReserved)
        #expect(early.areas(width: 300, gap: 2).lane == nil)
    }

    @Test func aVisibleEventReservesTheTrailingLane() {
        let areas = lane([("meeting", 9 * 60, 10 * 60)]).areas(width: 300, gap: 2)
        #expect(areas.lane == EventLane.Area(x: 210, width: 90))
        #expect(areas.blocks == EventLane.Area(x: 0, width: 208))
    }

    @Test func laneWidthFollowsTheFraction() {
        let areas = lane([("meeting", 9 * 60, 10 * 60)]).areas(width: 400, gap: 0, widthFraction: 0.25)
        #expect(areas.lane == EventLane.Area(x: 300, width: 100))
        #expect(areas.blocks == EventLane.Area(x: 0, width: 300))
    }

    @Test func spansAreClippedToTheHours() {
        let result = lane([("a", 5 * 60, 7 * 60), ("b", 23 * 60, 24 * 60)], hours: TimelineHours(start: 6, end: 23))
        #expect(result.spans == ["a": 360..<420])
        #expect(result.slots == ["a": slot(0, of: 1)])
    }

    @Test func overlappingEventsSplitTheLane() {
        let result = lane([("a", 9 * 60, 10 * 60), ("b", 9 * 60 + 30, 11 * 60), ("c", 14 * 60, 15 * 60)])
        #expect(result.slots == ["a": slot(0, of: 2), "b": slot(1, of: 2), "c": slot(0, of: 1)])
    }

    @Test func touchingEventsShareAColumn() {
        let result = lane([("a", 9 * 60, 10 * 60), ("b", 10 * 60, 11 * 60)])
        #expect(result.slots == ["a": slot(0, of: 1), "b": slot(0, of: 1)])
    }

    /// "hidden" overlaps "visible" in real time, but only before the range
    /// starts, so it takes no column.
    @Test func columnsUseTheVisibleSpans() {
        let result = lane([("hidden", 5 * 60, 6 * 60), ("visible", 5 * 60 + 30, 7 * 60)])
        #expect(result.spans == ["visible": 360..<420])
        #expect(result.slots == ["visible": slot(0, of: 1)])
    }

    @Test func aNarrowWidthNeverGoesNegative() {
        let areas = lane([("meeting", 9 * 60, 10 * 60)]).areas(width: 2, gap: 8)
        #expect(areas.blocks.width == 0)
    }
}
