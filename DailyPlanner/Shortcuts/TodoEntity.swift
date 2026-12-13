import AppIntents
import Foundation

/// A task, for Shortcuts and Siri: made from the `TaskInfo` value
/// `PlannerActions` returns, never from the live model. Its `id` is the
/// task's own, stable across launches and devices.
struct TodoEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Task"
    static let defaultQuery = TodoEntityQuery()

    let id: UUID

    @Property(title: "Title")
    var title: String

    @Property(title: "Notes")
    var notes: String

    @Property(title: "Estimate (minutes)")
    var estimateMinutes: Int?

    @Property(title: "Status")
    var status: TaskStatus

    /// The day the evening review's Tomorrow marked it for, while that still
    /// counts.
    @Property(title: "Marked For")
    var markedFor: Date?

    @Property(title: "Goal")
    var goal: GoalEntity?

    init(_ task: TaskInfo) {
        id = task.id
        title = task.title
        notes = task.notes
        estimateMinutes = task.estimateMinutes
        status = task.status
        markedFor = task.markedFor?.start(in: .current)
        goal = task.goal.map(GoalEntity.init)
    }

    var displayRepresentation: DisplayRepresentation {
        if let estimateMinutes {
            DisplayRepresentation(title: "\(title)", subtitle: "\(Estimate.short(minutes: estimateMinutes))")
        } else {
            DisplayRepresentation(title: "\(title)")
        }
    }
}

/// Raw values are stored in saved shortcuts: only ever add cases.
extension TaskStatus: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Status"
    static let caseDisplayRepresentations: [TaskStatus: DisplayRepresentation] = [
        .backlog: "Backlog",
        .planned: "Planned",
        .done: "Done",
        .cancelled: "Cancelled",
    ]
}

/// Finds tasks by id and by part of the title, and suggests every open task:
/// today's planned ones first, then the backlog, then the later days'
/// (`PlannerActions.suggestedTasks`). Siri matches the App Shortcuts' task
/// phrases against the suggested names.
struct TodoEntityQuery: EntityStringQuery {
    /// Registered in `DailyPlannerApp.init`.
    @Dependency private var actions: PlannerActions

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [TodoEntity] {
        try actions.tasks(ids: identifiers).map(TodoEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [TodoEntity] {
        try actions.tasks(matching: string).map(TodoEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [TodoEntity] {
        try actions.suggestedTasks().map(TodoEntity.init)
    }
}
