import Foundation
import SwiftData

/// A goal week or month, by its horizon and first day: what the Goals tab's
/// Earlier and a project's weeks link to.
nonisolated struct GoalPeriodKey: Hashable, Sendable {
    let horizon: Horizon
    /// The period's first day, as `GoalPeriod` gave it when the key was
    /// made. Read as a day inside the period: once the planning day changes,
    /// the period holding it under the new setting is the one meant.
    let start: CalendarDay
}

/// The goals of one week or month, with how it went.
struct GoalPeriodRecord: Identifiable {
    let key: GoalPeriodKey
    let period: Range<CalendarDay>
    /// In the goals' order, open ones first.
    let goals: [Goal]

    var id: GoalPeriodKey { key }
    /// How the period went. `continuedIDs` is `Goal.continuedIDs(among:)` of
    /// the list shown. A function, so a row off screen doesn't work it out.
    func result(continuedIDs: Set<UUID>) -> WeekResult { WeekResult(history: goals, continuedIDs: continuedIDs) }
}

/// The Goals tab's Earlier: every past week and month in which a goal was
/// closed, newest first, and the closed projects.
struct GoalHistory {
    /// Newest first: by the period's end, and a month before a week that ends
    /// with it, so a month heads its own last week.
    var periods: [GoalPeriodRecord] = []
    /// Closed projects, the latest closed first.
    var projects: [Goal] = []

    var isEmpty: Bool { periods.isEmpty && projects.isEmpty }

    init(goals: [Goal], today: CalendarDay, planningDay: PlanningDay) {
        let past = goals.filter { $0.timing(today: today, planningDay: planningDay) == .past }
        periods = Self.records(of: past, planningDay: planningDay)
            .filter { record in record.goals.contains { !$0.isOpen } }
        projects = goals
            .filter { $0.horizon == .project && !$0.isOpen }
            .sorted { ($0.closedAt ?? .distantPast, $0.id) > ($1.closedAt ?? .distantPast, $1.id) }
    }

    /// `goals` grouped by their week or month, newest first. Projects are
    /// left out.
    static func records(of goals: [Goal], planningDay: PlanningDay) -> [GoalPeriodRecord] {
        var groups: [GoalPeriodKey: (period: Range<CalendarDay>, goals: [Goal])] = [:]
        for goal in goals {
            guard let period = goal.period(planningDay: planningDay) else { continue }
            let key = GoalPeriodKey(horizon: goal.horizon, start: period.lowerBound)
            groups[key, default: (period, [])].goals.append(goal)
        }
        return groups
            .map { key, group in
                GoalPeriodRecord(key: key, period: group.period, goals: group.goals.sorted(by: isInListOrder))
            }
            .sorted { lhs, rhs in
                if lhs.period.upperBound != rhs.period.upperBound {
                    return lhs.period.upperBound > rhs.period.upperBound
                }
                if lhs.key.horizon != rhs.key.horizon { return lhs.key.horizon.outranks(rhs.key.horizon) }
                return lhs.period.lowerBound > rhs.period.lowerBound
            }
    }

    /// The goals of one week or month, open ones first, for its page.
    static func record(
        of key: GoalPeriodKey, from goals: [Goal], planningDay: PlanningDay
    ) -> GoalPeriodRecord? {
        guard let period = GoalPeriod.period(
            of: key.horizon, containing: key.start, planningDay: planningDay
        ) else { return nil }
        let own = goals.filter { goal in
            goal.horizon == key.horizon
                && goal.period(planningDay: planningDay)?.lowerBound == period.lowerBound
        }
        return records(of: own, planningDay: planningDay).first
    }

    /// Open goals first, then the goals' order, as the Goals tab lists them.
    static func isInListOrder(_ lhs: Goal, _ rhs: Goal) -> Bool {
        if lhs.isOpen != rhs.isOpen { return lhs.isOpen }
        return Goal.isInOrder(lhs, rhs)
    }
}

extension Goal {
    /// The weeks that worked on this goal: every weekly goal under it, at any
    /// depth, grouped by week, newest first. Each record holds only this
    /// goal's weekly goals, not the rest of that week's.
    @MainActor func weeks(planningDay: PlanningDay) -> [GoalPeriodRecord] {
        let weekly = family.filter { $0 !== self && $0.horizon == .week }
        return GoalHistory.records(of: weekly, planningDay: planningDay)
    }

    /// The goal that continued this one: the one whose `continuesID` names
    /// it. Fetched, since the link is an id and not a relationship; nil for a
    /// goal outside a context or one whose successor is gone.
    var continuation: Goal? {
        guard let modelContext else { return nil }
        let own: UUID? = id
        let descriptor = FetchDescriptor<Goal>(predicate: #Predicate { $0.continuesID == own })
        return Self.firstLeft(descriptor, in: modelContext)
    }

    /// The goal this one continues, while it's still in the store.
    var predecessor: Goal? {
        guard let modelContext, let previous = continuesID else { return nil }
        let descriptor = FetchDescriptor<Goal>(predicate: #Predicate { $0.id == previous })
        return Self.firstLeft(descriptor, in: modelContext)
    }

    /// The first made of the goals fetched, for lookups that also run while
    /// `SyncRepair` merges copies. Not a limited fetch: its one row can be a
    /// copy deleted but not saved yet, and the goal that stays is missed.
    private static func firstLeft(_ descriptor: FetchDescriptor<Goal>, in context: ModelContext) -> Goal? {
        let found = try? context.fetch(descriptor)
        return found?.filter { !$0.isDeleted }.min { $0.createdAt < $1.createdAt }
    }
}
