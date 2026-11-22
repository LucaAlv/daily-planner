import Foundation
import SwiftData

/// The weekly session: the evening session's two extra pages, Close the Week
/// and Goals for the Week. They show while the planned day's goal week has no
/// `PeriodPlan`: on the planning day's evening that's the week starting
/// tomorrow, and after a missed one it stays true the next morning and every
/// session after, until the pages are finished or skipped.
enum WeeklySession {
    /// The goal week the session sets goals for: the one holding
    /// `plannedDay`, unless it has a `PeriodPlan` or the session is off.
    static func dueWeek(
        plannedDay: Date, plans: [PeriodPlan], weekly: WeeklyPlanning, calendar: Calendar = .current
    ) -> Range<Date>? {
        guard weekly.isOn else { return nil }
        let week = GoalPeriod.week(containing: plannedDay, planningDay: weekly.planningDay, calendar: calendar)
        let isPlanned = plans.contains {
            $0.horizonRaw == Horizon.week.rawValue
                && week.contains(PeriodDay.local($0.periodStart, calendar: calendar))
        }
        return isPlanned ? nil : week
    }

    /// The goals Close the Week lists: every open weekly goal of a week
    /// before `week`, oldest week first, each week in the goals' order.
    static func goalsToClose(
        from goals: [Goal], before week: Range<Date>, planningDay: PlanningDay, calendar: Calendar = .current
    ) -> [Goal] {
        goals
            .compactMap { goal -> (goal: Goal, start: Date)? in
                guard goal.isOpen, goal.horizon == .week,
                      let period = goal.period(planningDay: planningDay, calendar: calendar),
                      period.upperBound <= week.lowerBound
                else { return nil }
                return (goal, period.lowerBound)
            }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                return Goal.isInOrder(lhs.goal, rhs.goal)
            }
            .map(\.goal)
    }

    /// The goals Close the Week's result counts: every weekly goal that
    /// shares a week with one of `closing`, the goals the page lists or this
    /// session closed. A goal closed earlier, in the Goals tab, is in it.
    static func goalsInResult(
        from goals: [Goal], weeksOf closing: [Goal], planningDay: PlanningDay, calendar: Calendar = .current
    ) -> [Goal] {
        func weekStart(_ goal: Goal) -> Date? {
            guard goal.horizon == .week else { return nil }
            return goal.period(planningDay: planningDay, calendar: calendar)?.lowerBound
        }
        let weeks = Set(closing.compactMap(weekStart))
        return goals.filter { goal in weekStart(goal).map(weeks.contains) ?? false }
    }

    /// The goals of `week`, closed ones included, in the goals' order: the
    /// ones continued into it, and any made for it ahead of time.
    static func goals(
        of week: Range<Date>, from goals: [Goal], planningDay: PlanningDay, calendar: Calendar = .current
    ) -> [Goal] {
        goals
            .filter { goal in
                goal.horizon == .week
                    && goal.period(planningDay: planningDay, calendar: calendar)?.lowerBound == week.lowerBound
            }
            .sorted(by: Goal.isInOrder)
    }

    /// What Goals for the Week suggests: each open monthly goal and project
    /// that has open tasks of its own and no goal in `week` under it. A month
    /// that starts after the week is left out. Months before projects, as in
    /// the Part of menu.
    static func suggestions(
        from goals: [Goal], for week: Range<Date>, planningDay: PlanningDay, calendar: Calendar = .current
    ) -> [Goal] {
        let taken = Set(
            self.goals(of: week, from: goals, planningDay: planningDay, calendar: calendar)
                .compactMap { $0.parent?.id }
        )
        return Goal.parentCandidates(for: .week, from: goals).filter { goal in
            guard !taken.contains(goal.id), (goal.todos ?? []).contains(where: \.isOpen) else { return false }
            guard let period = goal.period(planningDay: planningDay, calendar: calendar) else { return true }
            return period.lowerBound < week.upperBound
        }
    }

    /// Closes `goals` as chosen, in one save. A goal without a choice takes
    /// `fill` (Skip passes `.continued`) or stays open. Continue goes into
    /// `week`, however many weeks the goal was left open. Returns the goals
    /// it closed. If the save fails the error is rethrown with every goal
    /// open again, its tasks and goals back under it, and no goal continuing
    /// it. Never `rollback()`, which would also discard every other pending
    /// edit in the shared context (see `Block.removeFromPlan`).
    @discardableResult
    static func close(
        _ goals: [Goal], closing: WeekClosing, filling fill: Goal.Outcome? = nil, into week: Range<Date>,
        now: Date, calendar: Calendar = .current, in context: ModelContext
    ) throws -> [Goal] {
        var closed: [Goal] = []
        var reopen: [() -> Void] = []
        for goal in goals {
            guard let outcome = closing.choice(for: goal) ?? fill else { continue }
            // What `markClosed` moves, as it stood before.
            let todos = (goal.todos ?? []).filter(\.isOpen)
            let children = (goal.children ?? []).filter(\.isOpen)
            let result = goal.markClosed(
                outcome, continuingAt: week.lowerBound, now: now, calendar: calendar, in: context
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
        week: Range<Date>, now: Date, calendar: Calendar = .current, in context: ModelContext
    ) throws {
        let plans = try context.fetch(FetchDescriptor<PeriodPlan>())
        let isPlanned = plans.contains {
            $0.horizonRaw == Horizon.week.rawValue
                && week.contains(PeriodDay.local($0.periodStart, calendar: calendar))
        }
        guard !isPlanned else { return }
        let plan = PeriodPlan(horizon: .week, periodStart: week.lowerBound, plannedAt: now, calendar: calendar)
        context.insert(plan)
        do {
            try context.save()
        } catch {
            context.delete(plan)
            throw error
        }
    }

    /// Starts a weekly goal for `week` under a suggested goal, with its
    /// title. It takes no tasks: Add from Backlog lists the parent's first.
    @discardableResult
    static func startGoal(
        under parent: Goal, in week: Range<Date>, calendar: Calendar = .current, context: ModelContext
    ) throws -> Goal? {
        try Goal.create(
            title: parent.title, horizon: .week, periodStart: week.lowerBound, parent: parent, calendar: calendar,
            in: context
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
    /// while it's open, when `closing` has it on Achieved.
    init(goals: [Goal], closing: WeekClosing = WeekClosing()) {
        for goal in goals {
            self.goals += 1
            let outcome = goal.outcome ?? closing.choice(for: goal)
            if outcome == .achieved { achieved += 1 }
            tasksDone += (goal.todos ?? []).count { $0.completedAt != nil && $0.cancelledAt == nil }
        }
    }

    var line: String {
        "\(achieved) of \(goals) \(goals == 1 ? "goal" : "goals") achieved"
            + " · \(tasksDone) \(tasksDone == 1 ? "task" : "tasks") done"
    }
}
