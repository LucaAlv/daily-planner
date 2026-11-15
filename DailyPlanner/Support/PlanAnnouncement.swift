import Foundation

/// What VoiceOver hears after Add to … and Add to … (Anytime) on Plan
/// (plan-calendar-events D7, anytime-blocks E15). Strings only, so the
/// hostless tests cover them; `PlanDayView` posts them. Drops stay silent.
nonisolated enum PlanAnnouncement {
    /// "Read chapter 4 added to Tomorrow at 10:00", ending with `overlap(…)`.
    /// `dayName` is "Today" or "Tomorrow"; `busy` is `DayEvents.busyTimed`.
    static func added(
        title: String, dayName: String, start: Int, minutes: Int, busy: [DayEvents.Timed],
        locale: Locale = .current
    ) -> String {
        let time = TimelineHours.label(forMinute: start, locale: locale)
        return "\(title) added to \(dayName) at \(time)" + overlap(start: start, minutes: minutes, busy: busy)
    }

    /// "Water the plants added to Tomorrow, anytime": an anytime block has no
    /// time to name, and overlaps nothing.
    static func addedAnytime(title: String, dayName: String) -> String {
        "\(title) added to \(dayName), anytime"
    }

    /// ", overlapping Design review" when the block lands on busy events, and
    /// " and 2 more" after the first of several; empty when it overlaps none.
    /// `busy` must be in `busyTimed` order (start, then longer first, then id),
    /// so the one named is the first overlapping event in that order.
    static func overlap(start: Int, minutes: Int, busy: [DayEvents.Timed]) -> String {
        let block = start..<BlockLength.end(start: start, minutes: minutes)
        let overlapping = busy.filter { $0.span.overlaps(block) }
        guard let first = overlapping.first else { return "" }
        let more = overlapping.count - 1
        return ", overlapping \(first.event.title)" + (more > 0 ? " and \(more) more" : "")
    }

    /// For an add that didn't happen: `stillInBacklog` says whether the task
    /// can simply be added again (a rolled-back save) or was planned or closed
    /// meanwhile.
    static func couldntAdd(title: String, stillInBacklog: Bool) -> String {
        "Couldn't add \(title)." + (stillInBacklog ? " It's still in the backlog." : "")
    }
}
