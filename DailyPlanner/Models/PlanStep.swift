import Foundation

/// What the Plan tab shows for its planned day P (today or tomorrow): the
/// unreviewed days, the one under review if any, and where that review's
/// carry-over outcome sends blocks. Pure, so the hostless tests pin the wiring
/// `PlanView` draws from.
struct PlanStep: Equatable {
    /// P, clamped to today or tomorrow.
    let plannedDay: Date
    /// Every unreviewed day before P, oldest first. Today counts only when P
    /// is tomorrow and the evening has started (`PlanDay.standard` for
    /// `evening` is tomorrow): a day still under way isn't reviewed just
    /// because tomorrow was picked early.
    let unreviewed: [Date]
    /// The oldest unreviewed day, unless review was skipped today; nil on the
    /// planning step. A skip lasts the rest of the day it was made on.
    let reviewDay: Date?

    /// Where Review's carry-over outcome puts blocks: always P, never the
    /// reviewed day or the day after it.
    var carryTarget: Date { plannedDay }

    let isPlanningToday: Bool

    /// What the carry-over outcome reads: named by P.
    var carryTitle: String { isPlanningToday ? "Today" : "Tomorrow" }

    /// `evening` is the evening start in force, and `skippedAt` the instant
    /// "Skip to Plan" was pressed, if it was.
    init(
        planDay: Date, now: Date, today: Date, blocks: [Block], reviews: [DayReview], evening: EveningTime,
        skippedAt: Date?, calendar: Calendar = .current
    ) {
        let today = calendar.startOfDay(for: today)
        plannedDay = PlanDay.clamped(planDay, today: today, calendar: calendar)
        isPlanningToday = plannedDay == today
        let isEvening = PlanDay.standard(now: now, evening: evening, calendar: calendar) > today
        unreviewed = DayReview.unreviewedDays(
            blocks: blocks, reviews: reviews, today: today, includingToday: !isPlanningToday && isEvening
        )
        let skipped = skippedAt.map { calendar.startOfDay(for: $0) == today } ?? false
        reviewDay = skipped ? nil : unreviewed.first
    }
}
