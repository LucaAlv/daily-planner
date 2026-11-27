import Foundation
import Observation

/// The single source of truth for "today": the current calendar day.
///
/// Views derive date-dependent state (backlog, today's blocks, unreviewed days)
/// from `today`, never from `Date.now`, so they redraw when the day changes.
/// `@Query` only re-runs when the store changes, not when the date does.
///
/// `refresh()` runs on `NSCalendarDayChanged` (midnight while running, and once
/// on wake if the device slept through it), on `NSSystemTimeZoneDidChange`, on
/// a defaults change (a new day start), when the app returns to the
/// foreground (see `DailyPlannerApp`), because a suspended app gets no
/// notifications and they come with no timeliness guarantee, and at the day
/// start, for `timelineToday`, from a sleeping task rather than a timer,
/// since timers stop while the device sleeps.
@Observable
final class DayClock {
    /// The current day in `Calendar.current`'s time zone. A `CalendarDay`,
    /// like `Block.day`, so the two compare as dates whatever the zone.
    private(set) var today: CalendarDay

    /// The Timeline's today: the day whose 24 hours (`TimelineHours`, from
    /// the day start in Settings) hold now. Until the day start the night
    /// still belongs to the day before, so at 00:30 the Timeline stays on
    /// the evening's day, with the now-line in its late hours. Only the
    /// timeline follows it: Plan, Review and the reminders turn at midnight
    /// (`today`).
    private(set) var timelineToday: CalendarDay

    /// The day after `today`: where the evening session plans, and where
    /// Review's Tomorrow outcome puts blocks. Derived from `today`, so it
    /// rolls over with it.
    var tomorrow: CalendarDay { today.next }

    /// The zone `today` was read in. Stored days don't depend on it, but a
    /// view that turns a day into an instant (Recently Completed's window
    /// start) reads it, so it rebuilds when the zone changes on the same date.
    private(set) var timeZone: TimeZone

    private let now: () -> Date
    private let calendar: () -> Calendar
    private let dayStartHour: () -> Int
    /// Wakes `refresh` at the next day start, when `timelineToday` turns
    /// without a calendar-day notification. `Task.sleep` counts time asleep,
    /// so after a night in sleep it fires right away on wake.
    private var rollover: Task<Void, Never>?

    /// The current instant from the same injectable clock as `today`, so the
    /// now-line and "past" styling agree with the day in previews and tests.
    /// Not observed: read it inside a `TimelineView` to redraw as time passes.
    var currentDate: Date { now() }

    init(
        now: @escaping () -> Date = { .now },
        calendar: @escaping () -> Calendar = { .current },
        dayStartHour: @escaping () -> Int = { TimelineHours.stored().start },
        notificationCenter: NotificationCenter = .default
    ) {
        self.now = now
        self.calendar = calendar
        self.dayStartHour = dayStartHour
        let current = calendar()
        today = CalendarDay(now(), calendar: current)
        timelineToday = TimelineHours.day(startingAt: dayStartHour()).day(containing: now(), calendar: current)
        timeZone = current.timeZone
        scheduleRollover()
        // The clock lives as long as the app, so the observers are never removed.
        // `UserDefaults.didChangeNotification` brings in a new day start from Settings.
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange, UserDefaults.didChangeNotification] {
            _ = notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // `queue: .main` guarantees the main thread, whoever posted.
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    /// Re-reads the date and zone. Assigns each only when it changed, since
    /// Observation notifies on every assignment and a same-day foreground
    /// shouldn't invalidate every view. A zone change that keeps the date
    /// leaves `today` alone (stored days are dates, not instants) and updates
    /// `timeZone` only.
    func refresh() {
        let current = calendar()
        let day = CalendarDay(now(), calendar: current)
        if current.timeZone != timeZone { timeZone = current.timeZone }
        if day != today { today = day }
        let timelineDay = TimelineHours.day(startingAt: dayStartHour()).day(containing: now(), calendar: current)
        if timelineDay != timelineToday {
            timelineToday = timelineDay
            scheduleRollover()
        }
    }

    /// Sleeps until the next day start, then refreshes. A second's slack, so
    /// it wakes after the boundary, not just before it.
    private func scheduleRollover() {
        rollover?.cancel()
        let current = calendar()
        let hours = TimelineHours.day(startingAt: dayStartHour())
        let date = now()
        let nextDay = hours.day(containing: date, calendar: current).next
        guard let boundary = current.date(
            bySettingHour: hours.start, minute: 0, second: 1, of: nextDay.start(in: current)
        ) else { return }
        let wait = boundary.timeIntervalSince(date)
        guard wait > 0 else { return }
        rollover = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }
}

// MARK: - Debug clock

extension DayClock {
    /// The DEBUG `-clockTime HH:mm` launch argument as minutes after midnight:
    /// two digits each, hour 0–23 and minute 0–59, else nil.
    nonisolated static func clockTime(parsing string: String) -> Int? {
        let parts = string.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy({ $0.count == 2 && $0.allSatisfy(\.isASCII) }),
              let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute)
        else { return nil }
        return hour * 60 + minute
    }

    /// The debug clock's reading of the real `date`: moved by `days` calendar
    /// days (`-clockOffsetDays`), then by `minutes`, which keeps its seconds.
    nonisolated static func shifted(_ date: Date, days: Int, minutes: Int, calendar: Calendar) -> Date {
        let moved = calendar.date(byAdding: .day, value: days, to: date) ?? date
        return moved.addingTimeInterval(TimeInterval(minutes) * 60)
    }

    /// Whole minutes that move `launch` to the wall-clock time `clockTime` on
    /// its own day, keeping its seconds, so `TimelineView(.everyMinute)` ticks
    /// still line up. Measured between real instants, so it holds on a DST
    /// day. Pass `launch` already moved by `-clockOffsetDays`.
    nonisolated static func minutes(toClockTime clockTime: Int, from launch: Date, calendar: Calendar) -> Int {
        let second = calendar.component(.second, from: launch)
        guard let target = calendar.date(
            bySettingHour: clockTime / 60, minute: clockTime % 60, second: second, of: launch
        ) else { return 0 }
        return Int((target.timeIntervalSince(launch) / 60).rounded())
    }
}
