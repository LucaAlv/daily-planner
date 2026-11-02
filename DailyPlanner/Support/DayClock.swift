import Foundation
import Observation

/// The single source of truth for "today": the start of the current calendar day.
///
/// Views derive date-dependent state (backlog, today's blocks, unreviewed days)
/// from `today`, never from `Date.now`, so they redraw when the day changes.
/// `@Query` only re-runs when the store changes, not when the date does.
///
/// `refresh()` runs on `NSCalendarDayChanged` (midnight while running, and once
/// on wake if the device slept through it), on `NSSystemTimeZoneDidChange`, and
/// when the app returns to the foreground (see `DailyPlannerApp`), because a
/// suspended app gets no notifications and they come with no timeliness
/// guarantee. There's deliberately no timer: timers stop while the device sleeps.
@Observable
final class DayClock {
    /// Start of the current day, using `Calendar.current` like the models do,
    /// so the clock and `Block.day` always agree on day boundaries.
    private(set) var today: Date

    /// Start of the day after `today`: where the evening session plans, and
    /// where Review's Tomorrow outcome puts blocks. Derived from `today`, so it
    /// rolls over with it. Added by calendar day, never `+ 86400`, which is
    /// wrong across a DST change.
    var tomorrow: Date {
        Self.day(after: today, calendar: .current)
    }

    /// Start of the calendar day after the one containing `day`. Pure, so the
    /// DST tests can pass a fixed time zone instead of the machine's.
    static func day(after day: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day))!
    }

    private let now: () -> Date

    /// The current instant from the same injectable clock as `today`, so the
    /// now-line and "past" styling agree with the day in previews and tests.
    /// Not observed: read it inside a `TimelineView` to redraw as time passes.
    var currentDate: Date { now() }

    init(now: @escaping () -> Date = { .now }, notificationCenter: NotificationCenter = .default) {
        self.now = now
        today = Calendar.current.startOfDay(for: now())
        // The clock lives as long as the app, so the observers are never removed.
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange] {
            _ = notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // `queue: .main` guarantees the main thread, whoever posted.
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    /// Re-reads the date. Assigns only when the day changed, since Observation
    /// notifies on every assignment and a same-day foreground shouldn't
    /// invalidate every view.
    func refresh() {
        let start = Calendar.current.startOfDay(for: now())
        if start != today { today = start }
    }
}
