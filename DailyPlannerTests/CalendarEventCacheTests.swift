import Foundation
import Testing

@Suite("Calendar event cache")
struct CalendarEventCacheTests {
    let a = Date(timeIntervalSinceReferenceDate: 0)
    let b = Date(timeIntervalSinceReferenceDate: 86_400)
    let c = Date(timeIntervalSinceReferenceDate: 2 * 86_400)

    func event(_ id: String) -> CalendarEvent {
        CalendarEvent(
            id: id, title: id, calendarTitle: "Work", calendarColor: nil,
            start: a, end: a.addingTimeInterval(3600), isAllDay: false, availability: .busy
        )
    }

    @Test func aStoredDayIsReturnedAndAnUnknownOneIsNil() {
        var cache = CalendarEventCache(capacity: 2)
        cache.store([event("x")], on: a)
        #expect(cache.events(on: a) == [event("x")])
        #expect(cache.events(on: b) == nil)
    }

    @Test func aThirdDayDropsTheLeastRecentlyUsed() {
        var cache = CalendarEventCache(capacity: 2)
        cache.store([], on: a)
        cache.store([], on: b)
        _ = cache.events(on: a)
        cache.store([], on: c)
        #expect(cache.events(on: b) == nil)
        #expect(cache.events(on: a) != nil)
        #expect(cache.events(on: c) != nil)
    }

    /// An LRU that queued A twice would drop it instead of B.
    @Test func storingACachedDayAgainKeepsTheOtherDay() {
        var cache = CalendarEventCache(capacity: 2)
        cache.store([], on: a)
        cache.store([], on: b)
        cache.store([event("new")], on: a)
        #expect(cache.events(on: b) != nil)
        #expect(cache.events(on: a) == [event("new")])
    }

    @Test func storingMarksTheDayUsed() {
        var cache = CalendarEventCache(capacity: 2)
        cache.store([], on: a)
        cache.store([], on: b)
        cache.store([event("new")], on: a)
        cache.store([], on: c)
        // B was the least recently used, since A was stored again.
        #expect(cache.events(on: b) == nil)
        #expect(cache.events(on: a) == [event("new")])
    }

    @Test func removeAllEmptiesIt() {
        var cache = CalendarEventCache(capacity: 2)
        cache.store([], on: a)
        cache.store([], on: b)
        cache.removeAll()
        #expect(cache.events(on: a) == nil)
        #expect(cache.events(on: b) == nil)
    }

    @Test func anEmptyDayIsAHit() {
        var cache = CalendarEventCache(capacity: 2)
        cache.store([], on: a)
        #expect(cache.events(on: a) == [])
    }

    @Test func refetchAllAsksOnlyForCachedDaysAndSaysWhetherAnythingChanged() {
        var cache = CalendarEventCache(capacity: 2)
        cache.store([event("x")], on: a)
        cache.store([], on: b)
        var asked: [Date] = []
        let unchanged = cache.refetchAll { day in
            asked.append(day)
            return day == a ? [event("x")] : []
        }
        #expect(!unchanged)
        #expect(Set(asked) == [a, b])
        #expect(asked.count == 2)

        let changed = cache.refetchAll { day in day == a ? [event("x"), event("y")] : [] }
        #expect(changed)
        #expect(cache.events(on: a) == [event("x"), event("y")])
    }

    /// A refetch isn't a read: B stays the next to go.
    @Test func refetchAllKeepsWhichDayGoesNext() {
        var cache = CalendarEventCache(capacity: 2)
        cache.store([], on: a)
        cache.store([], on: b)
        _ = cache.events(on: a)
        _ = cache.refetchAll { _ in [] }
        cache.store([], on: c)
        #expect(cache.events(on: b) == nil)
        #expect(cache.events(on: a) != nil)
    }
}
