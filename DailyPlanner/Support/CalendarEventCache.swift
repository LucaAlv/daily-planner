import Foundation

/// The events of the last few dates fetched, least recently used out.
///
/// The app only ever shows two days at a time: today (the Timeline tab) and
/// the planned day (Plan, today or tomorrow), and each runs on into the next
/// morning, so it reads two dates: four by default. Fewer, and the two would
/// evict each other on every redraw; a dictionary that only grows would
/// refetch every day ever shown on each `EKEventStoreChanged`.
///
/// Keys are start-of-day instants, not `CalendarDay`s: the cache knows no
/// calendar, so callers pass the day's local midnight (`CalendarDay.start(in:)`),
/// and after a time zone change, which moves that window, a day misses. An empty day is a hit (`[]`, not
/// nil), so a weekend doesn't fetch on every redraw. Reading marks a day used,
/// which is why `events(on:)` mutates.
nonisolated struct CalendarEventCache: Sendable {
    let capacity: Int

    private var entries: [Date: [CalendarEvent]] = [:]
    /// Least recently used first.
    private var usage: [Date] = []

    init(capacity: Int = 4) {
        self.capacity = capacity
    }

    /// A cached day's events; marks the day used.
    mutating func events(on day: Date) -> [CalendarEvent]? {
        guard let events = entries[day] else { return nil }
        markUsed(day)
        return events
    }

    /// Caches a fetched day, replacing a cached one, and drops the least
    /// recently used day past `capacity`.
    mutating func store(_ events: [CalendarEvent], on day: Date) {
        entries[day] = events
        markUsed(day)
        while usage.count > capacity {
            entries[usage.removeFirst()] = nil
        }
    }

    /// Refetches every cached day through `fetch`, without changing which day
    /// goes next. True if any day's events changed.
    mutating func refetchAll(_ fetch: (Date) -> [CalendarEvent]) -> Bool {
        var changed = false
        for day in usage where replaceIfCached(fetch(day), on: day) {
            changed = true
        }
        return changed
    }

    mutating func removeAll() {
        entries = [:]
        usage = []
    }

    /// Replaces a refetched day without marking it used. True if it changed.
    private mutating func replaceIfCached(_ events: [CalendarEvent], on day: Date) -> Bool {
        guard let cached = entries[day], cached != events else { return false }
        entries[day] = events
        return true
    }

    private mutating func markUsed(_ day: Date) {
        usage.removeAll { $0 == day }
        usage.append(day)
    }
}
