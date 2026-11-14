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

    /// `store.day(0)` at `hour:minute`.
    func at(_ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: store.day(0))!
    }

    func step(
        planDay: Int, hour: Int, minute: Int = 0, evening: EveningTime = .default, skippedAt: Date? = nil
    ) throws -> PlanStep {
        PlanStep(
            planDay: store.day(planDay), now: at(hour, minute), today: startOfDay(0), blocks: try store.fetch(),
            reviews: try store.fetch(), evening: evening, skippedAt: skippedAt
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
