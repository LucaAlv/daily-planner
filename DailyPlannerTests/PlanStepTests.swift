import Foundation
import Testing

/// The Plan tab's wiring: which days it reviews and where the carry-over goes.
@Suite("Plan step")
struct PlanStepTests {
    let store: Store

    init() throws { store = try Store() }

    /// `store.day(day)` at `hour:minute`.
    func at(_ hour: Int, _ minute: Int = 0, day: Int = 0) -> Date {
        Calendar.localGregorian.date(bySettingHour: hour, minute: minute, second: 0, of: store.instant(day))!
    }

    /// `today` is the offset of the clock's today from `store.day(0)`, and
    /// `now` is at `hour:minute` on it.
    func step(
        planDay: Int, hour: Int, minute: Int = 0, today: Int = 0, evening: EveningTime = .default
    ) throws -> PlanStep {
        PlanStep(
            planDay: store.day(planDay), now: at(hour, minute, day: today), today: store.day(today),
            blocks: try store.fetch(), reviews: try store.fetch(), evening: evening
        )
    }

    /// The bug PR #37's review caught: the carry target was the reviewed day.
    @Test(arguments: [(0, 9), (1, 9), (1, 20)] as [(Int, Int)])
    func carryTargetIsThePlannedDayNotTheReviewedDay(planDay: Int, hour: Int) throws {
        store.block(store.todo(), day: -1)
        let step = try step(planDay: planDay, hour: hour)
        #expect(step.unreviewed == [store.day(-1)])
        #expect(step.carryTarget == store.day(planDay))
        #expect(step.carryTarget != store.day(-1))
        #expect(step.carryTitle == (planDay == 0 ? "Today" : "Tomorrow"))
    }

    /// Tomorrow picked before 18:00 doesn't review today, still under way.
    @Test func todayIsReviewedOnlyWhenPlanningTomorrowInTheEvening() throws {
        store.block(store.todo(), day: 0)
        #expect(try step(planDay: 1, hour: 20).unreviewed == [store.day(0)])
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
        #expect(try step(planDay: 1, hour: 21, minute: 0, evening: nine).unreviewed == [store.day(0)])
        // Under the default start the same minute is already evening.
        #expect(try step(planDay: 1, hour: 20, minute: 59).unreviewed == [store.day(0)])
    }

    @Test func aPastPlannedDayIsPlannedAsToday() throws {
        let step = try step(planDay: -1, hour: 9)
        #expect(step.plannedDay == store.day(0))
        #expect(step.isPlanningToday)
    }
}
