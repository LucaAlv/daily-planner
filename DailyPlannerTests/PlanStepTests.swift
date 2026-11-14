import Foundation
import Testing

/// The Plan tab's wiring: which days it reviews and where the carry-over goes.
@Suite("Plan step")
struct PlanStepTests {
    let store: Store

    init() throws { store = try Store() }

    func startOfDay(_ offset: Int) -> Date {
        Calendar.current.startOfDay(for: store.day(offset))
    }

    /// `store.day(day)` at `hour:minute`.
    func at(_ hour: Int, _ minute: Int = 0, day: Int = 0) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: store.day(day))!
    }

    /// `today` is the offset of the clock's today from `store.day(0)`, and
    /// `now` is at `hour:minute` on it.
    func step(
        planDay: Int, hour: Int, minute: Int = 0, today: Int = 0, evening: EveningTime = .default,
        skippedAt: Date? = nil, sessionOpenedAt: Date? = nil
    ) throws -> PlanStep {
        PlanStep(
            planDay: store.day(planDay), now: at(hour, minute, day: today), today: startOfDay(today),
            blocks: try store.fetch(), reviews: try store.fetch(), evening: evening, skippedAt: skippedAt,
            sessionOpenedAt: sessionOpenedAt
        )
    }

    /// The bug PR #37's review caught: the carry target was the reviewed day.
    @Test(arguments: [(0, 9), (1, 9), (1, 20)] as [(Int, Int)])
    func carryTargetIsThePlannedDayNotTheReviewedDay(planDay: Int, hour: Int) throws {
        store.block(store.todo(), day: -1)
        let step = try step(planDay: planDay, hour: hour)
        #expect(step.reviewDay == startOfDay(-1))
        #expect(step.carryTarget == startOfDay(planDay))
        #expect(step.carryTarget != step.reviewDay)
        #expect(step.carryTitle == (planDay == 0 ? "Today" : "Tomorrow"))
    }

    /// Tomorrow picked before 18:00 doesn't review today, still under way.
    @Test func todayIsReviewedOnlyWhenPlanningTomorrowInTheEvening() throws {
        store.block(store.todo(), day: 0)
        #expect(try step(planDay: 1, hour: 20).unreviewed == [startOfDay(0)])
        #expect(try step(planDay: 1, hour: 10).unreviewed.isEmpty)
        #expect(try step(planDay: 0, hour: 10).unreviewed.isEmpty)
        #expect(try step(planDay: 0, hour: 20).unreviewed.isEmpty)
    }

    /// D1: today becomes reviewable at the evening start from Settings, to the
    /// minute.
    @Test func todayIsReviewableFromTheEveningStart() throws {
        store.block(store.todo(), day: 0)
        let nine = EveningTime(minuteOfDay: 21 * 60)
        #expect(try step(planDay: 1, hour: 20, minute: 59, evening: nine).unreviewed.isEmpty)
        #expect(try step(planDay: 1, hour: 21, minute: 0, evening: nine).unreviewed == [startOfDay(0)])
        // Under the default start the same minute is already evening.
        #expect(try step(planDay: 1, hour: 20, minute: 59).unreviewed == [startOfDay(0)])
    }

    @Test func skippingReviewShowsPlanningButKeepsTheDays() throws {
        store.block(store.todo(), day: -1)
        let step = try step(planDay: 0, hour: 9, skippedAt: at(9))
        #expect(step.reviewDay == nil)
        #expect(step.unreviewed == [startOfDay(-1)])
    }

    /// A skip lasts the rest of the day it was made on, whenever it was made:
    /// one pressed in the morning still hides review at 21:30.
    @Test func aSkipHidesReviewForTheRestOfTheDay() throws {
        store.block(store.todo(), day: 0)
        let evening = EveningTime(minuteOfDay: 21 * 60 + 30)
        let skipped = try step(planDay: 1, hour: 21, minute: 30, evening: evening, skippedAt: at(8))
        #expect(skipped.unreviewed == [startOfDay(0)])
        #expect(skipped.reviewDay == nil)
    }

    @Test func aSkipFromYesterdayDoesNotCount() throws {
        store.block(store.todo(), day: -1)
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: at(21))!
        #expect(try step(planDay: 0, hour: 9, skippedAt: yesterday).reviewDay == startOfDay(-1))
    }

    // MARK: The evening reminder's tap (E5)

    /// Today's review is up at 21:30 under a 21:30 start (P tomorrow); a skip
    /// and a tap at the given instants.
    func skipAndTap(skippedAt: Date, sessionOpenedAt: Date?) throws -> PlanStep {
        store.block(store.todo(), day: 0)
        return try step(
            planDay: 1, hour: 23, minute: 55, evening: EveningTime(minuteOfDay: 21 * 60 + 30),
            skippedAt: skippedAt, sessionOpenedAt: sessionOpenedAt
        )
    }

    /// A skip made before the tap doesn't count: the reminder opens review
    /// again, even after "Skip to Plan".
    @Test func aSkipBeforeTheTapDoesNotHideReview() throws {
        let step = try skipAndTap(skippedAt: at(21, 10), sessionOpenedAt: at(21, 30))
        #expect(step.reviewDay == startOfDay(0))
    }

    @Test func aSkipAfterTheTapHidesReview() throws {
        let step = try skipAndTap(skippedAt: at(21, 40), sessionOpenedAt: at(21, 30))
        #expect(step.reviewDay == nil)
        #expect(step.unreviewed == [startOfDay(0)])
    }

    @Test func aMorningSkipDoesNotSurviveAnEveningTap() throws {
        let step = try skipAndTap(skippedAt: at(8), sessionOpenedAt: at(21, 30))
        #expect(step.reviewDay == startOfDay(0))
    }

    /// "Not before": a skip at the tap's own instant counts.
    @Test func aSkipAtTheTapsInstantCounts() throws {
        let step = try skipAndTap(skippedAt: at(21, 30), sessionOpenedAt: at(21, 30))
        #expect(step.reviewDay == nil)
    }

    /// A tap at 23:50 and a skip at 00:10: the skip is on the new today and
    /// after the tap, so it counts. (Yesterday, now unreviewed, stays hidden.)
    @Test func aSkipJustAfterMidnightFollowingATapCounts() throws {
        store.block(store.todo(), day: 0)
        let step = try step(
            planDay: 1, hour: 0, minute: 30, today: 1, skippedAt: at(0, 10, day: 1), sessionOpenedAt: at(23, 50)
        )
        #expect(step.reviewDay == nil)
        #expect(step.unreviewed == [startOfDay(0)])
    }

    /// With no tap, the evening skip rule is unchanged.
    @Test func withoutATapASkipLastsTheDay() throws {
        let step = try skipAndTap(skippedAt: at(21, 10), sessionOpenedAt: nil)
        #expect(step.reviewDay == nil)
    }

    @Test func noSkipNeverHidesReview() throws {
        store.block(store.todo(), day: -1)
        #expect(try step(planDay: 0, hour: 9, skippedAt: nil).reviewDay == startOfDay(-1))
    }

    @Test func aPastPlannedDayIsPlannedAsToday() throws {
        let step = try step(planDay: -1, hour: 9)
        #expect(step.plannedDay == startOfDay(0))
        #expect(step.isPlanningToday)
    }
}
