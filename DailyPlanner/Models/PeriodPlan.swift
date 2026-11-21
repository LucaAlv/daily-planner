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
    /// The period's first day.
    var periodStart: Date = Date.distantPast
    var plannedAt: Date = Date.now

    init(horizon: Horizon, periodStart: Date, plannedAt: Date = .now) {
        horizonRaw = horizon.rawValue
        self.periodStart = periodStart
        self.plannedAt = plannedAt
    }
}
