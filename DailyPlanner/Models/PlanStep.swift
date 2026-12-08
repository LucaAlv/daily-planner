import Foundation

/// What the Plan tab shows for its planned day P (today or tomorrow): the
/// unreviewed days, and where a review's carry-over outcome sends blocks.
/// Pure, so the hostless tests pin the wiring `PlanView` draws from.
struct PlanStep: Equatable {
    /// P, clamped to today or tomorrow.
    let plannedDay: CalendarDay
    /// Every unreviewed day before P, oldest first. Today counts only when P
    /// is tomorrow and the evening has started (`PlanDay.standard` for
    /// `evening` is tomorrow): a day still under way isn't reviewed just
    /// because tomorrow was picked early.
    let unreviewed: [CalendarDay]

    /// Where Review's carry-over outcome puts blocks: always P, never the
    /// reviewed day or the day after it.
    var carryTarget: CalendarDay { plannedDay }

    let isPlanningToday: Bool

    /// What the carry-over outcome reads: named by P.
    var carryTitle: String { isPlanningToday ? "Today" : "Tomorrow" }

    /// `evening` is the evening start in force.
    init(
        planDay: CalendarDay, now: Date, today: CalendarDay, blocks: [Block], reviews: [DayReview],
        evening: EveningTime, calendar: Calendar = .current
    ) {
        plannedDay = PlanDay.clamped(planDay, today: today)
        isPlanningToday = plannedDay == today
        let isEvening = PlanDay.standard(now: now, evening: evening, calendar: calendar) > today
        unreviewed = DayReview.unreviewedDays(
            blocks: blocks, reviews: reviews, today: today, includingToday: !isPlanningToday && isEvening
        )
    }
}
