import Foundation
import SwiftData
import Testing

/// The goal operations Siri and Shortcuts share (`PlannerActions`, #155).
/// "Today" is `Store.now`'s Sunday 29 March 2026, the default planning day,
/// so the evening (from 18:00) plans the goal week of Monday 30 March.
@Suite("Planner actions, goals")
struct GoalActionsTests {
    typealias FakeNow = PlannerActionsTests.FakeNow
    typealias SaveCounter = PlannerActionsTests.SaveCounter

    /// Counts what `GoalReads` does.
    final class GoalReadCounter {
        /// How often each goal's progress was built, by title.
        private(set) var progress: [String: Int] = [:]
        /// How often the goals still there were fetched.
        private(set) var presentFetches = 0

        var seam: GoalReads {
            let real = GoalReads()
            return GoalReads(progress: { [unowned self] goal in
                progress[goal.title, default: 0] += 1
                return real.progress(goal)
            }, present: { [unowned self] context in
                presentFetches += 1
                return try real.present(context)
            })
        }
    }

    let store: Store
    let fakeNow: FakeNow
    let clock: DayClock

    init() throws {
        store = try Store()
        fakeNow = FakeNow(store.now)
        clock = DayClock(now: { [fakeNow] in fakeNow.date }, dayStartHour: { 6 }, notificationCenter: NotificationCenter())
    }

    var context: ModelContext { store.context }

    func actions(
        isImportHolding: @escaping () -> Bool = { false },
        settings: @escaping () -> PlannerSettings = { PlannerActionsTests.settings },
        goalReads: GoalReads = GoalReads()
    ) -> PlannerActions {
        PlannerActions(
            context: store.context, clock: clock, isImportHolding: isImportHolding, sleep: { _ in },
            settings: settings, goalReads: goalReads
        )
    }

    /// `hour:minute` on the day `offset` days from today.
    func at(_ offset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.localGregorian.date(bySettingHour: hour, minute: minute, second: 0, of: store.instant(offset))!
    }

    func day(_ month: Int, _ day: Int) -> CalendarDay {
        CalendarDay(year: 2026, month: month, day: day)
    }

    /// Monday 23 March: the goal week holding today.
    var thisWeek: CalendarDay { day(3, 23) }
    /// Monday 30 March: the week the planning evening plans.
    var nextWeek: CalendarDay { day(3, 30) }
    var march: CalendarDay { day(3, 1) }

    @discardableResult
    func goal(
        _ title: String = "Goal", _ horizon: Horizon = .week, start: CalendarDay? = nil, parent: Goal? = nil
    ) throws -> Goal {
        let periodStart: CalendarDay? = switch horizon {
        case .week: start ?? thisWeek
        case .month: start ?? march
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

    // MARK: GoalInfo

    @Test func aGoalsPeriodEndsOnItsLastDayAndItsStatusFallsBackToUnknown() throws {
        let week = try goal("Week", .week, start: nextWeek)
        let month = try goal("March", .month)
        let newer = try goal("Newer build", .project)
        newer.outcomeRaw = "paused"
        let earlier = try goal("Earlier", .week, start: day(3, 16))
        todo(in: earlier)
        try earlier.close(.achieved, now: store.now, in: context)
        // Achieved on one device, continued on another: the goal that took
        // over decides.
        let successor = try goal("Earlier", .week, start: thisWeek)
        successor.continuesID = earlier.id
        try context.save()

        let infos = try actions().goals(ids: [week.id, month.id, newer.id, earlier.id, UUID()])

        #expect(infos.map(\.title) == ["Week", "March", "Newer build", "Earlier"])
        #expect(infos.map(\.periodStart) == [nextWeek, march, nil, day(3, 16)])
        #expect(infos.map(\.periodEnd) == [day(4, 5), day(3, 31), nil, day(3, 22)])
        #expect(infos.map(\.status) == [.open, .open, .unknown, .continued])
        #expect(infos.map(\.timing) == [.upcoming, .current, nil, .past])
        #expect(infos.map(\.horizon) == [.week, .month, .project, .week])
    }

    @Test func aTaskCarriesItsGoalWithTheGoalsParent() throws {
        let project = try goal("Launch", .project)
        let month = try goal("March", .month, parent: project)
        let week = try goal("Ship v1", .week, parent: month)
        let first = todo("Write docs", in: week)
        let second = todo("Fix the build", in: week, done: true)
        let loose = todo("Groceries", in: nil)
        try context.save()

        let tasks = try actions().tasks(ids: [first.id, second.id, loose.id])

        let goal = try #require(tasks[0].goal)
        #expect(goal.id == week.id)
        #expect(goal.title == "Ship v1")
        #expect(goal.status == .open)
        #expect(goal.progress == GoalProgress(done: 1, total: 2))
        #expect(goal.parent?.title == "March")
        #expect(goal.parent?.parent?.title == "Launch")
        #expect(tasks[1].goal == goal)
        #expect(tasks[2].goal == nil)
    }

    /// Corrupt synced data can put a month under its own week
    /// (`GoalTests.aLoopInTheTreeIsCountedOnce`): the chain stops at a goal
    /// already in it.
    @Test func aLoopInTheGoalTreeGivesAFiniteParentChain() throws {
        let month = try goal("Month", .month)
        let week = try goal("Week", .week, parent: month)
        let task = todo("Task", in: week)
        month.parent = week
        try context.save()

        let goals = try actions().goals(ids: [month.id])
        let tasks = try actions().tasks(ids: [task.id])

        #expect(goals.first?.parent?.title == "Week")
        #expect(goals.first?.parent?.parent == nil)
        #expect(tasks.first?.goal?.parent?.title == "Month")
        #expect(tasks.first?.goal?.parent?.parent == nil)
    }

    /// A parent shown over several goals, and listed itself, walks its
    /// sub-goals once.
    @Test func aReadBuildsEachGoalsProgressOnceParentsIncluded() throws {
        let launch = try goal("Launch", .project)
        let march = try goal("March", .month, parent: launch)
        for title in ["Ship v1", "Write docs"] {
            todo("Task", in: try goal(title, parent: march), done: true)
        }
        try context.save()
        let counter = GoalReadCounter()

        let goals = try actions(goalReads: counter.seam).suggestedGoals()

        #expect(goals.map(\.title) == ["Ship v1", "Write docs", "March", "Launch"])
        #expect(goals.map(\.progress.total) == [1, 1, 2, 2])
        #expect(goals.first?.parent?.parent?.progress == GoalProgress(done: 2, total: 2))
        #expect(counter.progress == ["Ship v1": 1, "Write docs": 1, "March": 1, "Launch": 1])
    }

    /// Tasks of one goal share its info, whichever read returns them.
    @Test func aReadOfSeveralTasksOfOneGoalBuildsItsInfoOnce() throws {
        let march = try goal("March", .month)
        let week = try goal("Ship v1", parent: march)
        let inbox = [todo("Write docs", in: week), todo("Fix the build", in: week)]
        let planned = [todo("Call the bank", in: week), todo("Send the invoice", in: week)]
        let blocks = planned.map { store.block($0, day: 0) }
        try context.save()
        let reads: [(PlannerActions) throws -> [TaskInfo]] = [
            { try $0.tasks(ids: (inbox + planned).map(\.id)) },
            { try $0.backlog(limit: nil).tasks },
            { try $0.suggestedTasks() },
            { try $0.dayPlan(on: nil).items.map(\.task) },
            { try $0.planItems(ids: blocks.map(\.id)).map(\.task) },
        ]

        for (read, count) in zip(reads, [4, 2, 4, 2, 2]) {
            let counter = GoalReadCounter()
            let goals = try read(actions(goalReads: counter.seam)).map(\.goal)
            #expect(goals.map { $0?.title } == Array(repeating: "Ship v1", count: count))
            #expect(goals.allSatisfy { $0 == goals.first && $0?.progress.total == 4 })
            #expect(counter.progress == ["Ship v1": 1, "March": 1])
        }
    }

    /// With changes not saved yet, a deleted goal can look as if it were
    /// there: which ones are is asked once, not once per goal.
    @Test func aReadWithUnsavedChangesFetchesTheGoalsStillThereOnce() throws {
        let goals = try (1...3).map { try goal("Goal \($0)") }
        let tasks = goals.map { todo("Task", in: $0) }
        let blocks = tasks.map { store.block($0, day: 0) }
        try context.save()
        let reads: [(PlannerActions) throws -> [String?]] = [
            { try $0.suggestedGoals().map(\.title) },
            { try $0.goals(ids: goals.map(\.id)).map(\.title) },
            { try $0.tasks(ids: tasks.map(\.id)).map(\.goal?.title) },
            { try $0.planItems(ids: blocks.map(\.id)).map(\.task.goal?.title) },
        ]
        func presentFetches(_ read: (PlannerActions) throws -> [String?]) throws -> Int {
            let counter = GoalReadCounter()
            #expect(try read(actions(goalReads: counter.seam)) == ["Goal 1", "Goal 2", "Goal 3"])
            return counter.presentFetches
        }
        #expect(try reads.map(presentFetches) == [0, 0, 0, 0])

        goals[0].notes = "Not saved yet"
        #expect(try reads.map(presentFetches) == [1, 1, 1, 1])
    }

    // MARK: Add Task and Get Backlog with a goal

    @Test func addTaskAttachesAnOpenGoalInTheSameSave() async throws {
        let week = try goal("Ship v1")
        let saves = SaveCounter(context)

        let task = try await actions().addTask(title: "Write docs", estimateMinutes: nil, notes: nil, goalID: week.id)

        #expect(task.goal?.id == week.id)
        #expect(saves.count == 1)
        #expect(!context.hasChanges)
        #expect(week.todos?.map(\.title) == ["Write docs"])
    }

    @Test func getBacklogWithAGoalListsOnlyThatGoalsOwnBacklogTasks() throws {
        let month = try goal("March", .month)
        let week = try goal("Ship v1", parent: month)
        let later = store.todo("Later", sortIndex: 1)
        later.goal = week
        let first = store.todo("First", sortIndex: 0)
        first.goal = week
        let marked = store.todo("Marked", sortIndex: 5)
        marked.goal = week
        marked.preferredDay = store.day(1)
        todo("Done", in: week, done: true)
        let planned = store.todo("Planned", sortIndex: 2)
        planned.goal = week
        store.block(planned, day: 1)
        todo("The month's own", in: month)
        todo("No goal", in: nil)
        try context.save()

        let page = try actions().backlog(limit: nil, goalID: week.id)

        #expect(page.tasks.map(\.title) == ["Marked", "First", "Later"])
        #expect(page.total == 3)
        #expect(try actions().backlog(limit: 1, goalID: week.id).tasks.map(\.title) == ["Marked"])
    }

    @Test func aClosedOrMissingGoalIsRefusedByAddTaskAndGetBacklog() async throws {
        let closed = try goal("Ship v1")
        try closed.close(.achieved, now: store.now, in: context)
        let actions = actions()

        await #expect(throws: PlannerError.goalClosed("Ship v1")) {
            try await actions.addTask(title: "Write docs", estimateMinutes: nil, notes: nil, goalID: closed.id)
        }
        await #expect(throws: PlannerError.goalNotFound) {
            try await actions.addTask(title: "Write docs", estimateMinutes: nil, notes: nil, goalID: UUID())
        }
        #expect(throws: PlannerError.goalClosed("Ship v1")) { try actions.backlog(limit: nil, goalID: closed.id) }
        #expect(throws: PlannerError.goalNotFound) { try actions.backlog(limit: nil, goalID: UUID()) }
        #expect(try store.fetch(Todo.openDescriptor).isEmpty)
    }

    // MARK: Set Task Goal

    @Test func setTaskGoalSavesAndIsASuccessWhenTheTaskIsAlreadyOnIt() async throws {
        let week = try goal("Ship v1")
        let task = todo("Write docs", in: nil)
        try context.save()
        let saves = SaveCounter(context)
        let actions = actions()

        let set = try await actions.setTaskGoal(taskID: task.id, goalID: week.id)
        #expect(set.goal?.id == week.id)
        #expect(saves.count == 1)

        let again = try await actions.setTaskGoal(taskID: task.id, goalID: week.id)
        #expect(again.goal?.id == week.id)
        #expect(saves.count == 1)

        let cleared = try await actions.setTaskGoal(taskID: task.id, goalID: nil)
        #expect(cleared.goal == nil)
        #expect(task.goal == nil)
        #expect(saves.count == 2)
        #expect(!context.hasChanges)
    }

    @Test func setTaskGoalRefusesAClosedTaskAndAClosedOrMissingGoal() async throws {
        let open = try goal("Open")
        let closed = try goal("Ship v1")
        try closed.close(.dropped, now: store.now, in: context)
        let task = todo("Write docs", in: nil)
        let done = todo("Done", in: nil, done: true)
        let cancelled = todo("Cancelled", in: nil, cancelled: true)
        try context.save()
        let actions = actions()

        await #expect(throws: PlannerError.goalClosed("Ship v1")) {
            try await actions.setTaskGoal(taskID: task.id, goalID: closed.id)
        }
        await #expect(throws: PlannerError.goalNotFound) {
            try await actions.setTaskGoal(taskID: task.id, goalID: UUID())
        }
        await #expect(throws: PlannerError.taskClosed("Done", done: true)) {
            try await actions.setTaskGoal(taskID: done.id, goalID: open.id)
        }
        await #expect(throws: PlannerError.taskClosed("Cancelled", done: false)) {
            try await actions.setTaskGoal(taskID: cancelled.id, goalID: nil)
        }
        await #expect(throws: PlannerError.taskNotFound) {
            try await actions.setTaskGoal(taskID: UUID(), goalID: open.id)
        }
        #expect(task.goal == nil)
        #expect(done.goal == nil)
    }

    // MARK: Create Goal

    @Test func createGoalDefaultsToThePeriodHoldingTheStandardDay() async throws {
        let actions = actions()
        fakeNow.date = at(0, 12)
        let midday = try await actions.createGoal(title: "Before the evening", horizon: .week, period: nil, parentID: nil)
        fakeNow.date = at(0, 20)
        let evening = try await actions.createGoal(title: "  Ship v1 ", horizon: .week, period: nil, parentID: nil)
        let month = try await actions.createGoal(title: "March", horizon: .month, period: nil, parentID: nil)
        let project = try await actions.createGoal(title: "Launch", horizon: .project, period: day(4, 6), parentID: nil)

        #expect(midday.periodStart == thisWeek)
        // The planning-day evening: the week being planned.
        #expect(evening.periodStart == nextWeek)
        #expect(evening.title == "Ship v1")
        #expect(evening.status == .open)
        #expect(month.periodStart == march)
        #expect(project.periodStart == nil)
        #expect(try store.fetch(FetchDescriptor<Goal>()).count == 4)
    }

    @Test func createGoalTakesAnOfferedPeriodAndRefusesAnyOther() async throws {
        let actions = actions()
        let wednesday = try await actions.createGoal(title: "Next week", horizon: .week, period: day(4, 1), parentID: nil)
        let may = try await actions.createGoal(title: "May", horizon: .month, period: day(5, 20), parentID: nil)
        #expect(wednesday.periodStart == nextWeek)
        #expect(may.periodStart == day(5, 1))

        for refused in [day(4, 6), day(3, 16)] {
            await #expect(throws: PlannerError.periodNotOffered(.week)) {
                try await actions.createGoal(title: "Too far", horizon: .week, period: refused, parentID: nil)
            }
        }
        for refused in [day(6, 1), day(2, 27)] {
            await #expect(throws: PlannerError.periodNotOffered(.month)) {
                try await actions.createGoal(title: "Too far", horizon: .month, period: refused, parentID: nil)
            }
        }
        await #expect(throws: PlannerError.blankGoalTitle) {
            try await actions.createGoal(title: "  ", horizon: .week, period: nil, parentID: nil)
        }
        #expect(try store.fetch(FetchDescriptor<Goal>()).count == 2)
    }

    @Test func createGoalRefusesAParentThatDoesntFitOrIsClosed() async throws {
        let april = try goal("April", .month, start: day(4, 1))
        let week = try goal("A week", .week)
        let closed = try goal("Old project", .project)
        try closed.close(.dropped, now: store.now, in: context)
        let march = try goal("March", .month)
        let actions = actions()

        await #expect(throws: PlannerError.parentDoesntFit("April")) {
            try await actions.createGoal(title: "This week", horizon: .week, period: nil, parentID: april.id)
        }
        await #expect(throws: PlannerError.parentDoesntFit("A week")) {
            try await actions.createGoal(title: "This week", horizon: .week, period: nil, parentID: week.id)
        }
        await #expect(throws: PlannerError.goalClosed("Old project")) {
            try await actions.createGoal(title: "This month", horizon: .month, period: nil, parentID: closed.id)
        }
        await #expect(throws: PlannerError.goalNotFound) {
            try await actions.createGoal(title: "This week", horizon: .week, period: nil, parentID: UUID())
        }
        let made = try await actions.createGoal(title: "This week", horizon: .week, period: nil, parentID: march.id)
        #expect(made.parent?.id == march.id)
        #expect(try store.fetch(FetchDescriptor<Goal>()).count == 5)
    }

    /// The planning day syncs, and can arrive in the import the write
    /// waits for: the period written is worked out after the wait.
    @Test func createGoalWorksOutItsPeriodAgainAfterTheImport() async throws {
        fakeNow.date = at(0, 20)
        var settings = PlannerActionsTests.settings
        var holds = 1
        let actions = actions(
            isImportHolding: {
                guard holds > 0 else { return false }
                holds -= 1
                // A Saturday planning day arrives: goal weeks run from Sunday.
                settings.planningDay = PlanningDay(weekday: 7)
                return true
            },
            settings: { settings }
        )

        let made = try await actions.createGoal(title: "Ship v1", horizon: .week, period: nil, parentID: nil)

        #expect(made.periodStart == store.today)
        #expect(made.periodEnd == day(4, 4))
    }

    /// Creating a goal doesn't plan the week: the weekly session still runs
    /// and lists it among the goals made for it ahead.
    @Test func createGoalWhileTheWeeklySessionIsDueLeavesItDue() async throws {
        fakeNow.date = at(0, 20)
        let plannedDay = store.day(1)
        let before = WeeklySession.dueWeek(plannedDay: plannedDay, plans: [], weekly: .default, importSettled: true)
        #expect(before?.lowerBound == nextWeek)

        _ = try await actions().createGoal(title: "Ship v1", horizon: .week, period: nil, parentID: nil)

        let plans = try store.fetch(FetchDescriptor<PeriodPlan>())
        #expect(plans.isEmpty)
        #expect(WeeklySession.dueWeek(
            plannedDay: plannedDay, plans: plans.map(\.planned), weekly: .default, importSettled: true
        ) == before)
    }

    // MARK: Close Goal

    @Test func closeGoalRefusesContinueOnAProjectAndBackToParentWithoutOne() async throws {
        let project = try goal("Launch", .project)
        let week = try goal("Week")
        let closed = try goal("Done week")
        try closed.close(.achieved, now: store.now, in: context)
        let actions = actions()

        #expect(throws: PlannerError.cannotContinueProject("Launch")) {
            try actions.closePreview(goalID: project.id, outcome: .continued)
        }
        #expect(throws: PlannerError.noParentToReturnTo("Week")) {
            try actions.closePreview(goalID: week.id, outcome: .returned)
        }
        #expect(throws: PlannerError.goalClosed("Done week")) {
            try actions.closePreview(goalID: closed.id, outcome: .dropped)
        }
        #expect(throws: PlannerError.goalNotFound) { try actions.closePreview(goalID: UUID(), outcome: .dropped) }
        // `closeGoal` checks again after the write gate.
        await #expect(throws: PlannerError.cannotContinueProject("Launch")) {
            try await actions.closeGoal(ClosePreview(
                goalID: project.id, title: "Launch", outcome: .continued, openTasks: 0, openSubGoals: 0,
                destination: .noGoal
            ))
        }
        await #expect(throws: PlannerError.noParentToReturnTo("Week")) {
            try await actions.closeGoal(ClosePreview(
                goalID: week.id, title: "Week", outcome: .returned, openTasks: 0, openSubGoals: 0, destination: .noGoal
            ))
        }
        #expect(project.isOpen)
        #expect(week.isOpen)
    }

    /// The Goal screen's Continue (`Goal.continuationStart`): a week left
    /// open past its own continues into this week, even on the planning
    /// evening, where the weekly session would continue it into the next.
    @Test func continueMakesTheSuccessorWhereTheGoalScreenWould() async throws {
        fakeNow.date = at(0, 20)
        let march = try goal("March", .month)
        let stale = try goal("Ship v1", .week, start: day(3, 9), parent: march)
        let first = todo("Write docs", in: stale)
        let second = todo("Fix the build", in: stale)
        todo("Plan", in: stale, done: true)
        try context.save()
        let actions = actions()

        let preview = try actions.closePreview(goalID: stale.id, outcome: .continued)
        #expect(preview.openTasks == 2)
        #expect(preview.openSubGoals == 0)
        #expect(preview.destination == .continuation(.week, start: thisWeek, isCurrent: true, parentID: march.id))

        let closed = try await actions.closeGoal(preview)

        #expect(closed.status == .continued)
        let successor = try #require(first.goal)
        #expect(successor.id == Goal.continuationID(from: stale.id))
        #expect(successor.periodStart == stale.continuationStart(today: store.today, planningDay: .default))
        #expect(successor.periodStart == thisWeek)
        #expect(successor.parent === march)
        #expect(second.goal === successor)
        #expect(!context.hasChanges)
    }

    @Test func achievedMovesTheOpenTasksToTheParentAsThePreviewSaid() async throws {
        let launch = try goal("Q4 launch", .project)
        let week = try goal("Ship v1", parent: launch)
        let task = todo("Write docs", in: week)
        try goal("Sub", .week, parent: launch)
        try context.save()
        let actions = actions()

        let preview = try actions.closePreview(goalID: week.id, outcome: .achieved)
        #expect(preview.destination == .goal(launch.id, "Q4 launch"))
        #expect(preview.openTasks == 1)
        _ = try await actions.closeGoal(preview)

        #expect(week.outcome == .achieved)
        #expect(task.goal === launch)
    }

    // Value: protects=Close Goal's Back to Parent and Drop record that outcome and move open work where the preview said; fails_when=outcome mapping or destination for returned/dropped changes; why_new=only achieved and continued close through closeGoal in tests; seam=none; no_claim=Siri's confirmation step
    @Test func backToParentAndDropCloseAsThePreviewSaid() async throws {
        let launch = try goal("Launch", .project)
        let march = try goal("March", .month, parent: launch)
        let week = try goal("Ship v1", parent: march)
        let monthTask = todo("Write docs", in: march)
        let side = try goal("Side project", .project)
        let sideMonth = try goal("Side month", .month, parent: side)
        let sideTask = todo("Sketch", in: side)
        try context.save()
        let actions = actions()

        let back = try actions.closePreview(goalID: march.id, outcome: .returned)
        #expect(back.destination == .goal(launch.id, "Launch"))
        #expect(back.openTasks == 1)
        #expect(back.openSubGoals == 1)
        let returned = try await actions.closeGoal(back)
        #expect(returned.status == .returned)
        #expect(march.outcome == .returned)
        #expect(monthTask.goal === launch)
        #expect(week.parent === launch)

        let drop = try actions.closePreview(goalID: side.id, outcome: .dropped)
        #expect(drop.destination == .noGoal)
        let dropped = try await actions.closeGoal(drop)
        #expect(dropped.status == .dropped)
        #expect(side.outcome == .dropped)
        #expect(sideTask.goal == nil)
        #expect(sideTask.isOpen)
        #expect(sideMonth.parent == nil)
        #expect(sideMonth.isOpen)
        #expect(!context.hasChanges)
    }

    /// A yes applies only to what it was asked about: a close whose
    /// destination or open work changed before the write is refused.
    @Test func closeGoalRefusesWhenWhatWasConfirmedChangedMeanwhile() async throws {
        let march = try goal("March", .month)
        let april = try goal("April", .month, start: day(4, 1))
        let week = try goal("Ship v1", start: nextWeek, parent: march)
        let task = todo("Write docs", in: week)
        try context.save()
        let actions = actions()
        let preview = try actions.closePreview(goalID: week.id, outcome: .achieved)

        // Synced in meanwhile: the week now counts towards April.
        week.parent = april
        try context.save()

        await #expect(throws: PlannerError.closeChanged("Ship v1")) { try await actions.closeGoal(preview) }
        #expect(week.isOpen)
        #expect(task.goal === week)

        let fresh = try actions.closePreview(goalID: week.id, outcome: .achieved)
        todo("Added meanwhile", in: week)
        try context.save()
        await #expect(throws: PlannerError.closeChanged("Ship v1")) { try await actions.closeGoal(fresh) }
        #expect(week.isOpen)
    }

    /// The new goal goes under the old one's parent: one it got, lost or
    /// changed while Siri asked would put it somewhere else.
    @Test(arguments: [("March", "Launch"), ("March", nil), (nil, "Launch")] as [(String?, String?)])
    func continueRefusesWhenTheParentChangedMeanwhile(asked: String?, synced: String?) async throws {
        let parents = ["March": try goal("March", .month), "Launch": try goal("Launch", .project)]
        let week = try goal("Ship v1", parent: asked.flatMap { parents[$0] })
        try context.save()
        let actions = actions()
        let preview = try actions.closePreview(goalID: week.id, outcome: .continued)

        week.parent = synced.flatMap { parents[$0] }
        try context.save()

        await #expect(throws: PlannerError.closeChanged("Ship v1")) { try await actions.closeGoal(preview) }
        #expect(week.isOpen)
        #expect(try store.fetch(FetchDescriptor<Goal>()).count == 3)

        // Asked again, it goes under the parent it has now.
        _ = try await actions.closeGoal(actions.closePreview(goalID: week.id, outcome: .continued))
        let next = try #require(try store.fetch(FetchDescriptor<Goal>()).first { $0.continuesID == week.id })
        #expect(next.parent?.title == synced)
    }

    // MARK: Get Goals and the suggested goals

    /// One goal of each kind, at midday on Sunday 29 March.
    func everyKindOfGoal() throws {
        try goal("This week")
        let doneThisWeek = try goal("Done this week")
        try doneThisWeek.close(.achieved, now: at(0, 9), in: context)
        try goal("March", .month)
        try goal("Launch", .project)
        try goal("April", .month, start: day(4, 1))
        try goal("Next week", start: nextWeek)
        try goal("Old week", start: day(3, 16))
        try goal("February", .month, start: day(2, 1))
        let droppedEarlier = try goal("Dropped earlier", start: day(3, 16))
        try droppedEarlier.close(.dropped, now: at(-3, 9), in: context)
        let droppedProject = try goal("Dropped project", .project)
        try droppedProject.close(.dropped, now: at(-1, 9), in: context)
    }

    @Test func suggestedGoalsAreEveryOpenGoalCurrentFirst() throws {
        try everyKindOfGoal()

        let titles = try actions().suggestedGoals().map(\.title)

        #expect(titles == [
            "This week", "March", "Launch", "Next week", "April", "Old week", "February",
        ])
    }

    @Test func getGoalsFiltersByHorizonAndPutsClosedGoalsLastLatestFirst() throws {
        try everyKindOfGoal()
        let actions = actions()

        let weeks = try actions.goals(horizon: .week, includeClosed: false)
        #expect(weeks.goals.map(\.title) == ["This week", "Next week", "Old week"])
        #expect(weeks.sections.map(\.group) == [.thisWeek, .upcoming, .overdue])

        let all = try actions.goals(horizon: nil, includeClosed: true)
        #expect(all.goals.map(\.title) == [
            "This week", "March", "Launch", "Next week", "April", "Old week", "February",
            "Done this week", "Dropped project", "Dropped earlier",
        ])
        #expect(all.sections.last?.group == .closed)
        #expect(all.goals.suffix(3).map(\.status) == [.achieved, .dropped, .dropped])

        let closedWeeks = try actions.goals(horizon: .week, includeClosed: true).goals.map(\.title)
        #expect(closedWeeks == ["This week", "Next week", "Old week", "Done this week", "Dropped earlier"])
        #expect(try actions.goals(matching: "WEEK").map(\.title) == [
            "This week", "Next week", "Old week", "Done this week",
        ])
    }

    /// Two copies of one goal (Continue on two devices) read as the one
    /// `SyncRepair` keeps: the earliest created.
    @Test func aDuplicatedGoalIdResolvesToTheEarliestCopy() throws {
        let later = try goal("Later copy")
        later.createdAt = at(0, 10)
        let earliest = try goal("Earliest copy")
        earliest.createdAt = at(0, 9)
        later.id = earliest.id
        try context.save()

        #expect(try actions().goals(ids: [earliest.id]).map(\.title) == ["Earliest copy"])
        #expect(try actions().suggestedGoals().map(\.title) == ["Earliest copy"])
    }

    /// Who deleted the goal before Siri acts: this context, not saved yet,
    /// or another one on the store, as an import from iCloud does.
    enum GoalDeleter: CaseIterable { case hereUnsaved, elsewhere, elsewhereWithUnsavedChangesHere }

    // Value: protects=a goal deleted before Siri acts is left out of reads and refused by Add Task, not attached or resurrected; fails_when=isDeleted/isGone checks in info or canonicalGoals are dropped; why_new=existing tests use only an unknown UUID; seam=none; no_claim=the import's merge timing
    @Test(arguments: GoalDeleter.allCases) func aGoalDeletedBeforeSiriActsIsLeftOutAndRefused(
        deleter: GoalDeleter
    ) async throws {
        let week = try goal("Ship v1")
        let task = todo("Write docs", in: week)
        try context.save()
        switch deleter {
        case .hereUnsaved:
            context.delete(week)
        case .elsewhere, .elsewhereWithUnsavedChangesHere:
            let other = ModelContext(store.container)
            other.delete(try #require(other.model(for: week.persistentModelID) as? Goal))
            try other.save()
            if deleter == .elsewhereWithUnsavedChangesHere { task.notes = "Not saved yet" }
        }
        let actions = actions()

        #expect(try actions.tasks(ids: [task.id]).first?.goal == nil)
        #expect(try actions.goals(ids: [week.id]).isEmpty)
        #expect(try actions.suggestedGoals().isEmpty)
        await #expect(throws: PlannerError.goalNotFound) {
            try await actions.addTask(title: "Fix the build", estimateMinutes: nil, notes: nil, goalID: week.id)
        }
        #expect(try ModelContext(store.container).fetchCount(FetchDescriptor<Goal>()) == (deleter == .hereUnsaved ? 1 : 0))
    }

    // MARK: Get Unreviewed Days

    @Test func unreviewedDaysIncludeTodayOnlyFromTheEveningStart() throws {
        store.block(store.todo("Friday"), day: -2)
        store.block(store.todo("Saturday"), day: -1, outcome: .done, actualMinutes: 30)
        store.review(day: -1)
        store.block(store.todo("Today"), day: 0)
        store.block(store.todo("Tomorrow"), day: 1)
        try context.save()
        let actions = actions()

        fakeNow.date = at(0, 17, 59)
        #expect(try actions.unreviewedDays().days == [store.day(-2)])
        fakeNow.date = at(0, 18)
        #expect(try actions.unreviewedDays().days == [store.day(-2), store.today])
    }

    // MARK: What Siri says

    static let english = Locale(identifier: "en_GB")

    func said(_ resource: LocalizedStringResource) -> String { String(localized: resource) }

    func info(_ title: String, done: Int = 0, total: Int = 0) -> GoalInfo {
        GoalInfo(
            id: UUID(), title: title, notes: "", horizon: .week, periodStart: nil, periodEnd: nil,
            progress: GoalProgress(done: done, total: total), status: .open, timing: nil, parent: nil
        )
    }

    @Test func getGoalsSaysFiveGoalsAtMostByGroup() {
        let page = GoalsPage(sections: [
            .init(group: .thisWeek, goals: [info("Ship v1", done: 2, total: 5), info("Write docs")]),
            .init(group: .projects, goals: [info("Launch", done: 1, total: 1)]),
            .init(group: .overdue, goals: [info("Old", done: 0, total: 3), info("Older"), info("Oldest")]),
        ], horizon: nil)

        #expect(said(page.spokenSummary(locale: Self.english)) == """
            This week: Ship v1, 2 of 5 tasks done; Write docs, no tasks. Projects: Launch, 1 of 1 task done. \
            Still open from earlier: Old, 0 of 3 tasks done; Older, no tasks. And 1 more.
            """)
        #expect(said(GoalsPage(sections: [], horizon: nil).spokenSummary(locale: Self.english))
            == "You have no open goals.")
        #expect(said(GoalsPage(sections: [], horizon: .week).spokenSummary(locale: Self.english))
            == "You have no open weekly goals.")
        #expect(said(GoalsPage(sections: [], horizon: .project).spokenSummary(locale: Self.english))
            == "You have no open projects.")
    }

    @Test func closeGoalAsksAboutWhereTheOpenWorkGoes() {
        let parent = UUID()
        func preview(
            _ outcome: GoalCloseOutcome, tasks: Int, goals: Int = 0, _ destination: ClosePreview.Destination
        ) -> ClosePreview {
            ClosePreview(
                goalID: UUID(), title: "Ship v1", outcome: outcome, openTasks: tasks, openSubGoals: goals,
                destination: destination
            )
        }
        func asked(_ preview: ClosePreview) -> String { said(preview.spokenQuestion(locale: Self.english)) }

        #expect(asked(preview(.achieved, tasks: 2, .goal(parent, "Q4 launch")))
            == "Close “Ship v1” as achieved? Its 2 open tasks move to “Q4 launch”.")
        #expect(asked(preview(.achieved, tasks: 0, .noGoal)) == "Close “Ship v1” as achieved?")
        #expect(asked(preview(.dropped, tasks: 1, goals: 1, .noGoal))
            == "Drop “Ship v1”? Its open task and open goal under it stay open, without a goal.")
        #expect(asked(preview(.continued, tasks: 1, .continuation(.week, start: nextWeek, isCurrent: false, parentID: nil)))
            == "Close “Ship v1” and continue it next week? Its open task moves with it.")
        #expect(asked(preview(.returned, tasks: 3, .goal(parent, "March")))
            == "Close “Ship v1” and hand its work back to “March”? Its 3 open tasks move to “March”.")
        let continued = preview(.continued, tasks: 0, .continuation(.month, start: march, isCurrent: true, parentID: parent))
        #expect(said(continued.spokenResult(locale: Self.english)) == "Continued “Ship v1” into this month.")
        // Value: protects=what Siri says after each kind of close; fails_when=a returned or dropped close is announced as achieved; why_new=only Continue's result line was checked; seam=none; no_claim=localised wording
        func result(_ preview: ClosePreview) -> String { said(preview.spokenResult(locale: Self.english)) }
        #expect(result(preview(.achieved, tasks: 1, .goal(parent, "Q4 launch"))) == "Closed “Ship v1” as achieved.")
        #expect(result(preview(.returned, tasks: 1, .goal(parent, "March"))) == "Handed “Ship v1” back to “March”.")
        #expect(result(preview(.dropped, tasks: 1, .noGoal)) == "Dropped “Ship v1”.")
    }

    @Test func thePlanningDayIsReadFromTheStoredSetting() throws {
        let suite = "GoalActionsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(PlannerSettings.stored(in: defaults).planningDay == .default)
        defaults.set(7, forKey: PlanningDay.key)
        #expect(PlannerSettings.stored(in: defaults).planningDay == PlanningDay(weekday: 7))
    }
}

/// Goal writes whose save throws, on a real read-only store.
@Suite("Planner actions, goals, save fails")
struct FailedGoalActionsTests {
    /// The change stays pending after a failed save, so a retry saves it
    /// again rather than calling the task already on the goal.
    @Test func aFailedSetTaskGoalThrowsNotSavedAgainOnARetry() async throws {
        let store = try ReadOnlyStore {
            $0.insert(Todo(title: "Write docs", backlogSortIndex: 0))
            $0.insert(Goal(title: "Ship v1", horizon: .project, periodStart: nil))
        }
        defer { store.remove() }
        let actions = PlannerActions(
            context: store.context, clock: DayClock(notificationCenter: NotificationCenter()), isImportHolding: { false }
        )
        let task = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let goal = try #require(try store.fetch(FetchDescriptor<Goal>()).first)

        await #expect(throws: PlannerError.notSaved) {
            try await actions.setTaskGoal(taskID: task.id, goalID: goal.id)
        }
        await #expect(throws: PlannerError.notSaved) {
            try await actions.setTaskGoal(taskID: task.id, goalID: goal.id)
        }
    }
}

extension FailedGoalActionsTests {
    /// A close whose save failed stays pending, the goal reading closed: the
    /// preview reports it as pending rather than refusing a closed goal, and
    /// the close saves it again.
    @Test func aFailedCloseGoalIsSavedAgainThroughTheWholeFlow() async throws {
        let store = try ReadOnlyStore {
            let goal = Goal(title: "Ship v1", horizon: .project, periodStart: nil)
            $0.insert(goal)
            let todo = Todo(title: "Write docs", backlogSortIndex: 0)
            $0.insert(todo)
            todo.goal = goal
        }
        defer { store.remove() }
        let actions = PlannerActions(
            context: store.context, clock: DayClock(notificationCenter: NotificationCenter()), isImportHolding: { false }
        )
        let goal = try #require(try store.fetch(FetchDescriptor<Goal>()).first)

        let preview = try actions.closePreview(goalID: goal.id, outcome: .dropped)
        #expect(!preview.isPending)
        await #expect(throws: PlannerError.goalNotSaved) { try await actions.closeGoal(preview) }
        #expect(!goal.isOpen)

        let retry = try actions.closePreview(goalID: goal.id, outcome: .dropped)
        #expect(retry.isPending)
        #expect(retry.openTasks == preview.openTasks)
        await #expect(throws: PlannerError.goalNotSaved) { try await actions.closeGoal(retry) }
        // Another outcome is a fresh close of a goal that reads closed.
        #expect(throws: PlannerError.goalClosed("Ship v1")) {
            try actions.closePreview(goalID: goal.id, outcome: .achieved)
        }
        // Asking about it leaves the close that failed pending.
        #expect(try actions.closePreview(goalID: goal.id, outcome: .dropped).isPending)
        await #expect(throws: PlannerError.goalNotSaved) { try await actions.closeGoal(preview) }
    }

    /// Only the close that failed is saved again without a question: once
    /// the goal was reopened and closed in the app, it's just closed, the
    /// same way too.
    @Test func aFailedCloseThatWasClosedAgainInTheAppIsNoLongerPending() async throws {
        let store = try ReadOnlyStore { $0.insert(Goal(title: "Ship v1", horizon: .project, periodStart: nil)) }
        defer { store.remove() }
        let actions = PlannerActions(
            context: store.context, clock: DayClock(notificationCenter: NotificationCenter()), isImportHolding: { false }
        )
        let goal = try #require(try store.fetch(FetchDescriptor<Goal>()).first)
        let preview = try actions.closePreview(goalID: goal.id, outcome: .dropped)
        await #expect(throws: PlannerError.goalNotSaved) { try await actions.closeGoal(preview) }

        #expect(throws: (any Error).self) { try goal.reopen(in: store.context) }
        #expect(goal.isOpen)
        #expect(goal.markClosed(.dropped, now: .now.addingTimeInterval(60), in: store.context) == .closed)

        #expect(throws: PlannerError.goalClosed("Ship v1")) {
            try actions.closePreview(goalID: goal.id, outcome: .dropped)
        }
    }
}

extension FailedGoalActionsTests {
    // Value: protects=Create Goal whose save fails says it couldn't save, leaving no goal behind; fails_when=the save error surfaces raw or as a blank title, or the unsaved goal lingers in Siri's reads; why_new=no test fails a createGoal save; seam=none; no_claim=what a later successful save does
    @Test func aFailedCreateGoalThrowsGoalNotSavedAndLeavesNoGoal() async throws {
        let store = try ReadOnlyStore { $0.insert(Goal(title: "Launch", horizon: .project, periodStart: nil)) }
        defer { store.remove() }
        let actions = PlannerActions(
            context: store.context, clock: DayClock(notificationCenter: NotificationCenter()), isImportHolding: { false }
        )

        await #expect(throws: PlannerError.goalNotSaved) {
            try await actions.createGoal(title: "Ship v1", horizon: .project, period: nil, parentID: nil)
        }
        // Siri's reads leave out the goal the failed save dropped, which a
        // raw fetch of this context still returns.
        #expect(try actions.suggestedGoals().map(\.title) == ["Launch"])
        #expect(try actions.goals(matching: "Ship").isEmpty)
    }
}

/// Goal reads and writes on a store that fails and then works again.
@Suite("Planner actions, goals, the store recovers")
struct RecoveringGoalActionsTests {
    func actions(_ store: FaultyStore) -> PlannerActions {
        PlannerActions(
            context: store.context, clock: DayClock(notificationCenter: NotificationCenter()), isImportHolding: { false }
        )
    }

    /// A goal achieved on one device and continued on another, so only the
    /// goal that continues it says so, with a finished and an open task.
    func continuedGoalStore() throws -> FaultyStore {
        try FaultyStore {
            let earlier = Goal(title: "Ship v1", horizon: .project, periodStart: nil)
            earlier.outcome = .achieved
            earlier.closedAt = .now
            $0.insert(earlier)
            let next = Goal(title: "Ship v1", horizon: .project, periodStart: nil)
            next.continuesID = earlier.id
            $0.insert(next)
            for title in ["Done", "Open"] {
                let todo = Todo(title: title, backlogSortIndex: 0)
                if title == "Done" { todo.completedAt = .now }
                $0.insert(todo)
                todo.goal = earlier
            }
        }
    }

    func refuseGoalFetchesAfterASave(in store: FaultyStore) -> any NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: store.context, queue: nil) { _ in
            MainActor.assumeIsolated { #expect(throws: Never.self) { try store.refuseGoalFetches() } }
        }
    }

    // MARK: A retried save that succeeds

    /// A close whose save failed, asked for again once saves work: no second
    /// question, the close is in the store, and only then is the goal closed
    /// like any other.
    @Test(arguments: [GoalCloseOutcome.dropped, .continued])
    func aCloseGoalRetriedOnceSavesWorkIsSavedAndDone(outcome: GoalCloseOutcome) async throws {
        let store = try FaultyStore {
            let goal = Goal(title: "Ship v1", horizon: .week, periodStart: CalendarDay(.now))
            $0.insert(goal)
            let todo = Todo(title: "Write docs", backlogSortIndex: 0)
            $0.insert(todo)
            todo.goal = goal
        }
        defer { store.remove() }
        let actions = actions(store)
        let id = try #require(try store.fetch(FetchDescriptor<Goal>()).first?.id)
        /// What's in the store, not in `store.context`: the goal's outcome,
        /// whether its task is under the goal that continues it, and how many
        /// goals there are.
        func stored() throws -> (outcome: Goal.Outcome?, isTaskContinued: Bool, goals: Int) {
            let fresh = ModelContext(store.container)
            let goals = try fresh.fetch(FetchDescriptor<Goal>())
            let task = try #require(try fresh.fetch(FetchDescriptor<Todo>()).first)
            return (goals.first { $0.id == id }?.outcome, task.goal?.continuesID == id, goals.count)
        }

        try store.refuseSaves()
        let preview = try actions.closePreview(goalID: id, outcome: outcome)
        await #expect(throws: PlannerError.goalNotSaved) { try await actions.closeGoal(preview) }
        #expect(try stored() == (nil, false, 1))

        try store.acceptSaves()
        let retry = try actions.closePreview(goalID: id, outcome: outcome)
        #expect(retry.isPending)
        let closed = try await actions.closeGoal(retry)

        let isContinued = outcome == .continued
        #expect(closed.status == (isContinued ? .continued : .dropped))
        #expect(try stored() == (isContinued ? .continued : .dropped, isContinued, isContinued ? 2 : 1))
        #expect(!store.context.hasChanges)
        #expect(throws: PlannerError.goalClosed("Ship v1")) { try actions.closePreview(goalID: id, outcome: outcome) }
    }

    /// Until then the new goal is only in memory. Siri and agents already
    /// speak of it, and of its task as under it, as the app shows them.
    @Test func aGoalWhoseContinueIsntSavedYetIsRead() async throws {
        let store = try FaultyStore {
            let goal = Goal(title: "Ship v1", horizon: .week, periodStart: CalendarDay(.now))
            $0.insert(goal)
            let todo = Todo(title: "Write docs", backlogSortIndex: 0)
            $0.insert(todo)
            todo.goal = goal
        }
        defer { store.remove() }
        let actions = actions(store)
        let id = try #require(try store.fetch(FetchDescriptor<Goal>()).first?.id)
        let task = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        try store.refuseSaves()
        let preview = try actions.closePreview(goalID: id, outcome: .continued)
        await #expect(throws: PlannerError.goalNotSaved) { try await actions.closeGoal(preview) }
        let next = try #require(task.goal)
        #expect(next.continuesID == id)

        #expect(Set(try actions.goals(horizon: nil, includeClosed: true).goals.map(\.id)) == [id, next.id])
        #expect(try actions.tasks(ids: [task.id]).map(\.goal?.id) == [next.id])
    }

    /// Any later save, such as an edit's in the app, stores the close too:
    /// from then on the goal is closed like any other, and closing it again
    /// is refused, not answered as a retry (#193).
    @Test func aFailedCloseStoredByALaterSaveIsAlreadyClosed() async throws {
        let store = try FaultyStore {
            $0.insert(Goal(title: "Ship v1", horizon: .project, periodStart: nil))
            $0.insert(Todo(title: "Write docs", backlogSortIndex: 0))
        }
        defer { store.remove() }
        let actions = actions(store)
        let id = try #require(try store.fetch(FetchDescriptor<Goal>()).first?.id)
        let task = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let preview = try actions.closePreview(goalID: id, outcome: .dropped)
        try store.refuseSaves()
        await #expect(throws: PlannerError.goalNotSaved) { try await actions.closeGoal(preview) }

        try store.acceptSaves()
        task.notes = "Edited in the app"
        try store.context.save()

        #expect(throws: PlannerError.goalClosed("Ship v1")) { try actions.closePreview(goalID: id, outcome: .dropped) }
        await #expect(throws: PlannerError.goalClosed("Ship v1")) { try await actions.closeGoal(preview) }
    }

    @Test func aSetTaskGoalRetriedOnceSavesWorkIsSaved() async throws {
        let store = try FaultyStore {
            $0.insert(Todo(title: "Write docs", backlogSortIndex: 0))
            $0.insert(Goal(title: "Ship v1", horizon: .project, periodStart: nil))
        }
        defer { store.remove() }
        let actions = actions(store)
        let task = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let goal = try #require(try store.fetch(FetchDescriptor<Goal>()).first)
        func storedGoal() throws -> UUID? {
            try ModelContext(store.container).fetch(FetchDescriptor<Todo>()).first?.goal?.id
        }

        try store.refuseSaves()
        await #expect(throws: PlannerError.notSaved) {
            try await actions.setTaskGoal(taskID: task.id, goalID: goal.id)
        }
        #expect(try storedGoal() == nil)

        try store.acceptSaves()
        let set = try await actions.setTaskGoal(taskID: task.id, goalID: goal.id)

        #expect(set.goal?.id == goal.id)
        #expect(try storedGoal() == goal.id)
        #expect(!store.context.hasChanges)
    }

    // MARK: A goal fetch that fails

    @Test func aFailedGoalFetchFailsTheReadRatherThanGiveTheStoredOutcome() throws {
        let store = try continuedGoalStore()
        defer { store.remove() }
        let actions = actions(store)
        let ids = try store.fetch(FetchDescriptor<Todo>()).map(\.id)
        // Read before the fetches fail, and held: only the one that finds
        // which goals were continued is left to fail.
        let goals = try store.fetch(FetchDescriptor<Goal>())
        #expect(try actions.tasks(ids: ids).map(\.goal?.status) == [.continued, .continued])

        try store.refuseGoalFetches()
        #expect(throws: (any Error).self) { try actions.tasks(ids: ids) }

        try store.acceptGoalFetches()
        #expect(try actions.tasks(ids: ids).map(\.goal?.status) == [.continued, .continued])
        #expect(goals.count == 2)
    }

    /// The task is saved as done by the time its goal can't be read: an error
    /// would say it wasn't.
    @Test func aGoalFetchThatFailsAfterAWriteGivesAnUnknownStatusNotAnError() async throws {
        let store = try continuedGoalStore()
        defer { store.remove() }
        let actions = actions(store)
        let open = try #require(try store.fetch(FetchDescriptor<Todo>()).first(where: \.isOpen))
        let goals = try store.fetch(FetchDescriptor<Goal>())
        #expect(try actions.tasks(ids: [open.id]).first?.goal?.status == .continued)
        let observer = refuseGoalFetchesAfterASave(in: store)
        defer { NotificationCenter.default.removeObserver(observer) }

        let completed = try await actions.completeTask(id: open.id)

        #expect(completed.task.status == .done)
        #expect(completed.task.goal?.status == .unknown)
        #expect(goals.count == 2)
    }

    @Test func aGoalFetchThatFailsAfterAGoalClosesGivesAnUnknownStatusNotAnError() async throws {
        let store = try continuedGoalStore()
        defer { store.remove() }
        let actions = actions(store)
        let goal = try #require(try store.fetch(FetchDescriptor<Goal>()).first(where: \.isOpen))
        let preview = try actions.closePreview(goalID: goal.id, outcome: .achieved)
        let observer = refuseGoalFetchesAfterASave(in: store)
        defer { NotificationCenter.default.removeObserver(observer) }

        let closed = try await actions.closeGoal(preview)

        #expect(closed.status == .unknown)
        try store.acceptGoalFetches()
        #expect(try actions.goals(ids: [goal.id]).map(\.status) == [.achieved])
    }
}
