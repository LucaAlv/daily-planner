import Foundation
import SwiftData

/// Puts back a backlog Complete or Delete, or the Timeline's Delete Task, for
/// the undo of either screen (shake or ⌘Z). Made by `Todo.completeUndoably`
/// and `Todo.deleteUndoably`, which note what the plain `complete` and
/// `delete` are about to change.
///
/// Each case restores exactly what its action changed and nothing else, so an
/// edit made in between (a renamed task, a moved block) survives the undo.
nonisolated enum BacklogUndo {
    /// Complete only set `completedAt`.
    case complete(Todo)
    /// Delete cancelled a task with history. It closed the open blocks that
    /// started or were missed as dropped, each kept here with the actual time
    /// it had before, and deleted those still ahead.
    case cancel(Todo, reopened: [ReopenedBlock], removed: [Todo.PlannedBlock])
    /// Delete removed a task without history, with its checklist and any
    /// blocks that hadn't started.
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
        case .cancel(let todo, let reopened, let removed):
            guard !todo.isGone else { return }
            todo.cancelledAt = nil
            todo.leaveClosedGoal()
            for item in reopened where !item.block.isGone && item.block.outcome == .dropped {
                item.block.outcome = nil
                item.block.actualMinutes = item.actualMinutes
            }
            removed.forEach { $0.restore(to: todo, in: context) }
        case .delete(let snapshot):
            // Back already: a rollback undid a Delete whose save failed.
            // Restoring would duplicate it. Only a guard: Review's Finish and
            // sync repair roll back, but never with another screen's change
            // pending. Not `isGone`: right after a rollback, fetches can miss
            // the todo. A saved delete leaves it without a context.
            let original = snapshot.original
            guard original.isDeleted || original.modelContext == nil else { return }
            snapshot.restore(in: context)
        }
        try context.save()
    }
}

extension Todo {
    /// A block Delete removed: still ahead (`Block.isAhead`), so it has no
    /// outcome or time.
    nonisolated struct PlannedBlock {
        /// The deleted block, so Undo doesn't restore one that came back.
        let original: Block
        let id: UUID
        /// Kept too: with a new one, another device that still has the
        /// original could delete the restored block as its second copy
        /// (`SyncRepair`), and then the original as its deletion arrives.
        let copyID: UUID
        let day: CalendarDay
        let startMinute: Int?
        let plannedMinutes: Int

        init(_ block: Block) {
            original = block
            id = block.id
            copyID = block.copyID
            day = block.day
            startMinute = block.startMinute
            plannedMinutes = block.plannedMinutes
        }

        /// Inserts the block again, on `todo`, unless a rollback already
        /// brought it back (see `BacklogUndo.perform`). Doesn't save.
        func restore(to todo: Todo, in context: ModelContext) {
            guard original.isDeleted || original.modelContext == nil else { return }
            let block = Block(todo: todo, day: day, startMinute: startMinute, plannedMinutes: plannedMinutes)
            block.id = id
            block.copyID = copyID
            context.insert(block)
        }
    }

    /// The values, checklist, goal and blocks of a todo without history
    /// (`hasHistory`), kept so a Delete can be undone with the same ids,
    /// order and dates.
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
        let goal: Goal?
        let blocks: [PlannedBlock]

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
            goal = todo.goal
            blocks = (todo.blocks ?? []).map(PlannedBlock.init)
        }

        /// Inserts the todo again, open, with its checklist and blocks. A
        /// goal deleted since is left out; one closed since hands it on, as
        /// for any task that opens again (`leaveClosedGoal`). Doesn't save.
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
            blocks.forEach { $0.restore(to: todo, in: context) }
            if let goal, !goal.isGone {
                todo.goal = goal
                todo.leaveClosedGoal()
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

    /// `delete(includingPlanned:today:now:in:)`, returning how to undo it; nil
    /// when it was refused. A failed save throws `BacklogUndo.SaveFailed` with
    /// the undo, chosen up front as `delete` chooses: no history means deleted.
    func deleteUndoably(
        includingPlanned: Bool = false, today: CalendarDay, now: Date, in context: ModelContext
    ) throws -> BacklogUndo? {
        guard !isGone else { return nil }
        let open = (blocks ?? []).filter(\.isOpen)
        let undo: BacklogUndo = if hasHistory(today: today, now: now) {
            .cancel(
                self,
                reopened: open.filter { !$0.isAhead(today: today, now: now) }.map {
                    BacklogUndo.ReopenedBlock(block: $0, actualMinutes: $0.actualMinutes)
                },
                removed: open.filter { $0.isAhead(today: today, now: now) }.map(PlannedBlock.init)
            )
        } else {
            .delete(Snapshot(self))
        }
        let deletion: Deletion
        do {
            deletion = try delete(includingPlanned: includingPlanned, today: today, now: now, in: context)
        } catch {
            // `delete` throws only from its save, after the change.
            throw BacklogUndo.SaveFailed(undo: undo, underlying: error)
        }
        return deletion == .refused ? nil : undo
    }
}
