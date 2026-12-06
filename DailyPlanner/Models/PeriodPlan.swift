import Foundation
import SwiftData

/// Marks a goal week or month as planned: its goals were set, or setting them
/// was skipped. The weekly session shows its pages for a period without one,
/// as `DayReview` does for days. A model rather than a setting, so it syncs
/// with the goals it's about.
@Model
final class PeriodPlan {
    /// Raw `Horizon`: week or month. A literal, as the model macro wants
    /// for a default.
    var horizonRaw: String = "week"
    /// The period's first day, as a `CalendarDay` number; see `periodStart`.
    var periodStartNumber: Int = 0
    var plannedAt: Date = Date.now

    init(horizon: Horizon, periodStart: CalendarDay, plannedAt: Date = .now) {
        horizonRaw = horizon.rawValue
        periodStartNumber = periodStart.number
        self.plannedAt = plannedAt
    }

    var periodStart: CalendarDay {
        get { CalendarDay(number: periodStartNumber) }
        set { periodStartNumber = newValue.number }
    }

    /// What the plan marks as planned, read now.
    var planned: PlannedPeriod {
        PlannedPeriod(horizonRaw: horizonRaw, periodStart: periodStart)
    }
}

/// A `PeriodPlan`'s period as a value, for a view that keeps plans between
/// fetches (`FetchedPlans`): a plan an iCloud sign-out purges from the store
/// can trap on its first unread value (`isGone`), a value never does.
nonisolated struct PlannedPeriod: Hashable, Sendable {
    /// Raw `Horizon`, as `PeriodPlan` stores it.
    var horizonRaw: String
    var periodStart: CalendarDay

    init(horizon: Horizon, periodStart: CalendarDay) {
        self.init(horizonRaw: horizon.rawValue, periodStart: periodStart)
    }

    init(horizonRaw: String, periodStart: CalendarDay) {
        self.horizonRaw = horizonRaw
        self.periodStart = periodStart
    }
}
