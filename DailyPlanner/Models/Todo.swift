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

    func hasOpenBlock(onOrAfter day: Date) -> Bool {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        return (blocks ?? []).contains { $0.isOpen && calendar.startOfDay(for: $0.day) >= start }
    }
}

// MARK: - Backlog

extension Todo {
    /// Open todos, for `@Query`. SwiftData predicates can't filter on the
    /// optional to-many `blocks`, so pass the result through `backlog(from:today:)`.
    static var openDescriptor: FetchDescriptor<Todo> {
        FetchDescriptor(predicate: #Predicate { $0.completedAt == nil && $0.cancelledAt == nil })
    }

    /// Open todos with no open block today or later, in backlog order.
    /// A todo whose only open block is in the past is back in the backlog.
    static func backlog(from todos: [Todo], today: Date) -> [Todo] {
        todos
            .filter { $0.isOpen && !$0.hasOpenBlock(onOrAfter: today) }
            .sorted { ($0.backlogSortIndex, $0.createdAt) < ($1.backlogSortIndex, $1.createdAt) }
    }
}
