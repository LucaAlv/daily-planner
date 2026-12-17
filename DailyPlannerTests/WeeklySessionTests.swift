import Foundation
import SwiftData
import Testing

/// The weekly session over an in-memory store. The planning day is Sunday,
/// "today" Sunday 22 November 2026: the goal week of
/// Monday 16 to Sunday 22 ends tonight, and the next starts on Monday 23.
@Suite("Weekly session")
struct WeeklySessionTests {
    let store: Store
    let calendar = Calendar.localGregorian
    let weekly = WeeklyPlanning.default
    let planningDay = PlanningDay.default

    init() throws { store = try Store() }

    var context: ModelContext { store.context }

    func day(_ day: Int, month: Int = 11) -> CalendarDay {
        CalendarDay(year: 2026, month: month, day: day)
    }

    func week(of day: CalendarDay) -> Range<CalendarDay> {
        GoalPeriod.week(containing: day, planningDay: planningDay)
    }

    var nextWeek: Range<CalendarDay> { week(of: day(23)) }
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 22, hour: 20))! }

    @discardableResult
    func goal(_ title: String = "Goal", _ horizon: Horizon = .week, start: CalendarDay? = nil, parent: Goal? = nil) throws -> Goal {
        let periodStart: CalendarDay? = switch horizon {
        case .week: start ?? day(16)
        case .month: start ?? day(1)
        case .project: nil
        }
        return try #require(
            try Goal.create(title: title, horizon: horizon, periodStart: periodStart, parent: parent, in: context)
        )
    }

    @discardableResult
    func todo(_ title: String = "Task", in goal: Goal?, done: Bool = false) -> Todo {
        let todo = store.todo(title)
        todo.goal = goal
        if done { todo.completedAt = store.now }
        return todo
    }

    func plans() throws -> [PlannedPeriod] { try context.fetch(FetchDescriptor<PeriodPlan>()).map(\.planned) }

    func due(
        plannedDay: CalendarDay, weekly: WeeklyPlanning? = nil, importSettled: Bool = true
    ) throws -> Range<CalendarDay>? {
        WeeklySession.dueWeek(
            plannedDay: plannedDay, plans: try plans(), weekly: weekly ?? self.weekly, importSettled: importSettled
        )
    }

    // MARK: When it's due

    /// The planning day's evening plans Monday: its week has no plan yet.
    @Test func itIsDueOnThePlanningDaysEveningForTheWeekStartingTomorrow() throws {
        #expect(try due(plannedDay: day(23)) == nextWeek)
        #expect(nextWeek.lowerBound == day(23))
    }

    /// After a missed evening the morning plans today, in the same week, and
    /// so does every session after it until the week is planned.
    @Test func itStaysDueTheMorningAfterAndLaterInTheWeek() throws {
        #expect(try due(plannedDay: day(23)) == nextWeek)
        #expect(try due(plannedDay: day(24)) == nextWeek)
        #expect(try due(plannedDay: day(29)) == nextWeek)
    }

    /// A first use on a Wednesday evening: Thursday's week was never planned.
    @Test func itIsDueMidWeekOnAFirstUse() throws {
        #expect(try due(plannedDay: day(19)) == week(of: day(16)))
    }

    @Test func aPlannedWeekIsNotDueAndTheNextOneIs() throws {
        try WeeklySession.finish(week: nextWeek, now: now, in: context)
        #expect(try due(plannedDay: day(23)) == nil)
        #expect(try due(plannedDay: day(29)) == nil)
        #expect(try due(plannedDay: day(30)) == week(of: day(30)))
    }

    @Test func offIsNeverDue() throws {
        #expect(try due(plannedDay: day(23), weekly: WeeklyPlanning(planningDay: planningDay, isOn: false)) == nil)
    }

    /// The week is found by the date the plan holds, so a plan written under
    /// another planning day still counts for the week that holds its start,
    /// and a month's plan never does.
    @Test func aPlanCountsForTheWeekHoldingItsStart() throws {
        context.insert(PeriodPlan(horizon: .month, periodStart: day(23)))
        #expect(try due(plannedDay: day(23)) == nextWeek)
        context.insert(PeriodPlan(horizon: .week, periodStart: day(25)))
        #expect(try due(plannedDay: day(23)) == nil)
    }

    // Value: protects=the weekly pages not showing on a device that launched or came back before its first iCloud import, for a week another device planned (TODOS "The weekly session done on one device still shows as due on another"); fails_when=dueWeek ignores importSettled, so an empty store at launch offers the week; why_new=every other dueWeek test assumes the store is current; seam=WeeklySession.dueWeek; no_claim=when the import settles (LaunchImportTests) or PlanView's @Query freshness
    /// The report of 28 November: the Mac planned the month from 1 November
    /// and the week from Monday 23 November at 01:18, and the iPhone launched
    /// at 01:21 before its import brought them. Until the launch's import
    /// settles nothing is due; once the plans are in, nothing is either; and
    /// without them the week is due as before.
    @Test func nothingIsDueUntilTheImportSettles() throws {
        #expect(try due(plannedDay: day(28), importSettled: false) == nil)
        #expect(try due(plannedDay: day(28), importSettled: true) == nextWeek)

        context.insert(PeriodPlan(horizon: .month, periodStart: day(1)))
        context.insert(PeriodPlan(horizon: .week, periodStart: day(23)))
        #expect(try due(plannedDay: day(28), importSettled: true) == nil)
    }

    // Value: protects=Plan's Start waiting for iCloud only when an import could take weekly pages away (review 2026-11-30: it waited every evening, weekly planning off or the week planned); fails_when=startWaits ignores the import, weekly.isOn or a local plan for the week; why_new=new rule; seam=WeeklySession.startWaits; no_claim=that PlanView disables Start on it
    /// An import can only add plans, so it can take the weekly pages away but
    /// never bring them: Start waits only while the local plans leave a week
    /// due.
    @Test func startWaitsOnlyWhileTheImportCouldTakeTheWeekAway() throws {
        func waits(_ weekly: WeeklyPlanning = .default, ready: Bool = false) throws -> Bool {
            WeeklySession.startWaits(plannedDay: day(28), plans: try plans(), weekly: weekly, importReady: ready)
        }
        #expect(try waits())
        #expect(try !waits(ready: true))
        #expect(try !waits(WeeklyPlanning(planningDay: .default, isOn: false)))

        context.insert(PeriodPlan(horizon: .week, periodStart: day(23)))
        #expect(try !waits())
    }

    // Value: protects=a failed PeriodPlan fetch keeping the plans fetched before instead of none (review 2026-11-30: [] read as current reoffered a planned week); fails_when=refresh replaces the plans on failure or doesn't catch up; why_new=new type; seam=FetchedPlans; no_claim=that SwiftData fetches fail in practice
    /// A fetch that fails every time is tried three times, then keeps the
    /// plans it had and returns the last error. It catches up anyway, so the
    /// session isn't held for good.
    @Test func aFailedFetchKeepsThePlansItHad() {
        struct FetchFailed: Error { let call: Int }
        let week = PeriodPlan(horizon: .week, periodStart: day(23))
        var fetched = FetchedPlans()
        #expect(fetched.through == -1)

        #expect(fetched.refresh(through: 0) { [week] } == nil)
        #expect(fetched.plans.map(\.periodStart) == [week.periodStart])

        var calls = 0
        let error = fetched.refresh(through: 1) {
            calls += 1
            throw FetchFailed(call: calls)
        }
        #expect(calls == 3)
        #expect((error as? FetchFailed)?.call == 3)
        #expect(fetched.plans.map(\.periodStart) == [week.periodStart])
        #expect(fetched.through == 1)
    }

    // Value: protects=a PeriodPlan fetch that fails once right after an import not letting the weekly session offer a week another device planned (#139 item 1); fails_when=refresh gives up after its first failed fetch; why_new=new retry; seam=FetchedPlans.refresh; no_claim=that a real failure clears within the immediate retries (no such failure has been seen, only that a failed fetch leaves the same context usable, measured 2026-12-17)
    /// A fetch that fails and then succeeds replaces the plans it had with the
    /// new ones, gives no error, and stops at the first success.
    @Test(arguments: [2, 3])
    func aFailedFetchIsTriedAgain(succeedingOnTry succeedingTry: Int) {
        struct FetchFailed: Error {}
        let earlier = PeriodPlan(horizon: .week, periodStart: day(16))
        let week = PeriodPlan(horizon: .week, periodStart: day(23))
        var fetched = FetchedPlans()
        fetched.refresh(through: 0) { [earlier] }

        var calls = 0
        let error = fetched.refresh(through: 1) {
            calls += 1
            if calls < succeedingTry { throw FetchFailed() }
            return [earlier, week]
        }
        #expect(error == nil)
        #expect(fetched.plans.map(\.periodStart) == [earlier.periodStart, week.periodStart])
        #expect(fetched.through == 1)
        #expect(calls == succeedingTry)
    }

    // Value: protects=the weekly session's fetched plans after an iCloud sign-out purges the store (TODOS "Import hold, smaller follow-ups": FetchedPlans kept PeriodPlan models until the next import end, and a model deleted in the store by another context traps on its first unread value, GoneModel); fails_when=FetchedPlans keeps models whose values are read only later; why_new=no test deleted a fetched plan; seam=FetchedPlans, WeeklySession.dueWeek; no_claim=that a second ModelContext's delete behaves like the mirroring container's store-level purge (here the fetched models' values stay cached and don't trap, 2026-12-06, so the test pins values over models)
    /// A plan fetched after an import, then purged from the store before
    /// anything read it: the week still reads as planned, until the next
    /// import end fetches again. Harmless, since the week was planned.
    @Test func fetchedPlansSurviveAPurge() throws {
        context.insert(PeriodPlan(horizon: .week, periodStart: day(23)))
        try context.save()
        let view = ModelContext(store.container)
        var fetched = FetchedPlans()
        fetched.refresh(through: 0) { try view.fetch(FetchDescriptor<PeriodPlan>()) }

        let purge = ModelContext(store.container)
        for plan in try purge.fetch(FetchDescriptor<PeriodPlan>()) { purge.delete(plan) }
        try purge.save()

        #expect(fetched.plans == [PlannedPeriod(horizon: .week, periodStart: day(23))])
        #expect(WeeklySession.dueWeek(plannedDay: day(28), plans: fetched.plans, weekly: weekly, importSettled: true) == nil)
    }

    @Test func theWeekFollowsThePlanningDay() throws {
        // Planning on Wednesday: the goal week runs Thursday to Wednesday.
        let wednesday = WeeklyPlanning(planningDay: PlanningDay(weekday: 4), isOn: true)
        let due = try #require(try due(plannedDay: day(26), weekly: wednesday))
        #expect(due.lowerBound == day(26))
        #expect(due.upperBound == day(3, month: 12))
    }

    // MARK: Finishing

    /// Next on Goals for the Week with no goal at all is the skip: the week
    /// is planned, once.
    @Test func aSkipWritesThePeriodPlanOnce() throws {
        try WeeklySession.finish(week: nextWeek, now: now, in: context)
        try WeeklySession.finish(week: nextWeek, now: now, in: context)
        let plans = try context.fetch(FetchDescriptor<PeriodPlan>())
        #expect(plans.count == 1)
        #expect(plans.first?.horizonRaw == "week")
        #expect(plans.first?.periodStart == day(23))
        #expect(plans.first?.plannedAt == now)
    }

    // MARK: What closes

    @Test func closeListsOpenWeeklyGoalsOfEarlierWeeksOldestFirst() throws {
        let project = try goal("Drone", .project)
        try goal("Month", .month)
        let second = try goal("This week, second")
        let old = try goal("Two weeks ago", start: day(9))
        let first = try goal("This week, first")
        first.sortIndex = -1
        let achieved = try goal("Done already")
        try achieved.close(.achieved, now: now, in: context)
        try goal("Next week", start: day(23), parent: project)

        let listed = WeeklySession.goalsToClose(
            from: try store.fetch(), before: nextWeek, planningDay: planningDay
        )
        #expect(listed.map(\.title) == ["Two weeks ago", "This week, first", "This week, second"])
        // Mid-week, the week under way isn't closed.
        let midweek = WeeklySession.goalsToClose(
            from: try store.fetch(), before: week(of: day(19)), planningDay: planningDay
        )
        #expect(midweek == [old])
    }

    // MARK: Choices

    @Test func aGoalWithEveryTaskDoneStartsOnAchieved() throws {
        let done = try goal("Done")
        todo(in: done, done: true)
        let half = try goal("Half")
        todo(in: half, done: true)
        todo(in: half)
        let empty = try goal("Empty")

        var closing = WeekClosing()
        #expect(closing.choice(for: done) == .achieved)
        #expect(closing.choice(for: half) == nil)
        #expect(closing.choice(for: empty) == nil)
        #expect(closing.left(in: [done, half, empty]) == 2)

        closing.choose(.continued, for: done)
        closing.choose(.dropped, for: half)
        #expect(closing.choice(for: done) == .continued)
        #expect(closing.left(in: [done, half, empty]) == 1)
    }

    @Test func backToAParentThatIsGoneReadsAsNoChoice() throws {
        let month = try goal("Month", .month)
        let week = try goal("Week", parent: month)
        var closing = WeekClosing()
        closing.choose(.returned, for: week)
        #expect(closing.choice(for: week) == .returned)
        week.setParent(nil)
        #expect(closing.choice(for: week) == nil)
    }

    // MARK: Applying

    @Test func closingAppliesEachOutcome() throws {
        let month = try goal("Month", .month)
        let achieved = try goal("Achieved")
        let achievedDone = todo("a done", in: achieved, done: true)
        let continued = try goal("Continued", parent: month)
        let continuedDone = todo("c done", in: continued, done: true)
        let continuedOpen = todo("c open", in: continued)
        let returned = try goal("Returned", parent: month)
        let returnedOpen = todo("r open", in: returned)
        let dropped = try goal("Dropped")
        let droppedOpen = todo("d open", in: dropped)

        var closing = WeekClosing()
        closing.choose(.continued, for: continued)
        closing.choose(.returned, for: returned)
        closing.choose(.dropped, for: dropped)
        let goals = [achieved, continued, returned, dropped]
        #expect(closing.left(in: goals) == 0)

        let closed = try WeeklySession.close(goals, closing: closing, into: nextWeek, now: now, in: context)
        #expect(closed == goals)
        #expect(goals.map(\.outcome) == [.achieved, .continued, .returned, .dropped])
        #expect(goals.allSatisfy { $0.closedAt == now })
        #expect(achievedDone.goal === achieved)
        #expect(continuedDone.goal === continued)

        let successor = try #require(continuedOpen.goal)
        #expect(successor !== continued)
        #expect(successor.title == "Continued")
        #expect(successor.continuesID == continued.id)
        #expect(successor.parent === month)
        #expect(successor.period(planningDay: planningDay) == nextWeek)

        #expect(returnedOpen.goal === month)
        #expect(droppedOpen.goal == nil)
        #expect(droppedOpen.isOpen)
        #expect(!context.hasChanges)
    }

    /// Two missed weeks: a goal from the week of 9 November continues into
    /// the planned week, not into the one after its own.
    @Test func aGoalLeftOpenForWeeksContinuesIntoThePlannedWeek() throws {
        let old = try goal("Garage", start: day(9))
        let task = todo(in: old)
        var closing = WeekClosing()
        closing.choose(.continued, for: old)
        let weekAfterNext = week(of: day(30))
        try WeeklySession.close([old], closing: closing, into: weekAfterNext, now: now, in: context)
        #expect(task.goal?.period(planningDay: planningDay) == weekAfterNext)
        #expect(WeeklySession.goals(of: weekAfterNext, from: try store.fetch(), planningDay: planningDay).map(\.title)
            == ["Garage"])
    }

    /// Next closes what was chosen; Skip continues the rest.
    @Test func skipContinuesEveryGoalWithoutAChoice() throws {
        let chosen = try goal("Chosen")
        let undecided = try goal("Undecided")
        let task = todo(in: undecided)
        var closing = WeekClosing()
        closing.choose(.dropped, for: chosen)

        let partial = try WeeklySession.close(
            [chosen, undecided], closing: closing, into: nextWeek, now: now, in: context
        )
        #expect(partial == [chosen])
        #expect(undecided.isOpen)

        let rest = try WeeklySession.close(
            [undecided], closing: closing, filling: .continued, into: nextWeek, now: now, in: context
        )
        #expect(rest == [undecided])
        #expect(undecided.outcome == .continued)
        #expect(task.goal?.period(planningDay: planningDay) == nextWeek)
    }

    /// A failed save closes nothing: the goals are open with their tasks, no
    /// goal continues one, and an unsaved edit from elsewhere survives
    /// because nothing is rolled back.
    @Test func aFailedCloseReopensTheGoalsAndLeavesOtherEditsAlone() throws {
        let start = day(16)
        let store = try ReadOnlyStore {
            let month = Goal(title: "Month", horizon: .month, periodStart: day(1))
            $0.insert(month)
            let carried = Goal(title: "Carried", horizon: .week, periodStart: start, sortIndex: 1)
            $0.insert(carried)
            let reached = Goal(title: "Reached", horizon: .week, periodStart: start, sortIndex: 2)
            $0.insert(reached)
            reached.parent = month
            for (title, goal) in [("Carried task", carried), ("Reached task", reached), ("Other", nil)] {
                let todo = Todo(title: title, backlogSortIndex: 0)
                $0.insert(todo)
                todo.goal = goal
            }
        }
        defer { store.remove() }
        let goals = try store.fetch(FetchDescriptor<Goal>())
        let carried = try #require(goals.first { $0.title == "Carried" })
        let reached = try #require(goals.first { $0.title == "Reached" })
        let todos = try store.fetch(FetchDescriptor<Todo>())
        let carriedTask = try #require(todos.first { $0.title == "Carried task" })
        let reachedTask = try #require(todos.first { $0.title == "Reached task" })
        let other = try #require(todos.first { $0.title == "Other" })
        other.title = "Renamed"

        var closing = WeekClosing()
        closing.choose(.continued, for: carried)
        closing.choose(.achieved, for: reached)
        #expect(throws: (any Error).self) {
            try WeeklySession.close(
                [carried, reached], closing: closing, into: nextWeek, now: now, in: store.context
            )
        }
        // The first fetch after a failed save still returns the deleted
        // insert (`FailedCaptureTests.openTitles`).
        _ = try store.fetch(FetchDescriptor<Goal>())
        store.context.processPendingChanges()
        let titles = try store.fetch(FetchDescriptor<Goal>()).map(\.title).sorted()

        #expect(carried.isOpen && reached.isOpen)
        #expect(carried.closedAt == nil && reached.closedAt == nil)
        #expect(carriedTask.goal === carried)
        #expect(reachedTask.goal === reached)
        #expect(titles == ["Carried", "Month", "Reached"])
        #expect(other.title == "Renamed")
    }

    // MARK: The result line

    @Test func theResultCountsAchievedGoalsAndDoneTasks() throws {
        let done = try goal("Done")
        todo(in: done, done: true)
        todo(in: done, done: true)
        let half = try goal("Half")
        todo(in: half, done: true)
        todo(in: half)
        let cancelled = todo(in: half, done: true)
        cancelled.cancelledAt = store.now
        let none = try goal("None")

        var closing = WeekClosing()
        let before = WeekResult(goals: [done, half, none], closing: closing, continuedIDs: Goal.continuedIDs(among: [done, half, none]))
        #expect(before.line == "1 of 3 goals achieved · 3 tasks done")

        closing.choose(.achieved, for: half)
        closing.choose(.dropped, for: none)
        #expect(WeekResult(goals: [done, half, none], closing: closing, continuedIDs: Goal.continuedIDs(among: [done, half, none])).achieved == 2)

        // Once closed, the outcomes speak, without the choices.
        try WeeklySession.close([done, half, none], closing: closing, into: nextWeek, now: now, in: context)
        #expect(WeekResult(goals: [done, half, none], continuedIDs: Goal.continuedIDs(among: [done, half, none])).line == "2 of 3 goals achieved · 3 tasks done")
        #expect(WeekResult(goals: [done], continuedIDs: Goal.continuedIDs(among: [done])).line == "1 of 1 goal achieved · 2 tasks done")
        let single = try goal("Single")
        todo(in: single, done: true)
        #expect(WeekResult(goals: [single], continuedIDs: Goal.continuedIDs(among: [single])).line == "1 of 1 goal achieved · 1 task done")
    }

    /// A goal closed in the Goals tab during the week still counts, with its
    /// tasks; a goal of a week with nothing left to close doesn't.
    @Test func theResultIncludesGoalsClosedBeforeTheSession() throws {
        let first = try goal("First")
        todo(in: first, done: true)
        let second = try goal("Second")
        todo(in: second, done: true)
        let unfinished = try goal("Unfinished")
        todo(in: unfinished)
        let older = try goal("Older", start: day(9))
        let upcoming = try goal("Upcoming", start: day(23))
        let month = try goal("Month", .month)
        try WeeklySession.close(
            [first, second, older], closing: WeekClosing(), filling: .achieved, into: nextWeek, now: now,
            in: context
        )

        let all = [first, second, unfinished, older, upcoming, month]
        let toClose = WeeklySession.goalsToClose(from: all, before: nextWeek, planningDay: planningDay)
        #expect(toClose == [unfinished])
        let reviewed = WeeklySession.goalsInResult(from: all, periodsOf: toClose, planningDay: planningDay)
        #expect(Set(reviewed.map(\.id)) == Set([first, second, unfinished].map(\.id)))
        #expect(WeekResult(goals: reviewed, continuedIDs: Goal.continuedIDs(among: all)).line == "2 of 3 goals achieved · 2 tasks done")

        // After the session closed the last one, its week is still the one counted.
        try WeeklySession.close(
            toClose, closing: WeekClosing(), filling: .dropped, into: nextWeek, now: now, in: context
        )
        let after = WeeklySession.goalsInResult(from: all, periodsOf: [unfinished], planningDay: planningDay)
        #expect(WeekResult(goals: after, continuedIDs: Goal.continuedIDs(among: all)).line == "2 of 3 goals achieved · 2 tasks done")
    }

    // MARK: Suggestions

    @Test func suggestionsAreOpenLongerGoalsWithOpenTasksAndNoGoalThisWeek() throws {
        let project = try goal("Project", .project)
        todo(in: project)
        let month = try goal("Month", .month, parent: project)
        todo(in: month)
        let idle = try goal("Idle project", .project)
        todo(in: idle, done: true)
        let december = try goal("December", .month, start: day(1, month: 12))
        todo(in: december)
        let closed = try goal("Closed project", .project)
        todo(in: closed, done: true)
        try closed.close(.achieved, now: now, in: context)

        func suggested() throws -> [String] {
            WeeklySession.suggestions(from: try store.fetch(), for: nextWeek, planningDay: planningDay).map(\.title)
        }
        // Months before projects; December starts after the week of 23 to 29.
        #expect(try suggested() == ["Month", "Project"])

        let started = try #require(try WeeklySession.startGoal(under: month, in: nextWeek, context: context))
        #expect(started.title == "Month")
        #expect(started.parent === month)
        #expect(started.horizon == .week)
        #expect(started.period(planningDay: planningDay) == nextWeek)
        #expect((started.todos ?? []).isEmpty)
        #expect(try suggested() == ["Project"])

        // The week of 30 November counts towards December.
        let later = WeeklySession.suggestions(
            from: try store.fetch(), for: week(of: day(30)), planningDay: planningDay
        )
        #expect(later.map(\.title) == ["Month", "December", "Project"])
    }
}
