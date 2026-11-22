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
}
