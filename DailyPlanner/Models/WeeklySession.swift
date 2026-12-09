import Foundation
import SwiftData

/// The weekly session: the evening session's extra pages, Close the Week,
/// Goals for the Month and Goals for the Week. They show while the planned
/// day's goal week has no `PeriodPlan`: on the planning day's evening that's
/// the week starting tomorrow, and after a missed one it stays true the next
/// morning and every session after, until the pages are finished or skipped.
/// The month page also waits for the week's month (`GoalPeriod.month(ofWeek:)`)
/// to have no `PeriodPlan`, so the session planning a month's first week
/// sets that month's goals (goals P6).
enum WeeklySession {
    /// The goal week the session sets goals for: the one holding
    /// `plannedDay`, unless it has a `PeriodPlan` or the session is off.
    /// Nothing is due until `importSettled` (`LaunchImport`): at launch, and
    /// on iPhone and iPad back from the background, the store may not have
    /// the plan another device made yet.
    static func dueWeek(
        plannedDay: CalendarDay, plans: [PlannedPeriod], weekly: WeeklyPlanning, importSettled: Bool
    ) -> Range<CalendarDay>? {
        guard weekly.isOn, importSettled else { return nil }
        let week = GoalPeriod.week(containing: plannedDay, planningDay: weekly.planningDay)
        return isPlanned(week, .week, plans: plans) ? nil : week
    }

    /// The week and month the weekly session's pages are for, as due now.
    nonisolated struct SessionPeriods: Equatable, Sendable {
        var week: Range<CalendarDay>?
        var month: Range<CalendarDay>?
    }

    /// What's due for `plannedDay`: the week (`dueWeek`) and, with it, its
    /// month (`dueMonth`). Nothing until `importReady`.
    static func duePeriods(
        plannedDay: CalendarDay, plans: [PlannedPeriod], weekly: WeeklyPlanning, importReady: Bool
    ) -> SessionPeriods {
        let week = dueWeek(plannedDay: plannedDay, plans: plans, weekly: weekly, importSettled: importReady)
        return SessionPeriods(week: week, month: week.flatMap { dueMonth(week: $0, plans: plans) })
    }

    /// Whether Plan's Start waits for the import: only while it isn't ready
    /// (`LaunchImportWatch.isReady`) and the local plans leave a week due. An
    /// import can only add plans, so it can take the weekly pages away but
    /// never bring them.
    static func startWaits(
        plannedDay: CalendarDay, plans: [PlannedPeriod], weekly: WeeklyPlanning, importReady: Bool
    ) -> Bool {
        !importReady && dueWeek(plannedDay: plannedDay, plans: plans, weekly: weekly, importSettled: true) != nil
    }

    /// The month Goals for the Month sets goals for: the one `week` counts
    /// towards, unless it has a `PeriodPlan`. Asked only for a week whose
    /// pages show, so it's never due on its own, nor before the import has
    /// settled.
    static func dueMonth(week: Range<CalendarDay>, plans: [PlannedPeriod]) -> Range<CalendarDay>? {
        let month = GoalPeriod.month(ofWeek: week)
        return isPlanned(month, .month, plans: plans) ? nil : month
    }

    /// Whether a plan of `horizon` starts inside `period`.
    private static func isPlanned(
        _ period: Range<CalendarDay>, _ horizon: Horizon, plans: [PlannedPeriod]
    ) -> Bool {
        plans.contains {
            $0.horizonRaw == horizon.rawValue && period.contains($0.periodStart)
        }
    }

    /// Where a goal of `horizon` closed while planning `week` continues: the
    /// week itself, or the month it counts towards. Nil for a project.
    static func continuationStart(
        for horizon: Horizon, planning week: Range<CalendarDay>
    ) -> CalendarDay? {
        switch horizon {
        case .week: week.lowerBound
        case .month: GoalPeriod.month(ofWeek: week).lowerBound
        case .project: nil
        }
    }

    /// The goals Close the Week lists: every open weekly goal of a week
    /// before `week`, then every open monthly goal of a month before the one
    /// `week` counts towards. Oldest period first, each in the goals' order.
    /// A week that ends a month (the week of Monday 26 October) closes the
    /// month only once the next week, which counts towards November, is
    /// planned.
    static func goalsToClose(
        from goals: [Goal], before week: Range<CalendarDay>, planningDay: PlanningDay
    ) -> [Goal] {
        let month = GoalPeriod.month(ofWeek: week)
        return goals
            .compactMap { goal -> (goal: Goal, start: CalendarDay)? in
                guard goal.isOpen, let period = goal.period(planningDay: planningDay)
                else { return nil }
                let current = goal.horizon == .week ? week : month
                return period.upperBound <= current.lowerBound ? (goal, period.lowerBound) : nil
            }
            .sorted { lhs, rhs in
                if lhs.goal.horizon != rhs.goal.horizon { return rhs.goal.horizon.outranks(lhs.goal.horizon) }
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                return Goal.isInOrder(lhs.goal, rhs.goal)
            }
            .map(\.goal)
    }

    /// The goals Close the Week's result counts: every goal that shares a
    /// week or month with one of `closing`, the goals the page lists or this
    /// session closed. A goal closed earlier, in the Goals tab, is in it.
    static func goalsInResult(
        from goals: [Goal], periodsOf closing: [Goal], planningDay: PlanningDay
    ) -> [Goal] {
        struct Key: Hashable {
            let horizon: Horizon
            let start: CalendarDay
        }
        func key(_ goal: Goal) -> Key? {
            goal.period(planningDay: planningDay)
                .map { Key(horizon: goal.horizon, start: $0.lowerBound) }
        }
        let periods = Set(closing.compactMap(key))
        return goals.filter { goal in key(goal).map(periods.contains) ?? false }
    }

    /// The goals of `period`, a week or a month as `horizon` says, closed
    /// ones included, in the goals' order: the ones continued into it, and
    /// any made for it ahead of time.
    static func goals(
        of period: Range<CalendarDay>, _ horizon: Horizon = .week, from goals: [Goal], planningDay: PlanningDay
    ) -> [Goal] {
        goals
            .filter { goal in
                goal.horizon == horizon
                    && goal.period(planningDay: planningDay)?.lowerBound == period.lowerBound
            }
            .sorted(by: Goal.isInOrder)
    }

    /// What Goals for the Month lists under Coming Up: the open monthly goals
    /// of the later months its New Goal offers (`GoalPeriod.monthChoices`),
    /// the earlier month first, each month in the goals' order. Closed ones
    /// stay in the Goals tab and on their own month's page.
    static func aheadGoals(
        after month: Range<CalendarDay>, from goals: [Goal], planningDay: PlanningDay
    ) -> [Goal] {
        GoalPeriod.monthChoices(from: month).dropFirst().flatMap { later in
            self.goals(of: later, .month, from: goals, planningDay: planningDay).filter(\.isOpen)
        }
    }

    /// What Goals for the Week (or Month) suggests: each open goal of a
    /// longer horizon that has open tasks of its own and no goal in `period`
    /// under it. For a week that's monthly goals and projects, months first
    /// as in the Part of menu, and a month that starts after the week is
    /// left out; for a month, projects.
    static func suggestions(
        from goals: [Goal], for period: Range<CalendarDay>, _ horizon: Horizon = .week, planningDay: PlanningDay
    ) -> [Goal] {
        let taken = Set(
            self.goals(of: period, horizon, from: goals, planningDay: planningDay)
                .compactMap { $0.parent?.id }
        )
        return Goal.parentCandidates(for: horizon, period: period, from: goals, planningDay: planningDay)
            .filter { goal in !taken.contains(goal.id) && (goal.todos ?? []).contains(where: \.isOpen) }
    }

    /// Closes `goals` as chosen, in one save. A goal without a choice takes
    /// `fill` (Skip passes `.continued`) or stays open. Continue goes into
    /// `week`, or for a monthly goal into the month `week` counts towards,
    /// however long the goal was left open (`continuationStart`). Returns the goals
    /// it closed. If the save fails the error is rethrown with every goal
    /// open again, its tasks and goals back under it, and no goal continuing
    /// it. Never `rollback()`, which would also discard every other pending
    /// edit in the shared context (see `Block.removeFromPlan`).
    @discardableResult
    static func close(
        _ goals: [Goal], closing: WeekClosing, filling fill: Goal.Outcome? = nil, into week: Range<CalendarDay>,
        now: Date, in context: ModelContext
    ) throws -> [Goal] {
        var closed: [Goal] = []
        var reopen: [() -> Void] = []
        // Every outcome as the page showed it, before any goal closes:
        // closing a month's week moves its tasks out of the month's
        // progress, which would otherwise turn the month to Achieved.
        let outcomes = goals.map { closing.choice(for: $0) ?? fill }
        for (goal, outcome) in zip(goals, outcomes) {
            guard let outcome else { continue }
            // What `markClosed` moves, as it stood before.
            let todos = (goal.todos ?? []).filter(\.isOpen)
            let children = (goal.children ?? []).filter(\.isOpen)
            let result = goal.markClosed(
                outcome, continuingAt: continuationStart(for: goal.horizon, planning: week),
                now: now, in: context
            )
            guard result != .refused else { continue }
            closed.append(goal)
            reopen.append {
                for todo in todos { todo.goal = goal }
                for child in children { child.parent = goal }
                goal.outcome = nil
                goal.closedAt = nil
                if case .continued(let successor) = result {
                    successor.parent = nil
                    context.delete(successor)
                }
            }
        }
        do {
            try context.save()
        } catch {
            // Newest first: a goal closed after its parent goes back under
            // the parent before the parent takes its goals back.
            for undo in reopen.reversed() { undo() }
            throw error
        }
        return closed
    }

    /// Marks `week` as planned: Next on Goals for the Week, with or without
    /// goals, so the pages don't return the next evening. Writes nothing when
    /// the week already has its `PeriodPlan`. Saves; on failure the plan is
    /// taken out again and the error is rethrown.
    static func finish(
        week: Range<CalendarDay>, now: Date, in context: ModelContext
    ) throws {
        try finish(week, .week, now: now, in: context)
    }

    /// Marks `month` as planned: Next on Goals for the Month. As `finish(week:)`.
    static func finish(
        month: Range<CalendarDay>, now: Date, in context: ModelContext
    ) throws {
        try finish(month, .month, now: now, in: context)
    }

    private static func finish(
        _ period: Range<CalendarDay>, _ horizon: Horizon, now: Date, in context: ModelContext
    ) throws {
        let plans = try context.fetch(FetchDescriptor<PeriodPlan>()).map(\.planned)
        guard !isPlanned(period, horizon, plans: plans) else { return }
        let plan = PeriodPlan(horizon: horizon, periodStart: period.lowerBound, plannedAt: now)
        context.insert(plan)
        do {
            try context.save()
        } catch {
            context.delete(plan)
            throw error
        }
    }

    /// Starts a goal for `period` (a week, or a month as `horizon` says)
    /// under a suggested goal, with its title. It takes no tasks: Add from
    /// Backlog lists the parent's first.
    @discardableResult
    static func startGoal(
        under parent: Goal, in period: Range<CalendarDay>, _ horizon: Horizon = .week,
        context: ModelContext
    ) throws -> Goal? {
        try Goal.create(
            title: parent.title, horizon: horizon, periodStart: period.lowerBound, parent: parent, in: context
        )
    }
}

/// Close the Week's choices, until Next or Skip applies them. A goal whose
/// tasks are all done starts on Achieved.
struct WeekClosing: Equatable {
    private var picked: [UUID: Goal.Outcome] = [:]

    init() {}

    /// The outcome picked for `goal`, or Achieved while every task of it is
    /// done and nothing was picked. A pick that no longer fits (Back to a
    /// parent that's gone) reads as none.
    func choice(for goal: Goal) -> Goal.Outcome? {
        if let outcome = picked[goal.id] {
            return outcome == .returned && goal.parent == nil ? nil : outcome
        }
        let progress = goal.progress
        return progress.total > 0 && progress.open == 0 ? .achieved : nil
    }

    mutating func choose(_ outcome: Goal.Outcome, for goal: Goal) {
        picked[goal.id] = outcome
    }

    /// How many of `goals` still wait for a choice.
    func left(in goals: [Goal]) -> Int {
        goals.count { choice(for: $0) == nil }
    }
}

/// How a week went: its goals achieved out of all, and the tasks done under
/// them. "2 of 3 goals achieved · 11 tasks done".
struct WeekResult: Equatable {
    var achieved = 0
    var goals = 0
    var tasksDone = 0

    /// Over `goals`, counting a goal as achieved when it closed that way or,
    /// while it's open, when `closing` has it on Achieved. `continuedIDs` is
    /// `Goal.continuedIDs(among:)` of the list the goals come from.
    init(goals: [Goal], closing: WeekClosing = WeekClosing(), continuedIDs: Set<UUID>) {
        for goal in goals {
            self.goals += 1
            let outcome = goal.effectiveOutcome(continuedIDs: continuedIDs) ?? closing.choice(for: goal)
            if outcome == .achieved { achieved += 1 }
            tasksDone += (goal.todos ?? []).count { $0.completedAt != nil && $0.cancelledAt == nil }
        }
    }

    /// How a past week or month went, as it was closed: a goal counts as
    /// achieved only when it closed that way, never on its tasks alone, and
    /// the tasks done are those of the goals and every goal under them, each
    /// once, so a month counts its weeks' work. `continuedIDs` as above.
    init(history goals: [Goal], continuedIDs: Set<UUID>) {
        var counted: Set<PersistentIdentifier> = []
        for goal in goals {
            self.goals += 1
            if goal.effectiveOutcome(continuedIDs: continuedIDs) == .achieved { achieved += 1 }
            for member in goal.family {
                for todo in member.todos ?? [] where todo.completedAt != nil && todo.cancelledAt == nil {
                    if counted.insert(todo.persistentModelID).inserted { tasksDone += 1 }
                }
            }
        }
    }

    var line: String {
        "\(achieved) of \(goals) \(goals == 1 ? "goal" : "goals") achieved"
            + " · \(tasksDone) \(tasksDone == 1 ? "task" : "tasks") done"
    }
}
