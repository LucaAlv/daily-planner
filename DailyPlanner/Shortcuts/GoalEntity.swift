import AppIntents
import Foundation

/// A goal, for Shortcuts and Siri: made from the `GoalInfo` value
/// `PlannerActions` returns, never from the live model. Its `id` is the
/// goal's own, the same on every device; of two copies sync left with one
/// id, it is the one `SyncRepair` keeps.
struct GoalEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Goal"
    static let defaultQuery = GoalEntityQuery()

    let id: UUID
    /// For the subtitle.
    private let period: Range<CalendarDay>?
    private let progressLabel: String

    @Property(title: "Title")
    var title: String

    @Property(title: "Notes")
    var notes: String

    @Property(title: "Horizon")
    var horizon: Horizon

    /// The first day of its week or month; empty for a project.
    @Property(title: "Period Start")
    var periodStart: Date?

    /// The last day of its week or month; empty for a project.
    @Property(title: "Period End")
    var periodEnd: Date?

    /// "2 of 5 tasks done", sub-goals' tasks included.
    @Property(title: "Progress")
    var progress: String

    @Property(title: "Parent")
    var parent: GoalEntity?

    @Property(title: "Status")
    var status: GoalStatus

    /// Empty for a project.
    @Property(title: "Timing")
    var timing: GoalTiming?

    init(_ goal: GoalInfo) {
        id = goal.id
        if let start = goal.periodStart, let end = goal.periodEnd { period = start..<end.next } else { period = nil }
        progressLabel = goal.progress.label
        title = goal.title
        notes = goal.notes
        horizon = goal.horizon
        periodStart = goal.periodStart?.start(in: .current)
        periodEnd = goal.periodEnd?.start(in: .current)
        progress = goal.progress.spoken
        parent = goal.parent.map(GoalEntity.init)
        status = goal.status
        timing = goal.timing
    }

    /// "Ship v1" over "23 – 29 Mar · 2 of 5", "March 2026 · No tasks" or
    /// "Project · 1 of 3".
    var displayRepresentation: DisplayRepresentation {
        let when = period.map { GoalPeriod.label(for: $0, horizon: horizon) } ?? horizon.title
        return DisplayRepresentation(title: "\(title)", subtitle: "\(when) · \(progressLabel)")
    }
}

// Raw values are stored in saved shortcuts: only ever add cases.

extension Horizon: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Horizon"
    static let caseDisplayRepresentations: [Horizon: DisplayRepresentation] = [
        .week: "Week",
        .month: "Month",
        .project: "Project",
    ]
}

extension GoalStatus: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Goal Status"
    static let caseDisplayRepresentations: [GoalStatus: DisplayRepresentation] = [
        .open: "Open",
        .achieved: "Achieved",
        .continued: "Continued",
        .returned: "Back to Parent",
        .dropped: "Dropped",
        .unknown: "Unknown",
    ]
}

extension GoalTiming: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Timing"
    static let caseDisplayRepresentations: [GoalTiming: DisplayRepresentation] = [
        .current: "Current",
        .upcoming: "Upcoming",
        .past: "Past",
    ]
}

extension GoalCloseOutcome: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Outcome"
    static let caseDisplayRepresentations: [GoalCloseOutcome: DisplayRepresentation] = [
        .achieved: "Achieved",
        .continued: "Continue",
        .returned: "Back to Parent",
        .dropped: "Drop",
    ]
}

/// Finds goals by id and by part of the title, and suggests every open goal:
/// this week's and this month's first, then projects, those still to come
/// and those left open from earlier (`PlannerActions.suggestedGoals`).
struct GoalEntityQuery: EntityStringQuery {
    /// Registered in `DailyPlannerApp.init`.
    @Dependency private var actions: PlannerActions

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [GoalEntity] {
        try actions.goals(ids: identifiers).map(GoalEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [GoalEntity] {
        try actions.goals(matching: string).map(GoalEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [GoalEntity] {
        try actions.suggestedGoals().map(GoalEntity.init)
    }
}
