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
    /// The period's first day, as a `PeriodDay`: the date itself, apart from
    /// any time zone.
    var periodStart: Date = Date.distantPast
    var plannedAt: Date = Date.now

    /// `periodStart` is the start of the period's first day in `calendar`.
    init(horizon: Horizon, periodStart: Date, plannedAt: Date = .now, calendar: Calendar = .current) {
        horizonRaw = horizon.rawValue
        self.periodStart = PeriodDay.stored(periodStart, calendar: calendar)
        self.plannedAt = plannedAt
    }
}
