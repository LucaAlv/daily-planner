import Foundation

/// What `RootView` keeps for the Plan tab, and what each event does to it, as
/// a pure function so the hostless tests reach every entry point: `RootView`
/// assigns what `applying` returns, so a forgotten assignment can't hide in one
/// of several callers.
///
/// - `planDay` is P, the day the tab plans.
/// - `appliedStandard` is the standard day last applied to P (nil before the
///   first activation). P follows the standard day only when that changed, so a
///   side picked by hand survives an activation (`PlanDay.resolved`).
/// - `appliedEvening` is the evening start P and review eligibility use (nil
///   before the first activation, when the stored start is read instead). It
///   moves only on an event, so a start changed in Settings neither flips P nor
///   pulls a review open behind the iOS sheet away until Settings closes (or
///   the next activation).
/// - `sessionOpenedAt` is the instant of the last evening reminder tap (nil
///   if none): `PlanStep` ignores a skip made before it.
nonisolated struct PlanActivation: Equatable, Sendable {
    var planDay: Date
    var appliedStandard: Date?
    var appliedEvening: EveningTime?
    var sessionOpenedAt: Date?

    init(
        planDay: Date, appliedStandard: Date? = nil, appliedEvening: EveningTime? = nil,
        sessionOpenedAt: Date? = nil
    ) {
        self.planDay = planDay
        self.appliedStandard = appliedStandard
        self.appliedEvening = appliedEvening
        self.sessionOpenedAt = sessionOpenedAt
    }

    enum Event: Equatable, Sendable {
        /// A launch, or a return to the foreground.
        case activate
        /// Settings closed: the sheet on iOS, the window on the Mac.
        case settingsClosed
        /// The evening reminder was tapped.
        case tap
    }

    /// The state after `event`, given the evening start stored in Settings.
    ///
    /// `activate` and `settingsClosed` apply the stored start and let P follow
    /// the standard day by the normal rule. `settingsClosed` does nothing when
    /// the start didn't change (also if the evening passed while Settings was
    /// open: opened at 17:55 and closed at 18:05 must not flip P mid-use), and
    /// nothing before the first activation, which applies everything itself.
    ///
    /// `tap` puts P on the standard day for this moment, even over a side
    /// picked by hand, and records that day as applied, so the next
    /// activation doesn't undo it. It also stamps `sessionOpenedAt`. At the
    /// reminder minute the standard day is tomorrow; a tap left in
    /// Notification Center until the next morning gets that morning's, today.
    /// Because it sets what an activation would resolve to, the two commute.
    func applying(
        _ event: Event, stored: EveningTime, now: Date, calendar: Calendar = .current
    ) -> PlanActivation {
        var result = self
        switch event {
        case .tap:
            let standard = PlanDay.standard(now: now, evening: stored, calendar: calendar)
            result.planDay = standard
            result.appliedStandard = standard
            result.appliedEvening = stored
            result.sessionOpenedAt = now
            return result
        case .settingsClosed:
            if appliedEvening == nil || appliedEvening == stored { return self }
        case .activate:
            break
        }
        result.planDay = PlanDay.resolved(
            current: appliedStandard == nil ? nil : planDay, lastStandard: appliedStandard, now: now,
            evening: stored, calendar: calendar
        )
        result.appliedStandard = PlanDay.standard(now: now, evening: stored, calendar: calendar)
        result.appliedEvening = stored
        return result
    }
}
