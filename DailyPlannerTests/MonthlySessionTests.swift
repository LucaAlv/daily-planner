import Foundation
import SwiftData
import Testing

/// The weekly session's months (goals PR 4): which week sets a month's goals,
/// closing the months before it, and Goals for the Month. The planning day is
/// Sunday unless a test says otherwise.
@Suite("Monthly session")
struct MonthlySessionTests {
    let store: Store
    let calendar = Calendar.localGregorian
    let planningDay = PlanningDay.default

    init() throws { store = try Store() }

    var context: ModelContext { store.context }

    func day(_ day: Int, _ month: Int, _ year: Int = 2026) -> CalendarDay {
        CalendarDay(year: year, month: month, day: day)
    }

    func week(of day: CalendarDay, planningDay: PlanningDay? = nil) -> Range<CalendarDay> {
        GoalPeriod.week(containing: day, planningDay: planningDay ?? self.planningDay)
    }

    func month(_ month: Int, _ year: Int = 2026) -> Range<CalendarDay> {
        GoalPeriod.month(containing: day(1, month, year))
    }

    /// Sunday 29 November 2026, 20:00: the week starting tomorrow counts
    /// towards December.
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 20))! }
    var decemberWeek: Range<CalendarDay> { week(of: day(30, 11)) }

    @discardableResult
    func goal(_ title: String, _ horizon: Horizon, start: CalendarDay? = nil, parent: Goal? = nil) throws -> Goal {
        try #require(try Goal.create(title: title, horizon: horizon, periodStart: start, parent: parent, in: context))
    }

    @discardableResult
    func todo(_ title: String = "Task", in goal: Goal?, done: Bool = false) -> Todo {
        let todo = store.todo(title)
        todo.goal = goal
        if done { todo.completedAt = store.now }
        return todo
    }

    func plans() throws -> [PlannedPeriod] { try context.fetch(FetchDescriptor<PeriodPlan>()).map(\.planned) }

    func dueMonth(planning weekStart: CalendarDay, planningDay: PlanningDay? = nil) throws -> Range<CalendarDay>? {
        WeeklySession.dueMonth(week: week(of: weekStart, planningDay: planningDay), plans: try plans())
    }

    // MARK: Which week sets a month's goals

    /// Each kind of month boundary, with Sunday planning: the week holding a
    /// month's first day counts towards the month that holds its Thursday.
    @Test(arguments: [
        // 1 December 2026 is a Tuesday: the week of Monday 30 November is December's.
        (30, 11, 2026, 12, 2026),
        // The week before it is still November's.
        (23, 11, 2026, 11, 2026),
        // 31 October 2026 is a Saturday: the week of 26 October stays October's…
        (26, 10, 2026, 10, 2026),
        // …and November starts with the week of 2 November.
        (2, 11, 2026, 11, 2026),
        // 1 October 2026 is a Thursday, the week's fourth day: October's.
        (28, 9, 2026, 10, 2026),
        // 1 January 2027 is a Friday: the week of 28 December is December's,
        // and January's goals are set on Sunday 3 January.
        (28, 12, 2026, 12, 2026),
        (4, 1, 2027, 1, 2027),
        // 1 February 2027 is a Monday: the month and its first week start together.
        (1, 2, 2027, 2, 2027),
    ] as [(Int, Int, Int, Int, Int)])
    func theWeekHoldingMostOfAMonthSetsItsGoals(
        weekDay: Int, weekMonth: Int, weekYear: Int, month expectedMonth: Int, year expectedYear: Int
    ) throws {
        #expect(try dueMonth(planning: day(weekDay, weekMonth, weekYear)) == month(expectedMonth, expectedYear))
    }

    /// Planning on Wednesday, the goal week runs Thursday to Wednesday: the
    /// week of Thursday 26 November ends on 2 December, but its fourth day is
    /// Sunday 29 November, so it's November's.
    @Test func theMonthFollowsThePlanningDaysWeek() throws {
        let wednesday = PlanningDay(weekday: 4)
        #expect(try dueMonth(planning: day(26, 11), planningDay: wednesday) == month(11))
        #expect(try dueMonth(planning: day(3, 12), planningDay: wednesday) == month(12))
    }

    /// Once December is planned, its later weeks don't ask again, and
    /// January's first week does.
    @Test func aPlannedMonthIsNotDueAgainUntilTheNextMonth() throws {
        try WeeklySession.finish(month: month(12), now: now, in: context)
        try WeeklySession.finish(month: month(12), now: now, in: context)
        #expect(try plans().count == 1)
        #expect(try plans().first?.horizonRaw == "month")
        #expect(try plans().first?.periodStart == day(1, 12))
        #expect(try dueMonth(planning: day(30, 11)) == nil)
        #expect(try dueMonth(planning: day(14, 12)) == nil)
        #expect(try dueMonth(planning: day(4, 1, 2027)) == month(1, 2027))
    }

    /// A missed first week: the month's goals are still asked for with its
    /// second week. A week's plan never counts for the month.
    @Test func aMonthStaysDueUntilPlanned() throws {
        try WeeklySession.finish(week: decemberWeek, now: now, in: context)
        #expect(try dueMonth(planning: day(7, 12)) == month(12))
    }

    // Value: protects=Next on Goals for the Month then Next on Goals for the Week both writing their plan, and relaunch between them still showing the week but not the month; fails_when=isPlanned/finish stops checking the horizon, so December's plan (1 Dec) counts for the week of 30 Nov and the week is never marked planned; why_new=existing finish tests write a single horizon, and aPlanCountsForTheWeekHoldingItsStart checks only dueWeek, not finish's guard; seam=none; no_claim=PlanView's page switching after each Next
    /// The month's first week: December planned (relaunch before the week's
    /// Next) leaves the week due without the month, and the week's Next
    /// still writes its own plan although December's starts inside it.
    @Test func theMonthsPlanDoesNotPlanItsFirstWeek() throws {
        try WeeklySession.finish(month: month(12), now: now, in: context)
        let due = WeeklySession.dueWeek(
            plannedDay: day(30, 11), plans: try plans(), weekly: .default, importSettled: true
        )
        #expect(due == decemberWeek)
        #expect(try dueMonth(planning: day(30, 11)) == nil)

        try WeeklySession.finish(week: decemberWeek, now: now, in: context)
        #expect(Set(try plans().map(\.horizonRaw)) == ["month", "week"])
        #expect(WeeklySession.dueWeek(
            plannedDay: day(30, 11), plans: try plans(), weekly: .default, importSettled: true
        ) == nil)
    }

    // MARK: Closing months

    /// November's goals close with the first week that counts towards
    /// December, after the weeks' goals; not with the last week of November.
    @Test func closeListsMonthsBeforeThePlannedWeeksMonthAfterTheWeeks() throws {
        let october = try goal("October", .month, start: day(1, 10))
        let november = try goal("November", .month, start: day(1, 11))
        try goal("December", .month, start: day(1, 12))
        let lastWeek = try goal("Last week", .week, start: day(23, 11), parent: november)
        try goal("Project", .project)

        let atDecember = WeeklySession.goalsToClose(
            from: try store.fetch(), before: decemberWeek, planningDay: planningDay
        )
        #expect(atDecember == [lastWeek, october, november])

        let atNovembersLastWeek = WeeklySession.goalsToClose(
            from: try store.fetch(), before: week(of: day(23, 11)), planningDay: planningDay
        )
        #expect(atNovembersLastWeek == [october])
    }

    /// A monthly goal continues into the month of the planned week, not the
    /// one after its own, and not the month holding the week's Monday.
    @Test func aContinuedMonthGoesIntoThePlannedWeeksMonth() throws {
        let october = try goal("Garage", .month, start: day(1, 10))
        let task = todo(in: october)
        var closing = WeekClosing()
        closing.choose(.continued, for: october)
        try WeeklySession.close([october], closing: closing, into: decemberWeek, now: now, in: context)
        let successor = try #require(task.goal)
        #expect(successor.continuesID == october.id)
        #expect(successor.horizon == .month)
        #expect(successor.period(planningDay: planningDay) == month(12))
    }

    /// November continues with weekly goals still open under it: last week's
    /// goal is sent back and its open task lands in December's goal, and a
    /// goal already made for the planned week moves under December too.
    @Test func aMonthContinuedWithWeeksStillOpenUnderIt() throws {
        let project = try goal("Drone", .project)
        let november = try goal("First flight", .month, start: day(1, 11), parent: project)
        let monthTask = todo("Order props", in: november)
        let monthDone = todo("Pick a frame", in: november, done: true)
        let lastWeek = try goal("Wire the motors", .week, start: day(23, 11), parent: november)
        let weekTask = todo("Solder", in: lastWeek)
        let weekDone = todo("Buy wire", in: lastWeek, done: true)
        let planned = try goal("Test hover", .week, start: day(30, 11), parent: november)

        let all: [Goal] = try store.fetch()
        let toClose = WeeklySession.goalsToClose(from: all, before: decemberWeek, planningDay: planningDay)
        #expect(toClose == [lastWeek, november])
        var closing = WeekClosing()
        closing.choose(.returned, for: lastWeek)
        closing.choose(.continued, for: november)
        let closed = try WeeklySession.close(toClose, closing: closing, into: decemberWeek, now: now, in: context)
        #expect(closed == [lastWeek, november])

        let december = try #require(monthTask.goal)
        #expect(december !== november)
        #expect(december.parent === project)
        #expect(december.period(planningDay: planningDay) == month(12))
        #expect(weekTask.goal === december)
        #expect(planned.parent === december)
        #expect(planned.isOpen)
        // The closed goals keep what they achieved.
        #expect(monthDone.goal === november)
        #expect(weekDone.goal === lastWeek)
        #expect(lastWeek.parent === november)
        #expect(!context.hasChanges)

        // Goals for the Month shows the continued goal; the project isn't
        // suggested while December has a goal under it.
        let after: [Goal] = try store.fetch()
        #expect(WeeklySession.goals(of: month(12), .month, from: after, planningDay: planningDay) == [december])
        todo(in: project)
        #expect(WeeklySession.suggestions(from: after, for: month(12), .month, planningDay: planningDay).isEmpty)
    }

    // Value: protects=Skip continuing an undecided month whose week the user dropped; fails_when=close reads each choice after earlier closes, so the dropped week's open task leaves the month's progress and the month turns Achieved; why_new=existing close tests pick every month's outcome; seam=none; no_claim=CloseWeekPage's Skip button
    /// Skip applies the choices the page showed: dropping a month's last week
    /// takes its open task out of the month's progress, and the undecided
    /// month still continues rather than closing as Achieved.
    @Test func skipContinuesAnUndecidedMonthAfterDroppingItsWeek() throws {
        let november = try goal("First flight", .month, start: day(1, 11))
        todo("Pick a frame", in: november, done: true)
        let lastWeek = try goal("Wire the motors", .week, start: day(23, 11), parent: november)
        todo("Solder", in: lastWeek)

        let all: [Goal] = try store.fetch()
        let toClose = WeeklySession.goalsToClose(from: all, before: decemberWeek, planningDay: planningDay)
        #expect(toClose == [lastWeek, november])
        var closing = WeekClosing()
        closing.choose(.dropped, for: lastWeek)
        #expect(closing.choice(for: november) == nil)
        try WeeklySession.close(toClose, closing: closing, filling: .continued, into: decemberWeek, now: now, in: context)

        #expect(lastWeek.outcome == .dropped)
        #expect(november.outcome == .continued)
        let after: [Goal] = try store.fetch()
        #expect(WeeklySession.goals(of: month(12), .month, from: after, planningDay: planningDay).count == 1)
    }

    /// The other order: the week's goal continues after its month did, and
    /// the new week's goal sits under December's goal.
    @Test func aWeekContinuedUnderAContinuedMonth() throws {
        let november = try goal("November", .month, start: day(1, 11))
        let lastWeek = try goal("Last week", .week, start: day(23, 11), parent: november)
        let task = todo(in: lastWeek)
        var closing = WeekClosing()
        closing.choose(.continued, for: lastWeek)
        closing.choose(.continued, for: november)
        try WeeklySession.close([november, lastWeek], closing: closing, into: decemberWeek, now: now, in: context)
        let nextWeek = try #require(task.goal)
        #expect(nextWeek.period(planningDay: planningDay) == decemberWeek)
        #expect(nextWeek.parent?.continuesID == november.id)
        #expect(nextWeek.parent?.period(planningDay: planningDay) == month(12))
    }

    /// The result line counts the months' goals beside the weeks'.
    @Test func theResultCountsTheClosingMonthsGoals() throws {
        let november = try goal("November", .month, start: day(1, 11))
        todo(in: november, done: true)
        let other = try goal("Other", .month, start: day(1, 11))
        todo(in: other)
        let lastWeek = try goal("Last week", .week, start: day(23, 11))
        todo(in: lastWeek, done: true)
        try goal("December", .month, start: day(1, 12))

        let all: [Goal] = try store.fetch()
        let toClose = WeeklySession.goalsToClose(from: all, before: decemberWeek, planningDay: planningDay)
        let reviewed = WeeklySession.goalsInResult(from: all, periodsOf: toClose, planningDay: planningDay)
        #expect(Set(reviewed.map(\.title)) == ["November", "Other", "Last week"])
        #expect(WeekResult(goals: reviewed, closing: WeekClosing(), continuedIDs: Goal.continuedIDs(among: all)).line == "2 of 3 goals achieved · 2 tasks done")
    }

    // Value: protects=the result line counting only the closing week's goals when a week and a month start on the same day; fails_when=goalsInResult keys periods by start date alone (dropping the horizon), so February's monthly goals join the week of 1 February's result; why_new=existing result tests use weeks that start mid-month, where the start dates never collide; seam=none; no_claim=CloseWeekPage's grouping of the listed goals
    /// 1 February 2027 is a Monday: closing that week's goal a week later
    /// doesn't count February's own goal, which isn't closing yet.
    @Test func theResultKeepsAWeekAndAMonthStartingTogetherApart() throws {
        let weekGoal = try goal("First week", .week, start: day(1, 2, 2027))
        todo(in: weekGoal, done: true)
        let february = try goal("February", .month, start: day(1, 2, 2027))
        todo(in: february)

        let all: [Goal] = try store.fetch()
        let toClose = WeeklySession.goalsToClose(from: all, before: week(of: day(8, 2, 2027)), planningDay: planningDay)
        #expect(toClose == [weekGoal])
        let reviewed = WeeklySession.goalsInResult(from: all, periodsOf: toClose, planningDay: planningDay)
        #expect(reviewed == [weekGoal])
        #expect(WeekResult(goals: reviewed, continuedIDs: Goal.continuedIDs(among: all)).line == "1 of 1 goal achieved · 1 task done")
    }

    // MARK: Goals for the Month

    /// Projects with open tasks and no goal this month; one tap starts a
    /// monthly goal under one.
    @Test func monthSuggestionsAreProjectsWithOpenTasksAndNoGoalThisMonth() throws {
        let drone = try goal("Drone", .project)
        todo(in: drone)
        let idle = try goal("Idle", .project)
        todo(in: idle, done: true)
        let garden = try goal("Garden", .project)
        todo(in: garden)
        let november = try goal("November", .month, start: day(1, 11), parent: garden)
        todo(in: november)
        let shed = try goal("Shed", .project)
        todo(in: shed)
        try goal("Shed in January", .month, start: day(1, 1, 2027), parent: shed)

        func suggested() throws -> [String] {
            WeeklySession.suggestions(from: try store.fetch(), for: month(12), .month, planningDay: planningDay)
                .map(\.title)
        }
        // November's goal under Garden doesn't take Garden for December, nor
        // January's goal Shed.
        #expect(try suggested() == ["Drone", "Garden", "Shed"])

        let started = try #require(try WeeklySession.startGoal(under: drone, in: month(12), .month, context: context))
        #expect(started.title == "Drone")
        #expect(started.horizon == .month)
        #expect(started.parent === drone)
        #expect(started.period(planningDay: planningDay) == month(12))
        #expect(try suggested() == ["Garden", "Shed"])
        #expect(WeeklySession.goals(of: month(12), .month, from: try store.fetch(), planningDay: planningDay)
            == [started])
    }

    // MARK: Choosing the month

    /// December's page lists, under Coming Up, the open goals of the two
    /// later months it offers, January first, each month in the goals'
    /// order; not December's own, a closed one, or March, past its choices.
    @Test func aheadGoalsAreTheOpenGoalsOfThePagesLaterMonths() throws {
        #expect(WeeklySession.aheadGoals(after: month(12), from: try store.fetch(), planningDay: planningDay).isEmpty)

        let february = try goal("February", .month, start: day(1, 2, 2027))
        let january = try goal("January", .month, start: day(1, 1, 2027))
        let januaryToo = try goal("January too", .month, start: day(1, 1, 2027))
        let closed = try goal("Closed January", .month, start: day(1, 1, 2027))
        try closed.close(.dropped, now: now, in: context)
        try goal("December", .month, start: day(1, 12))
        try goal("March", .month, start: day(1, 3, 2027))
        try goal("January week", .week, start: day(4, 1, 2027))

        let ahead = WeeklySession.aheadGoals(after: month(12), from: try store.fetch(), planningDay: planningDay)
        #expect(ahead == [january, januaryToo, february])
    }

    /// A goal set on 29 November for December's page's third month waits
    /// under Coming Up in the Goals tab, isn't one of December's, and is on
    /// February's page when the week of Monday 1 February is planned. No
    /// plan is written for February ahead of time.
    @Test func aGoalForTheMonthAfterNextComesBackWithItsMonth() throws {
        let february = GoalPeriod.monthChoices(from: month(12))[2]
        let goal = try goal("Fly a 2 km route", .month, start: february.lowerBound)
        let all: [Goal] = try store.fetch()

        #expect(GoalList(goals: all, today: day(29, 11), planningDay: planningDay).upcoming == [goal])
        #expect(WeeklySession.goals(of: month(12), .month, from: all, planningDay: planningDay).isEmpty)
        let due = try #require(try dueMonth(planning: day(1, 2, 2027)))
        #expect(due == month(2, 2027))
        #expect(WeeklySession.goals(of: due, .month, from: all, planningDay: planningDay) == [goal])
        #expect(try plans().isEmpty)
    }
}
