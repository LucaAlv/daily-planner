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
/// - `appliedWeekly` is the Weekly Goals setting the session uses (nil before
///   the first activation). Like the evening start it moves only on an event,
///   so a planning day changed in Settings doesn't swap the pages of a session
///   open behind it.
/// - `sessionOpenedAt` is the instant the evening session was last opened (a
///   reminder tap or the Open Evening Session intent; nil if none): a change
///   sends a Plan session that has ended back to its intro (`PlanView`'s
///   `onChange(of: sessionOpenedAt)`).
nonisolated struct PlanActivation: Equatable, Sendable {
    var planDay: CalendarDay
    var appliedStandard: CalendarDay?
    var appliedEvening: EveningTime?
    var appliedWeekly: WeeklyPlanning?
    var sessionOpenedAt: Date?

    init(
        planDay: CalendarDay, appliedStandard: CalendarDay? = nil, appliedEvening: EveningTime? = nil,
        appliedWeekly: WeeklyPlanning? = nil, sessionOpenedAt: Date? = nil
    ) {
        self.planDay = planDay
        self.appliedStandard = appliedStandard
        self.appliedEvening = appliedEvening
        self.appliedWeekly = appliedWeekly
        self.sessionOpenedAt = sessionOpenedAt
    }

    enum Event: Equatable, Sendable {
        /// A launch, or a return to the foreground.
        case activate
        /// Settings closed: the sheet on iOS, the window on the Mac.
        case settingsClosed
        /// The evening session was opened: the reminder tapped, or the Open
        /// Evening Session intent.
        case tap
    }

    /// The state after `event`, given the evening start and the Weekly Goals
    /// setting stored in Settings. Every event that applies anything applies
    /// `weekly`.
    ///
    /// `activate` and `settingsClosed` apply the stored start and let P follow
    /// the standard day by the normal rule. `settingsClosed` leaves P alone
    /// when the start didn't change (also if the evening passed while Settings
    /// was open: opened at 17:55 and closed at 18:05 must not flip P mid-use),
    /// and does nothing before the first activation, which applies everything
    /// itself.
    ///
    /// `tap` puts P on the standard day for this moment, even over a side
    /// picked by hand, and records that day as applied, so the next
    /// activation doesn't undo it. It also stamps `sessionOpenedAt`. At the
    /// reminder minute the standard day is tomorrow; a tap left in
    /// Notification Center until the next morning gets that morning's, today.
    /// Because it sets what an activation would resolve to, the two commute.
    func applying(
        _ event: Event, stored: EveningTime, weekly: WeeklyPlanning, now: Date, calendar: Calendar = .current
    ) -> PlanActivation {
        var result = self
        switch event {
        case .tap:
            let standard = PlanDay.standard(now: now, evening: stored, calendar: calendar)
            result.planDay = standard
            result.appliedStandard = standard
            result.appliedEvening = stored
            result.appliedWeekly = weekly
            result.sessionOpenedAt = now
            return result
        case .settingsClosed:
            if appliedEvening == nil { return self }
            if appliedEvening == stored {
                result.appliedWeekly = weekly
                return result
            }
        case .activate:
            break
        }
        result.appliedWeekly = weekly
        result.planDay = PlanDay.resolved(
            current: appliedStandard == nil ? nil : planDay, lastStandard: appliedStandard, now: now,
            evening: stored, calendar: calendar
        )
        result.appliedStandard = PlanDay.standard(now: now, evening: stored, calendar: calendar)
        result.appliedEvening = stored
        return result
    }
}
