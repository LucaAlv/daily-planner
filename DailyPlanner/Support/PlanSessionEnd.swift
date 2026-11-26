import Foundation

/// The mark Done leaves on the Plan tab: the planned day P whose evening
/// session ended (`PlanView`, kept under `StoredDay.planSessionEndedKey`).
nonisolated enum PlanSessionEnd {
    /// The mark once P has changed to `newPlannedDay`: kept when it's for
    /// that day, cleared otherwise. A launch in the evening starts on today
    /// and only then applies tomorrow (`RootView`, `PlanActivation`), and
    /// that correction must not undo a session finished for tomorrow. A real
    /// new P (the evening flip, the morning after, a new evening start from
    /// Settings) is another day, so its session starts over, and so does
    /// coming back to the marked day after one.
    static func after(newPlannedDay: CalendarDay, endedOn: CalendarDay?) -> CalendarDay? {
        endedOn == newPlannedDay ? endedOn : nil
    }
}
