import Foundation
import SwiftData
import Testing

/// Looking back: the Goals tab's Earlier, a project's weeks, and the links
/// between a goal and the one that continued it. "Today" is Saturday 21
/// November 2026, in the goal week of Monday 16 to Sunday 22 November.
@Suite("Goal history")
struct GoalHistoryTests {
    let store: Store
    let today = CalendarDay(year: 2026, month: 11, day: 21)
    let planningDay = PlanningDay.default

    init() throws {
        store = try Store()
    }

    var context: ModelContext { store.context }

    func day(_ month: Int, _ day: Int) -> CalendarDay {
        CalendarDay(year: 2026, month: month, day: day)
    }

    /// Noon on 2026-`month`-`day`, for closing times.
    func instant(_ month: Int, _ day: Int) -> Date {
        self.day(month, day).start().addingTimeInterval(12 * 3600)
    }

    @discardableResult
    func goal(
        _ title: String, _ horizon: Horizon = .week, start: CalendarDay? = nil, parent: Goal? = nil,
        outcome: Goal.Outcome? = nil, closedAt: Date? = nil
    ) throws -> Goal {
        let made = try #require(
            try Goal.create(title: title, horizon: horizon, periodStart: start, parent: parent, in: context)
        )
        if let outcome {
            made.outcome = outcome
            made.closedAt = closedAt ?? today.start()
        }
        return made
    }

    func todo(in goal: Goal, done: Bool = false) {
        let todo = store.todo("Task")
        todo.goal = goal
        if done { todo.completedAt = store.now }
    }

    func history() throws -> GoalHistory {
        GoalHistory(goals: try context.fetch(FetchDescriptor<Goal>()), today: today, planningDay: planningDay)
    }

    // MARK: Earlier

    @Test func earlierListsPastPeriodsWithAClosedGoalNewestFirst() throws {
        try goal("This week", start: day(11, 16), outcome: .achieved)
        try goal("Last week", start: day(11, 9), outcome: .achieved)
        try goal("Two weeks ago", start: day(11, 2), outcome: .dropped)
        try goal("Still open", start: day(10, 26))
        try goal("October", .month, start: day(10, 1), outcome: .achieved)

        let periods = try history().periods
        #expect(periods.map(\.key) == [
            GoalPeriodKey(horizon: .week, start: day(11, 9)),
            GoalPeriodKey(horizon: .week, start: day(11, 2)),
            GoalPeriodKey(horizon: .month, start: day(10, 1)),
        ])
    }

    @Test func aMonthComesBeforeAWeekThatEndsWithIt() throws {
        // The week of 26 October runs to Sunday 1 November; September's last
        // goal week, 28 September to 4 October, ends after September.
        try goal("September", .month, start: day(9, 1), outcome: .achieved)
        try goal("Week to 4 Oct", start: day(9, 28), outcome: .achieved)
        try goal("Week to 27 Sep", start: day(9, 21), outcome: .achieved)

        let periods = try history().periods
        #expect(periods.map(\.goals.first?.title) == ["Week to 4 Oct", "September", "Week to 27 Sep"])
    }

    @Test func aPastPeriodKeepsItsOpenGoalsAndCountsThemInItsResult() throws {
        let done = try goal("Done", start: day(11, 9), outcome: .achieved)
        todo(in: done, done: true)
        todo(in: done, done: true)
        let open = try goal("Open", start: day(11, 9))
        todo(in: open)

        let record = try #require(try history().periods.first)
        #expect(record.goals.map(\.title) == ["Open", "Done"])
        #expect(record.result(continuedIDs: Goal.continuedIDs(among: record.goals)).line == "1 of 2 goals achieved · 2 tasks done")
    }

    @Test func anOpenGoalWithEveryTaskDoneIsNotCountedAchieved() throws {
        try goal("Closed", start: day(11, 9), outcome: .achieved)
        let open = try goal("Open", start: day(11, 9))
        todo(in: open, done: true)

        let record = try #require(try history().periods.first)
        #expect(record.result(continuedIDs: Goal.continuedIDs(among: record.goals)).line == "1 of 2 goals achieved · 1 task done")
    }

    @Test func aMonthsResultCountsTasksDoneUnderItsWeeks() throws {
        let october = try goal("October", .month, start: day(10, 1))
        todo(in: october, done: true)
        let week = try goal("Week", start: day(10, 5), parent: october, outcome: .achieved)
        october.outcome = .achieved
        october.closedAt = today.start()
        todo(in: week, done: true)
        todo(in: week, done: true)
        todo(in: week)

        let record = try #require(try history().periods.first { $0.key.horizon == .month })
        #expect(week.parent === october)
        #expect(record.result(continuedIDs: Goal.continuedIDs(among: record.goals)).line == "1 of 1 goal achieved · 3 tasks done")
    }

    @Test func closedProjectsAreListedLatestClosedFirst() throws {
        try goal("Older", .project, outcome: .achieved, closedAt: instant(10, 1))
        try goal("Newer", .project, outcome: .dropped, closedAt: instant(11, 1))
        try goal("Open", .project)

        let history = try history()
        #expect(history.projects.map(\.title) == ["Newer", "Older"])
        #expect(history.periods.isEmpty)
    }

    @Test func nothingClosedMeansAnEmptyHistory() throws {
        try goal("Open last week", start: day(11, 9))
        try goal("This week", start: day(11, 16))
        #expect(try history().isEmpty)
    }

    @Test func aPeriodsPageHasEveryGoalOfIt() throws {
        try goal("A", start: day(11, 9), outcome: .achieved)
        try goal("B", start: day(11, 9))
        try goal("Other week", start: day(11, 2), outcome: .achieved)
        try goal("November", .month, start: day(11, 1))

        let record = try #require(
            GoalHistory.record(
                of: GoalPeriodKey(horizon: .week, start: day(11, 9)),
                from: try context.fetch(FetchDescriptor<Goal>()), planningDay: planningDay
            )
        )
        #expect(Set(record.goals.map(\.title)) == ["A", "B"])
    }

    @Test func aPeriodsPageSurvivesAChangedPlanningDay() throws {
        // Opened as the week of Monday 9 November; with Friday as the
        // planning day, that Monday falls in the week of Saturday 7.
        try goal("A", start: day(11, 9), outcome: .achieved)
        let friday = PlanningDay(weekday: 6)

        let record = try #require(
            GoalHistory.record(
                of: GoalPeriodKey(horizon: .week, start: day(11, 9)),
                from: try context.fetch(FetchDescriptor<Goal>()), planningDay: friday
            )
        )
        #expect(record.goals.map(\.title) == ["A"])
        #expect(record.period.lowerBound == day(11, 7))
    }

    // MARK: A project's weeks

    @Test func aProjectsWeeksTakeItsWeeklyGoalsAtAnyDepth() throws {
        let project = try goal("Drone", .project)
        let month = try goal("First flight", .month, start: day(11, 1), parent: project)
        try goal("Airframe", start: day(11, 16), parent: month)
        let motors = try goal("Motors", start: day(11, 9), parent: project, outcome: .achieved)
        todo(in: motors, done: true)
        try goal("Someone else's", start: day(11, 9))

        let weeks = project.weeks(planningDay: planningDay)
        #expect(weeks.map(\.key.start) == [day(11, 16), day(11, 9)])
        #expect(weeks.map { $0.goals.map(\.title) } == [["Airframe"], ["Motors"]])
        #expect(weeks.last.map { $0.result(continuedIDs: Goal.continuedIDs(among: $0.goals)).tasksDone } == 1)
    }

    // MARK: Continued goals

    @Test func aContinuedGoalLinksBothWays() throws {
        let first = try goal("Garage", start: day(11, 9))
        todo(in: first)
        let closing = try first.close(.continued, continuingAt: day(11, 16), now: today.start(), in: context)
        guard case let .continued(next) = closing else {
            Issue.record("Expected a continuation")
            return
        }
        #expect(first.continuation === next)
        #expect(next.predecessor === first)
        #expect(first.predecessor == nil)
        #expect(next.continuation == nil)
    }

    // Value: protects=an Earlier row reads a goal as continued when its continuation sits in a later period; fails_when=a row's set is built from that record's goals alone; why_new=every other history test builds the set from record.goals; seam=none; no_claim=none beyond protects
    @Test func aPeriodReadsAGoalContinuedInALaterPeriodAsContinuedNotAchieved() throws {
        let first = try goal("Garage", start: day(11, 9), outcome: .achieved)
        let next = try goal("Garage again", start: day(11, 16))
        next.continuesID = first.id
        let all = try context.fetch(FetchDescriptor<Goal>())

        let record = try #require(try history().periods.first { $0.key.start == day(11, 9) })
        #expect(record.goals.map(\.title) == ["Garage"])
        #expect(record.result(continuedIDs: Goal.continuedIDs(among: all)).achieved == 0)
        // The set of the record alone cannot see the continuation: the list's
        // whole query is what a row has to be given.
        #expect(record.result(continuedIDs: Goal.continuedIDs(among: record.goals)).achieved == 1)
    }
}
