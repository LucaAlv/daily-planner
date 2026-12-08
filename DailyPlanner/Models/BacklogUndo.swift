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

    /// Thrown by `Todo.completeUndoably` and `deleteUndoably` when the action
    /// was made but its save failed: the change stays pending (autosave and
    /// the next save retry it), so the caller still registers `undo`.
    /// Unchecked: it carries models, and it's caught on the main actor where
    /// it was thrown.
    struct SaveFailed: Error, @unchecked Sendable {
        let undo: BacklogUndo
        let underlying: any Error
    }

    /// "Complete" or "Delete", for the Undo menu item.
    var actionName: String {
        switch self {
        case .complete: "Complete"
        case .cancel, .delete: "Delete"
        }
    }

    /// Undoes the action and saves. A task deleted since (by another device)
    /// stays deleted. If the save fails the error is rethrown with the undo
    /// still pending, as the action's own failure leaves it. Never
    /// `rollback()`, which would discard every other pending edit.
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
            // Back already: a rollback elsewhere (Review's Finish, sync
            // repair) undid a Delete whose save failed. Restoring would
            // duplicate it. Not `isGone`: right after a rollback, fetches
            // can miss the todo. A saved delete leaves it without a context.
            let original = snapshot.original
            guard original.isDeleted || original.modelContext == nil else { return }
            snapshot.restore(in: context)
        }
        try context.save()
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

        /// The deleted todo, so Undo doesn't restore one that came back.
        let original: Todo
        let id: UUID
        let title: String
        let notes: String
        let estimateMinutes: Int?
        let backlogSortIndex: Double
        let createdAt: Date
        let checklist: [Item]

        init(_ todo: Todo) {
            original = todo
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
    /// refused. A failed save throws `BacklogUndo.SaveFailed` with the undo.
    func completeUndoably(today: CalendarDay, now: Date, in context: ModelContext) throws -> BacklogUndo? {
        do {
            return try complete(today: today, now: now, in: context) ? .complete(self) : nil
        } catch {
            // `complete` throws only from its save, after the change.
            throw BacklogUndo.SaveFailed(undo: .complete(self), underlying: error)
        }
    }

    /// `delete(today:now:in:)`, returning how to undo it; nil when it was
    /// refused. A failed save throws `BacklogUndo.SaveFailed` with the undo,
    /// chosen up front as `delete` chooses: no blocks means deleted.
    func deleteUndoably(today: CalendarDay, now: Date, in context: ModelContext) throws -> BacklogUndo? {
        guard !isGone else { return nil }
        let blocks = blocks ?? []
        let undo: BacklogUndo = if blocks.isEmpty {
            .delete(Snapshot(self))
        } else {
            .cancel(self, reopened: blocks.filter(\.isOpen).map {
                BacklogUndo.ReopenedBlock(block: $0, actualMinutes: $0.actualMinutes)
            })
        }
        let deletion: Deletion
        do {
            deletion = try delete(today: today, now: now, in: context)
        } catch {
            // `delete` throws only from its save, after the change.
            throw BacklogUndo.SaveFailed(undo: undo, underlying: error)
        }
        return deletion == .refused ? nil : undo
    }
}
