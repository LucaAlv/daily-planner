import AppIntents
import Foundation

/// A block of a day's plan, for Shortcuts and Siri: made from the
/// `PlanItemInfo` value `PlannerActions` returns. Read-only; its `id` is the
/// block's own.
struct PlanItemEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Planned Block"
    static let defaultQuery = PlanItemEntityQuery()

    let id: UUID
    /// For the subtitle: a start after midnight reads as the next morning's.
    private let startMinute: Int?

    @Property(title: "Task")
    var task: TodoEntity

    /// The timeline day it belongs to, even when it starts after midnight.
    @Property(title: "Day")
    var day: Date

    /// Empty for an anytime block.
    @Property(title: "Start")
    var start: Date?

    @Property(title: "Minutes")
    var minutes: Int

    @Property(title: "Outcome")
    var outcome: PlanItemOutcome

    init(_ item: PlanItemInfo) {
        id = item.id
        startMinute = item.startMinute
        task = TodoEntity(item.task)
        day = item.day.start(in: .current)
        start = item.start
        minutes = item.minutes
        outcome = item.outcome
    }

    /// "Write report" over "9:00 · 30m" or "Anytime · 30m".
    var displayRepresentation: DisplayRepresentation {
        let length = Estimate.short(minutes: minutes)
        if let startMinute {
            return DisplayRepresentation(
                title: "\(task.title)", subtitle: "\(TimelineHours.label(forMinute: startMinute)) · \(length)"
            )
        }
        return DisplayRepresentation(title: "\(task.title)", subtitle: "Anytime · \(length)")
    }
}

/// Raw values are stored in saved shortcuts: only ever add cases.
extension PlanItemOutcome: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Outcome"
    static let caseDisplayRepresentations: [PlanItemOutcome: DisplayRepresentation] = [
        .open: "Open",
        .done: "Done",
        .moved: "Moved",
        .backlog: "Back to Backlog",
        .dropped: "Dropped",
        .unknown: "Unknown",
    ]
}

/// Finds blocks by id, for saved shortcuts. Nothing to suggest: blocks come
/// from Get Day Plan or Plan Task.
struct PlanItemEntityQuery: EntityQuery {
    /// Registered in `DailyPlannerApp.init`.
    @Dependency private var actions: PlannerActions

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [PlanItemEntity] {
        try actions.planItems(ids: identifiers).map(PlanItemEntity.init)
    }
}
