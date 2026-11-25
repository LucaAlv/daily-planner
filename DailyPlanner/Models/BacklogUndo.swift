import Foundation
import SwiftData

/// Puts back a backlog Complete or Delete, for the Backlog's undo (shake or
/// ⌘Z). Made by `Todo.completeUndoably` and `Todo.deleteUndoably`, which
/// note what the plain `complete` and `delete` are about to change.
///
/// Each case restores exactly what its action changed and nothing else, so an
/// edit made in between (a renamed task, a moved block) survives the undo.
nonisolated enum BacklogUndo {
    /// Complete only set `completedAt`.
    case complete(Todo)
    /// Delete cancelled a task with history and closed its open blocks as
    /// dropped; each block keeps the actual time it had before.
    case cancel(Todo, reopened: [ReopenedBlock])
    /// Delete removed a never-planned task with its checklist.
    case delete(Todo.Snapshot)

    struct ReopenedBlock {
        let block: Block
        let actualMinutes: Int?
    }

    /// "Complete" or "Delete", for the Undo menu item.
    var actionName: String {
        switch self {
        case .complete: "Complete"
        case .cancel, .delete: "Delete"
        }
    }

    /// Undoes the action and saves. A task deleted since (by another device)
    /// stays deleted. Throws, with the context rolled back, if the save fails.
    func perform(in context: ModelContext) throws {
        switch self {
        case .complete(let todo):
            guard !todo.isGone else { return }
            todo.completedAt = nil
            todo.leaveClosedGoal()
        case .cancel(let todo, let reopened):
            guard !todo.isGone else { return }
            todo.cancelledAt = nil
            for item in reopened where !item.block.isGone && item.block.outcome == .dropped {
                item.block.outcome = nil
                item.block.actualMinutes = item.actualMinutes
            }
        case .delete(let snapshot):
            snapshot.restore(in: context)
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}

extension Todo {
    /// A never-planned todo's values and checklist, kept so a Delete can be
    /// undone with the same id, order and dates.
    nonisolated struct Snapshot {
        struct Item {
            let id: UUID
            let title: String
            let isDone: Bool
            let sortIndex: Double
        }

        let id: UUID
        let title: String
        let notes: String
        let estimateMinutes: Int?
        let backlogSortIndex: Double
        let createdAt: Date
        let checklist: [Item]

        init(_ todo: Todo) {
            id = todo.id
            title = todo.title
            notes = todo.notes
            estimateMinutes = todo.estimateMinutes
            backlogSortIndex = todo.backlogSortIndex
            createdAt = todo.createdAt
            checklist = (todo.checklist ?? []).map {
                Item(id: $0.id, title: $0.title, isDone: $0.isDone, sortIndex: $0.sortIndex)
            }
        }

        /// Inserts the todo again, open, with its checklist. Doesn't save.
        @discardableResult
        func restore(in context: ModelContext) -> Todo {
            let todo = Todo(title: title, estimateMinutes: estimateMinutes, backlogSortIndex: backlogSortIndex)
            todo.id = id
            todo.notes = notes
            todo.createdAt = createdAt
            context.insert(todo)
            for saved in checklist {
                let item = ChecklistItem(title: saved.title, sortIndex: saved.sortIndex)
                item.id = saved.id
                item.isDone = saved.isDone
                context.insert(item)
                item.todo = todo
            }
            return todo
        }
    }

    /// `complete(today:now:in:)`, returning how to undo it; nil when it was
    /// refused.
    func completeUndoably(today: CalendarDay, now: Date, in context: ModelContext) throws -> BacklogUndo? {
        try complete(today: today, now: now, in: context) ? .complete(self) : nil
    }

    /// `delete(today:now:in:)`, returning how to undo it; nil when it was
    /// refused.
    func deleteUndoably(today: CalendarDay, now: Date, in context: ModelContext) throws -> BacklogUndo? {
        guard !isGone else { return nil }
        let snapshot = Snapshot(self)
        let reopened = (blocks ?? []).filter(\.isOpen).map {
            BacklogUndo.ReopenedBlock(block: $0, actualMinutes: $0.actualMinutes)
        }
        switch try delete(today: today, now: now, in: context) {
        case .deleted: return .delete(snapshot)
        case .cancelled: return .cancel(self, reopened: reopened)
        case .refused: return nil
        }
    }
}
