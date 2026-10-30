import Foundation
import SwiftData

// Named `Todo` rather than `Task` to avoid clashing with Swift concurrency's `Task`.
// CloudKit sync requires every attribute to be optional or defaulted and every
// relationship to be optional, so all models follow that rule.
@Model
final class Todo {
    var id: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    /// nil means "not estimated yet".
    var estimateMinutes: Int?
    var backlogSortIndex: Double = 0
    var createdAt: Date = Date.now
    var completedAt: Date?
    /// Set when the todo is dropped during review.
    var cancelledAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \ChecklistItem.todo)
    var checklist: [ChecklistItem]? = []

    @Relationship(deleteRule: .cascade, inverse: \Block.todo)
    var blocks: [Block]? = []

    init(title: String, estimateMinutes: Int? = nil, backlogSortIndex: Double = 0) {
        self.title = title
        self.estimateMinutes = estimateMinutes
        self.backlogSortIndex = backlogSortIndex
    }

    var isOpen: Bool { completedAt == nil && cancelledAt == nil }

    var sortedChecklist: [ChecklistItem] {
        (checklist ?? []).sorted { $0.sortIndex < $1.sortIndex }
    }
}
