import Foundation
import SwiftData
import Testing

/// Goals over an in-memory store. "Today" is Saturday 21 November 2026, in
/// the goal week of Monday 16 to Sunday 22 November.
@Suite("Goals")
struct GoalTests {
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

    var thisWeek: CalendarDay { day(11, 16) }
    var nextWeek: CalendarDay { day(11, 23) }
    var thisMonth: CalendarDay { day(11, 1) }

    @discardableResult
    func goal(
        _ title: String = "Goal", _ horizon: Horizon = .week, start: CalendarDay? = nil, parent: Goal? = nil
    ) throws -> Goal {
        let periodStart: CalendarDay? = switch horizon {
        case .week: start ?? thisWeek
        case .month: start ?? thisMonth
        case .project: nil
        }
        return try #require(
            try Goal.create(title: title, horizon: horizon, periodStart: periodStart, parent: parent, in: context)
        )
    }

    @discardableResult
    func todo(_ title: String = "Task", in goal: Goal?, done: Bool = false, cancelled: Bool = false) -> Todo {
        let todo = store.todo(title)
        todo.goal = goal
        if done { todo.completedAt = store.now }
        if cancelled { todo.cancelledAt = store.now }
        return todo
    }

    // MARK: Create

    @Test func createTrimsTheTitleAndRefusesABlankOne() throws {
        let created = try #require(
            try Goal.create(title: "  Build the drone \n", horizon: .week, periodStart: thisWeek, in: context)
        )
        #expect(created.title == "Build the drone")
        #expect(created.horizon == .week)
        #expect(created.isOpen)
        #expect(try Goal.create(title: "   ", horizon: .week, periodStart: thisWeek, in: context) == nil)
        #expect(try context.fetchCount(FetchDescriptor<Goal>()) == 1)
    }

    @Test func aNewGoalGoesAfterEveryExistingOne() throws {
        let first = try goal("First")
        let second = try goal("Second")
        #expect(first.sortIndex < second.sortIndex)
        #expect([second, first].sorted(by: Goal.isInOrder).map(\.title) == ["First", "Second"])
    }

    @Test func aProjectHasNoPeriodStart() throws {
        let project = try #require(
            try Goal.create(title: "Drone", horizon: .project, periodStart: thisWeek, in: context)
        )
        #expect(project.periodStart == nil)
        #expect(project.period(planningDay: planningDay) == nil)
        #expect(project.timing(today: today, planningDay: planningDay) == nil)
    }

    // MARK: Parents

    @Test func aGoalSitsOnlyUnderALongerOpenGoal() throws {
        let project = try goal("Drone", .project)
        let month = try goal("November", .month, parent: project)
        let week = try goal("Flight-ready", .week, parent: month)
        #expect(month.parent === project)
        #expect(week.parent === month)

        // Not under itself, a goal of the same horizon, or a shorter one.
        let other = try goal("Other week")
        #expect(!week.accepts(parent: week))
        #expect(!week.setParent(other))
        #expect(!month.setParent(week))
        #expect(!project.setParent(month))
        #expect(week.parent === month)

        // Straight under the project, and back to the top.
        #expect(week.setParent(project))
        #expect(week.parent === project)
        #expect(week.setParent(nil))
        #expect(week.parent == nil)
    }

    @Test func createLeavesOutAParentItCannotHave() throws {
        let week = try goal("Week")
        let wrong = try goal("Also a week", parent: week)
        #expect(wrong.parent == nil)
    }

    @Test func aClosedGoalIsNoParent() throws {
        let month = try goal("November", .month)
        try month.close(.achieved, now: store.now, in: context)
        let week = try goal("Week")
        #expect(!week.setParent(month))
    }

    @Test func parentCandidatesAreOpenLongerGoalsMonthsFirst() throws {
        let project = try goal("Project", .project)
        let month = try goal("Month", .month)
        let closed = try goal("Closed month", .month)
        try closed.close(.dropped, now: store.now, in: context)
        let week = try goal("Week")
        let all = [project, month, closed, week]

        #expect(Goal.parentCandidates(for: .week, from: all).map(\.title) == ["Month", "Project"])
        #expect(Goal.parentCandidates(for: .month, from: all).map(\.title) == ["Project"])
        #expect(Goal.parentCandidates(for: .project, from: all).isEmpty)
    }

    /// A weekly goal can't be part of a month that starts after its week
    /// ends: New Goal's Part of and the week page's suggestions leave it out.
    @Test func parentCandidatesForAPeriodLeaveOutGoalsThatStartAfterIt() throws {
        let project = try goal("Project", .project)
        let december = try goal("December", .month, start: day(12, 1))
        let january = try goal("January", .month, start: CalendarDay(year: 2027, month: 1, day: 1))
        let all = [project, december, january]
        let week = GoalPeriod.week(containing: day(11, 30), planningDay: planningDay)

        #expect(
            Goal.parentCandidates(for: .week, period: week, from: all, planningDay: planningDay).map(\.title)
                == ["December", "Project"]
        )
        #expect(
            Goal.parentCandidates(for: .week, period: nil, from: all, planningDay: planningDay).map(\.title)
                == ["December", "January", "Project"]
        )
    }

    // MARK: Period

    @Test func timingComparesTheGoalsPeriodWithToday() throws {
        #expect(try goal(start: thisWeek).timing(today: today, planningDay: planningDay) == .current)
        #expect(try goal(start: day(11, 9)).timing(today: today, planningDay: planningDay) == .past)
        #expect(try goal(start: nextWeek).timing(today: today, planningDay: planningDay) == .upcoming)
        #expect(try goal("Month", .month).timing(today: today, planningDay: planningDay) == .current)
        #expect(try goal("October", .month, start: day(10, 1)).timing(today: today, planningDay: planningDay) == .past)
    }

    @Test func aGoalKeepsItsDatesAcrossTimeZones() throws {
        func calendar(_ zone: String) -> Calendar {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: zone)!
            return calendar
        }
        // 14 hours west, 23 hours east, and the far ends of the map.
        for (from, to) in [("Asia/Tokyo", "America/New_York"), ("Pacific/Honolulu", "Pacific/Auckland"),
                           ("Pacific/Kiritimati", "Pacific/Pago_Pago"), ("Pacific/Pago_Pago", "Pacific/Kiritimati")] {
            let origin = calendar(from)
            let here = calendar(to)
            // Set at the start of Monday 16 November where it was made, an
            // instant that's still Sunday (or already Tuesday) elsewhere.
            let monday = origin.date(from: DateComponents(year: 2026, month: 11, day: 16))!
            let week = Goal(title: "Week", horizon: .week, periodStart: CalendarDay(monday, calendar: origin))
            // Still Monday 16 to Sunday 22 November, read in the new place.
            let range = try #require(week.period(planningDay: planningDay))
            #expect(range == day(11, 16)..<day(11, 23), "\(from) to \(to)")
            #expect(here.component(.day, from: range.lowerBound.start(in: here)) == 16)

            let november = origin.date(from: DateComponents(year: 2026, month: 11, day: 1))!
            let month = Goal(title: "Month", horizon: .month, periodStart: CalendarDay(november, calendar: origin))
            let monthRange = try #require(month.period(planningDay: planningDay))
            #expect(monthRange == day(11, 1)..<day(12, 1), "\(from) to \(to)")
        }
    }

    @Test func aGoalFollowsAChangedPlanningDay() throws {
        // Made for Monday 16 November; with Friday as the planning day its
        // week is Saturday 14 to Friday 20.
        let made = try goal(start: thisWeek)
        let friday = PlanningDay(weekday: 6)
        #expect(made.period(planningDay: friday) == day(11, 14)..<day(11, 21))
    }

    @Test func continueGoesToTheNextPeriodOrTheCurrentOneIfLater() throws {
        #expect(try goal(start: thisWeek).continuationStart(today: today, planningDay: planningDay) == nextWeek)
        // Left open since the week of 2 November: continues this week.
        #expect(try goal(start: day(11, 2)).continuationStart(today: today, planningDay: planningDay) == thisWeek)
        #expect(try goal("Month", .month).continuationStart(today: today, planningDay: planningDay) == day(12, 1))
        #expect(try goal("Project", .project).continuationStart(today: today, planningDay: planningDay) == nil)
    }

    // MARK: Progress

    @Test func progressCountsDoneOfAllButCancelled() throws {
        let goal = try goal()
        todo(in: goal, done: true)
        todo(in: goal)
        todo(in: goal)
        todo(in: goal, cancelled: true)
        #expect(goal.progress == GoalProgress(done: 1, total: 3))
        #expect(goal.progress.label == "1 of 3")
        #expect(goal.progress.open == 2)
    }

    @Test func aGoalWithoutTasksHasNoProgress() throws {
        let progress = try goal().progress
        #expect(progress == GoalProgress())
        #expect(progress.fraction == 0)
        #expect(progress.label == "No tasks")
    }

    @Test func progressRollsUpThroughThreeLevels() throws {
        let project = try goal("Drone", .project)
        let month = try goal("November", .month, parent: project)
        let week = try goal("This week", .week, parent: month)
        let earlier = try goal("Last week", .week, start: day(11, 9), parent: month)
        todo(in: project)
        todo(in: month, done: true)
        todo(in: week)
        todo(in: week, done: true)
        todo(in: earlier, done: true)
        try earlier.close(.achieved, now: store.now, in: context)

        #expect(week.progress == GoalProgress(done: 1, total: 2))
        // The month counts its own task and both weeks', the closed one too.
        #expect(month.progress == GoalProgress(done: 3, total: 4))
        #expect(project.progress == GoalProgress(done: 3, total: 5))
    }

    @Test func aLoopInTheTreeIsCountedOnce() throws {
        let month = try goal("Month", .month)
        let week = try goal("Week", .week, parent: month)
        todo(in: month, done: true)
        todo(in: week)
        // Corrupt synced data: the month under its own week.
        month.parent = week
        #expect(month.family.count == 2)
        #expect(month.progress == GoalProgress(done: 1, total: 2))
    }

    @Test func sortedTodosListsOpenThenDoneWithoutCancelled() throws {
        let goal = try goal()
        let open = todo("Open", in: goal)
        let done = todo("Done", in: goal, done: true)
        todo("Cancelled", in: goal, cancelled: true)
        #expect(goal.sortedTodos.open == [open])
        #expect(goal.sortedTodos.done == [done])
    }

    // MARK: Close

    @Test func achievedSendsOpenTasksToTheParent() throws {
        let month = try goal("Month", .month)
        let week = try goal("Week", .week, parent: month)
        let done = todo(in: week, done: true)
        let open = todo(in: week)

        #expect(try week.close(.achieved, now: store.now, in: context) == .closed)
        #expect(week.outcome == .achieved)
        #expect(week.closedAt == store.now)
        #expect(!week.isOpen)
        #expect(done.goal === week)
        #expect(open.goal === month)
    }

    @Test func achievedWithoutAParentLeavesOpenTasksWithoutAGoal() throws {
        let week = try goal()
        let open = todo(in: week)
        try week.close(.achieved, now: store.now, in: context)
        #expect(open.goal == nil)
        #expect(open.isOpen)
    }

    @Test func continuedMakesANewGoalThatTakesTheOpenTasks() throws {
        let month = try goal("Month", .month)
        let week = try goal("Flight-ready", .week, parent: month)
        week.notes = "Why it matters"
        let done = todo(in: week, done: true)
        let open = todo(in: week)

        let closing = try week.close(.continued, continuingAt: nextWeek, now: store.now, in: context)
        guard case let .continued(next) = closing else {
            Issue.record("Expected a continued goal, got \(closing)")
            return
        }
        #expect(week.outcome == .continued)
        #expect(next.title == "Flight-ready")
        #expect(next.notes == "Why it matters")
        #expect(next.horizon == .week)
        #expect(next.period(planningDay: planningDay)?.lowerBound == nextWeek)
        #expect(next.parent === month)
        #expect(next.continuesID == week.id)
        #expect(next.isOpen)
        #expect(next.sortIndex == week.sortIndex)
        // The old week keeps what it achieved; the new one starts at zero.
        #expect(done.goal === week)
        #expect(open.goal === next)
        #expect(week.progress == GoalProgress(done: 1, total: 1))
        #expect(next.progress == GoalProgress(done: 0, total: 1))
        // The month still counts both.
        #expect(month.progress == GoalProgress(done: 1, total: 2))
    }

    @Test func continuedNeedsAPeriodToGoTo() throws {
        let week = try goal()
        #expect(try week.close(.continued, now: store.now, in: context) == .refused)
        let project = try goal("Project", .project)
        #expect(try project.close(.continued, continuingAt: nextWeek, now: store.now, in: context) == .refused)
        #expect(week.isOpen)
        #expect(project.isOpen)
        #expect(try context.fetchCount(FetchDescriptor<Goal>()) == 2)
    }

    @Test func returnedSendsOpenTasksBackAndNeedsAParent() throws {
        let project = try goal("Project", .project)
        let week = try goal("Week", .week, parent: project)
        let open = todo(in: week)
        #expect(try week.close(.returned, now: store.now, in: context) == .closed)
        #expect(open.goal === project)

        let alone = try goal("Alone")
        #expect(try alone.close(.returned, now: store.now, in: context) == .refused)
        #expect(alone.isOpen)
    }

    @Test func droppedDetachesOpenTasksAndNeverCancelsThem() throws {
        let month = try goal("Month", .month)
        let week = try goal("Week", .week, parent: month)
        let open = todo(in: week)
        let done = todo(in: week, done: true)
        #expect(try week.close(.dropped, now: store.now, in: context) == .closed)
        #expect(open.goal == nil)
        #expect(open.isOpen)
        #expect(open.cancelledAt == nil)
        #expect(done.goal === week)
    }

    @Test func closingAMonthMovesItsOpenWeeksToo() throws {
        let project = try goal("Project", .project)
        let month = try goal("Month", .month, parent: project)
        let openWeek = try goal("Open week", .week, parent: month)
        let closedWeek = try goal("Closed week", .week, start: day(11, 9), parent: month)
        try closedWeek.close(.achieved, now: store.now, in: context)

        let closing = try month.close(.continued, continuingAt: day(12, 1), now: store.now, in: context)
        guard case let .continued(december) = closing else {
            Issue.record("Expected a continued goal, got \(closing)")
            return
        }
        #expect(december.parent === project)
        #expect(openWeek.parent === december)
        // The closed week stays November's.
        #expect(closedWeek.parent === month)
    }

    @Test func aClosedGoalIsNotClosedAgain() throws {
        let week = try goal()
        try week.close(.dropped, now: store.now, in: context)
        #expect(try week.close(.achieved, now: store.now, in: context) == .refused)
        #expect(week.outcome == .dropped)
    }

    // MARK: Reopen

    @Test func reopenClearsAnOutcomeButNotAContinuation() throws {
        let achieved = try goal("Achieved")
        try achieved.close(.achieved, now: store.now, in: context)
        #expect(achieved.isReopenable)
        #expect(try achieved.reopen(in: context))
        #expect(achieved.isOpen)
        #expect(achieved.closedAt == nil)

        let continued = try goal("Continued")
        try continued.close(.continued, continuingAt: nextWeek, now: store.now, in: context)
        #expect(!continued.isReopenable)
        #expect(try !continued.reopen(in: context))
        #expect(continued.outcome == .continued)

        #expect(try !goal("Open").reopen(in: context))
    }

    // MARK: A task opened again

    @Test func aReopenedTaskLeavesAnAchievedGoalForItsParent() throws {
        let month = try goal("Month", .month)
        let week = try goal("Week", .week, parent: month)
        let task = todo(in: week, done: true)
        try week.close(.achieved, now: store.now, in: context)
        #expect(task.goal === week)

        try #require(try task.reopen(today: today, in: context))
        #expect(task.isOpen)
        #expect(task.goal === month)
        // The closed week holds only finished tasks again.
        #expect(week.progress == GoalProgress())
    }

    @Test func aReopenedTaskFollowsAContinuedGoalToTheOpenOne() throws {
        let first = try goal("Flight-ready")
        let task = todo(in: first, done: true)
        guard case let .continued(second) = try first.close(
            .continued, continuingAt: nextWeek, now: store.now, in: context
        ), case let .continued(third) = try second.close(
            .continued, continuingAt: day(11, 30), now: store.now, in: context
        ) else {
            Issue.record("Expected two continued goals")
            return
        }
        #expect(try first.openWorkEnd(in: context)?.goal === third)

        try #require(try task.reopen(today: today, in: context))
        // Not the goal that continued it first, which is closed too.
        #expect(task.goal === third)
    }

    @Test func aReopenedTaskOfADroppedGoalHasNoGoal() throws {
        let month = try goal("Month", .month)
        let week = try goal("Week", .week, parent: month)
        let task = todo(in: week, done: true)
        try week.close(.dropped, now: store.now, in: context)
        try #require(try task.reopen(today: today, in: context))
        #expect(task.goal == nil)
    }

    @Test func aReopenedTaskStaysOnAnOpenGoal() throws {
        let week = try goal()
        let task = todo(in: week, done: true)
        try #require(try task.reopen(today: today, in: context))
        #expect(task.goal === week)
    }

    @Test func untickingABlockMovesTheTaskOffAClosedGoal() throws {
        let month = try goal("Month", .month)
        let week = try goal("Week", .week, parent: month)
        let task = todo(in: week)
        let block = Block(todo: task, day: today, startMinute: 9 * 60, plannedMinutes: 30)
        let second = Block(todo: task, day: today, startMinute: 11 * 60, plannedMinutes: 30)
        context.insert(block)
        context.insert(second)
        block.markDone(at: store.now)
        second.markDone(at: store.now)
        try week.close(.returned, now: store.now, in: context)
        #expect(task.goal === week)

        // Still done through its other block: it stays the week's.
        block.reopen()
        #expect(task.goal === week)
        // Open again: back to the month, where the week's open tasks went.
        second.reopen()
        #expect(task.isOpen)
        #expect(task.goal === month)
    }

    @Test func undoingACompleteMovesTheTaskOffAClosedGoal() throws {
        let week = try goal()
        let task = todo(in: week, done: true)
        try week.close(.achieved, now: store.now, in: context)
        try BacklogUndo.complete(task, BacklogUndo.Occasion(today: store.today, now: store.now)).perform(in: context)
        #expect(task.isOpen)
        #expect(task.goal == nil)
    }

    @Test func openWorkOfAnOpenGoalStaysWithIt() throws {
        let week = try goal()
        #expect(try week.openWorkEnd(in: context)?.goal === week)
        // Achieved under a parent that closed too: the trail goes on up.
        let project = try goal("Project", .project)
        let month = try goal("Month", .month, parent: project)
        let inner = try goal("Inner", .week, parent: month)
        try inner.close(.achieved, now: store.now, in: context)
        try month.close(.achieved, now: store.now, in: context)
        #expect(try inner.openWorkEnd(in: context)?.goal === project)
        try project.close(.achieved, now: store.now, in: context)
        let end = try #require(try inner.openWorkEnd(in: context))
        #expect(end.goal == nil)
    }

    // MARK: Delete

    @Test func deleteRemovesAGoalWithoutARecordAndDetachesItsTasks() throws {
        let week = try goal()
        let open = todo(in: week)
        #expect(try week.delete(now: store.now, in: context) == .deleted)
        #expect(try context.fetchCount(FetchDescriptor<Goal>()) == 0)
        #expect(open.goal == nil)
        #expect(open.isOpen)
    }

    @Test func deleteDropsAGoalThatAchievedSomething() throws {
        let week = try goal()
        let done = todo(in: week, done: true)
        #expect(try week.delete(now: store.now, in: context) == .dropped)
        #expect(week.outcome == .dropped)
        #expect(done.goal === week)
        #expect(try context.fetchCount(FetchDescriptor<Goal>()) == 1)
    }

    @Test func deleteDropsAGoalWithAClosedSubGoalAndRefusesAClosedRecord() throws {
        let month = try goal("Month", .month)
        let week = try goal("Week", .week, start: day(11, 9), parent: month)
        todo(in: week, done: true)
        try week.close(.achieved, now: store.now, in: context)
        #expect(try month.delete(now: store.now, in: context) == .dropped)
        // Closed, and its week is still its record.
        #expect(try month.delete(now: store.now, in: context) == .refused)
        #expect(week.parent === month)
    }

    @Test func aDroppedGoalLeftWithNothingCanBeDeleted() throws {
        let month = try goal("Month", .month)
        let week = try goal("Week", .week, parent: month)
        // The open week leaves the month when it's dropped.
        #expect(try month.delete(now: store.now, in: context) == .dropped)
        #expect(week.parent == nil)
        #expect(try month.delete(now: store.now, in: context) == .deleted)
    }

    // MARK: The list

    @Test func theListSortsGoalsIntoItsSections() throws {
        let overdue = try goal("Overdue", start: day(11, 9))
        let closedEarlier = try goal("Closed earlier", start: day(11, 9))
        try closedEarlier.close(.achieved, now: store.now, in: context)
        let current = try goal("Current")
        let achieved = try goal("Achieved this week")
        try achieved.close(.achieved, now: store.now, in: context)
        let month = try goal("Month", .month)
        let upcoming = try goal("Next week", start: nextWeek)
        let project = try goal("Project", .project)
        let closedProject = try goal("Closed project", .project)
        try closedProject.close(.dropped, now: store.now, in: context)

        let all = try context.fetch(FetchDescriptor<Goal>())
        let list = GoalList(goals: all, today: today, planningDay: planningDay)
        #expect(list.overdue == [overdue])
        // Open before closed.
        #expect(list.thisWeek == [current, achieved])
        #expect(list.thisMonth == [month])
        #expect(list.upcoming == [upcoming])
        #expect(list.projects == [project])
        #expect(!list.isEmpty)
        #expect(GoalList(goals: [], today: today, planningDay: planningDay).isEmpty)
    }

    /// Coming Up reads in time order, whatever order the goals were made in:
    /// by the start of their week or month, a week before a month starting
    /// the same day, then in the goals' order.
    @Test func comingUpIsInDateOrder() throws {
        let february = try goal("February", .month, start: CalendarDay(year: 2027, month: 2, day: 1))
        let january = try goal("January", .month, start: CalendarDay(year: 2027, month: 1, day: 1))
        let december = try goal("December", .month, start: day(12, 1))
        let januaryToo = try goal("January too", .month, start: CalendarDay(year: 2027, month: 1, day: 1))
        let weekOfFebruary = try goal("Week of 1 February", start: CalendarDay(year: 2027, month: 2, day: 1))
        let next = try goal("Next week", start: nextWeek)

        let list = GoalList(goals: try context.fetch(FetchDescriptor<Goal>()), today: today, planningDay: planningDay)
        #expect(list.upcoming == [next, december, january, januaryToo, weekOfFebruary, february])
    }

    // MARK: Tasks

    @Test func captureIntoAGoalAttachesTheTask() throws {
        let week = try goal()
        let captured = try #require(try Todo.capture(title: "Solder the battery pack", goal: week, in: context))
        #expect(captured.goal === week)
        #expect(week.progress == GoalProgress(done: 0, total: 1))
    }

    @Test func setGoalSaysWhetherAnythingChanged() throws {
        let week = try goal()
        let task = store.todo()
        #expect(task.setGoal(week))
        #expect(!task.setGoal(week))
        #expect(task.setGoal(nil))
        #expect(task.goal == nil)
    }

    @Test func standingSaysWhereATaskIs() throws {
        let backlog = store.todo("Backlog")
        #expect(backlog.standing(today: today) == .backlog)

        let done = store.todo("Done")
        done.completedAt = store.now
        #expect(done.standing(today: today) == .done)

        let cancelled = store.todo("Cancelled")
        cancelled.cancelledAt = store.now
        #expect(cancelled.standing(today: today) == .cancelled)

        let planned = store.todo("Planned")
        let tomorrow = day(11, 22)
        context.insert(Block(todo: planned, day: day(11, 24), startMinute: 9 * 60, plannedMinutes: 30))
        context.insert(Block(todo: planned, day: tomorrow, startMinute: nil, plannedMinutes: 30))
        // A missed block on a past day doesn't count: the task is back in the backlog.
        context.insert(Block(todo: planned, day: day(11, 19), startMinute: 8 * 60, plannedMinutes: 30))
        #expect(planned.standing(today: today) == .planned(day: tomorrow, startMinute: nil))

        let missed = store.todo("Missed")
        context.insert(Block(todo: missed, day: day(11, 19), startMinute: 8 * 60, plannedMinutes: 30))
        #expect(missed.standing(today: today) == .backlog)
    }
}
