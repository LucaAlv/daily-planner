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

    /// `store.day(0)` at `hour`.
    func at(_ hour: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: store.day(0))!
    }

    func step(planDay: Int, hour: Int, skipped: Bool = false) throws -> PlanStep {
        PlanStep(
            planDay: store.day(planDay), now: at(hour), today: startOfDay(0), blocks: try store.fetch(),
            reviews: try store.fetch(), skippedReviewOn: skipped ? store.day(0) : nil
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

    @Test func skippingReviewShowsPlanningButKeepsTheDays() throws {
        store.block(store.todo(), day: -1)
        let step = try step(planDay: 0, hour: 9, skipped: true)
        #expect(step.reviewDay == nil)
        #expect(step.unreviewed == [startOfDay(-1)])
    }

    @Test func aPastPlannedDayIsPlannedAsToday() throws {
        let step = try step(planDay: -1, hour: 9)
        #expect(step.plannedDay == startOfDay(0))
        #expect(step.isPlanningToday)
    }
}
