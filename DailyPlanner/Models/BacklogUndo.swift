import Foundation
import SwiftData

/// Puts back a backlog Complete or Delete, or the Timeline's Delete Task, for
/// the undo of either screen (shake or ⌘Z). Made by `Todo.completeUndoably`
/// and `Todo.deleteUndoably`, which note what the plain `complete` and
/// `delete` are about to change.
///
/// Each case restores exactly what its action changed and nothing else, so an
/// edit made in between (a renamed task, a moved block) survives the undo.
nonisolated enum BacklogUndo: UndoStep {
    /// Complete only set `completedAt`.
    case complete(Todo, Occasion)
    /// Delete cancelled a task with history. It closed the open blocks that
    /// started or were missed as dropped, each kept here with the actual time
    /// it had before, and deleted those still ahead.
    case cancel(Todo, reopened: [ReopenedBlock], removed: [Todo.PlannedBlock], Occasion)
    /// Delete removed a task without history, with its checklist and any
    /// blocks that hadn't started.
    case delete(Todo.Snapshot, Occasion)

    struct ReopenedBlock {
        let block: Block
        let actualMinutes: Int?
        let reviews: DayReview.Stamp
    }

    /// When the action was made and what it was given: its `now` is the
    /// completion or cancellation Undo takes back, and Redo decides as the
    /// action did, by the same clock.
    struct Occasion {
        let today: CalendarDay
        let now: Date
        /// See `Todo.delete`.
        var includingPlanned = false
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

    /// A task deleted since (by another device) stays deleted, and one
    /// reopened, completed or cancelled anew keeps that. So does a task whose
    /// missed session the review ticked since: open again, it would have a
    /// done block. A block isn't opened on a day reviewed since; the task
    /// comes back without it.
    func revert(in context: ModelContext) -> (any UndoStep)? {
        switch self {
        case .complete(let todo, let occasion):
            guard !todo.isGone, todo.completedAt == occasion.now, todo.cancelledAt == nil, !todo.hasDoneBlock
            else { return nil }
            todo.completedAt = nil
            todo.leaveClosedGoal()
            return BacklogRedo(action: .complete, undone: Todo.Snapshot(todo, in: context), occasion: occasion)
        case .cancel(let todo, let reopened, let removed, let occasion):
            guard !todo.isGone, todo.cancelledAt == occasion.now else { return nil }
            todo.cancelledAt = nil
            todo.leaveClosedGoal()
            for item in reopened where !item.block.isGone && item.block.outcome == .dropped {
                guard item.reviews.isCurrent(in: context),
                      !todo.hasOpenBlock(on: item.block.day, besides: BlockKey(item.block))
                else { continue }
                item.block.outcome = nil
                item.block.actualMinutes = item.actualMinutes
            }
            removed.forEach { $0.restore(to: todo, in: context) }
            return BacklogRedo(action: .delete, undone: Todo.Snapshot(todo, in: context), occasion: occasion)
        case .delete(let snapshot, let occasion):
            guard let todo = snapshot.restore(in: context) else { return nil }
            return BacklogRedo(action: .delete, undone: Todo.Snapshot(todo, in: context), occasion: occasion)
        }
    }
}

/// Makes a Complete or Delete again after `BacklogUndo` took it back.
nonisolated struct BacklogRedo: UndoStep {
    enum Action: String {
        case complete = "Complete"
        case delete = "Delete"
    }

    let action: Action
    /// The task as the undo left it: anything done to it since stays.
    let undone: Todo.Snapshot
    let occasion: BacklogUndo.Occasion

    var actionName: String { action.rawValue }

    func revert(in context: ModelContext) -> (any UndoStep)? {
        guard let todo = undone.unchangedTodo(in: context) else { return nil }
        switch action {
        case .complete:
            guard todo.isPlannable(today: occasion.today) else { return nil }
            todo.completedAt = occasion.now
            return BacklogUndo.complete(todo, occasion)
        case .delete:
            return todo.markDeletedUndoably(occasion, in: context)
        }
    }
}

extension Todo {
    /// A block an action took off the store, or may take off again, with all
    /// it held.
    nonisolated struct PlannedBlock {
        /// The deleted block, so Undo doesn't restore one that came back.
        let original: Block
        /// Its `copyID` is kept too: with a new one, another device that
        /// still has the original could delete the restored block as its
        /// second copy (`SyncRepair`), and then the original as its deletion
        /// arrives.
        let key: BlockKey
        let state: Block.State
        let reviews: DayReview.Stamp

        var day: CalendarDay { state.day }

        init(_ block: Block, in context: ModelContext) {
            original = block
            key = BlockKey(block)
            state = block.state
            reviews = DayReview.Stamp(of: [block.day], in: context)
        }

        /// Not when a rollback already brought it back (see
        /// `Snapshot.restore`), when its day was reviewed since, or when it
        /// would be the task's second open block on its day.
        func canRestore(to todo: Todo, in context: ModelContext) -> Bool {
            (original.isDeleted || original.modelContext == nil) && key.find(in: context) == nil
                && reviews.isCurrent(in: context)
                && !(state.isOpen && todo.hasOpenBlock(on: state.day, besides: key))
        }

        /// Inserts the block again, on `todo`, if it can. Doesn't save.
        func restore(to todo: Todo, in context: ModelContext) {
            guard canRestore(to: todo, in: context) else { return }
            let block = Block(
                todo: todo, day: state.day, startMinute: state.startMinute, plannedMinutes: state.plannedMinutes
            )
            block.id = key.id
            block.copyID = key.copyID
            block.state = state
            context.insert(block)
        }
    }

    /// The values, checklist, goal and blocks of a todo, kept so that taking
    /// it away can be undone with the same ids, order and dates.
    nonisolated struct Snapshot {
        struct Item: Hashable {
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
        /// Nil for a Delete's, which only takes open tasks; a logged task's
        /// is set (`CreationUndo`).
        let completedAt: Date?
        let preferredDay: CalendarDay?
        let checklist: [Item]
        let goal: Goal?
        let blocks: [PlannedBlock]

        init(_ todo: Todo, in context: ModelContext) {
            original = todo
            id = todo.id
            title = todo.title
            notes = todo.notes
            estimateMinutes = todo.estimateMinutes
            backlogSortIndex = todo.backlogSortIndex
            createdAt = todo.createdAt
            completedAt = todo.completedAt
            preferredDay = todo.preferredDay
            checklist = (todo.checklist ?? []).map {
                Item(id: $0.id, title: $0.title, isDone: $0.isDone, sortIndex: $0.sortIndex)
            }
            goal = todo.goal
            blocks = (todo.blocks ?? []).map { PlannedBlock($0, in: context) }
        }

        /// The task as the store has it now, if it's still just as noted and
        /// none of its days was reviewed since; nil otherwise. Its place in
        /// the backlog doesn't count: moving another task can renumber it.
        func unchangedTodo(in context: ModelContext) -> Todo? {
            guard let todo = Todo.find(id, in: context) else { return nil }
            let now = Snapshot(todo, in: context)
            let isSame = now.title == title && now.notes == notes && now.estimateMinutes == estimateMinutes
                && now.completedAt == completedAt && now.preferredDay == preferredDay && now.goal === goal
                && Set(now.checklist) == Set(checklist)
                && now.blocks.count == blocks.count
                && blocks.allSatisfy { noted in
                    now.blocks.contains { $0.key == noted.key && $0.state == noted.state }
                        && noted.reviews.isCurrent(in: context)
                }
            return isSame ? todo : nil
        }

        /// Inserts the todo again with its checklist and blocks. A goal
        /// deleted since is left out; one closed since hands it on, as for
        /// any task that opens again (`leaveClosedGoal`). Nil when it's back
        /// already: a rollback undid a Delete whose save failed, and
        /// restoring would duplicate it. Only a guard: Review's Finish and
        /// sync repair roll back, but never with another screen's change
        /// pending. Not `isGone`: right after a rollback, fetches can miss
        /// the todo. A saved delete leaves it without a context. Doesn't save.
        @discardableResult
        func restore(in context: ModelContext) -> Todo? {
            guard original.isDeleted || original.modelContext == nil, Todo.find(id, in: context) == nil
            else { return nil }
            let todo = Todo(title: title, estimateMinutes: estimateMinutes, backlogSortIndex: backlogSortIndex)
            todo.id = id
            todo.notes = notes
            todo.createdAt = createdAt
            todo.completedAt = completedAt
            todo.preferredDay = preferredDay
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

    /// The task with this id as the store has it now, nil once it's gone.
    static func find(_ id: UUID, in context: ModelContext) -> Todo? {
        let todos = try? context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { $0.id == id }))
        return todos?.first { !$0.isDeleted }
    }

    var hasDoneBlock: Bool { (blocks ?? []).contains { $0.outcome == .done } }

    /// `complete(today:now:in:)`, returning how to undo it; nil when it was
    /// refused. A failed save throws `BacklogUndo.SaveFailed` with the undo.
    func completeUndoably(today: CalendarDay, now: Date, in context: ModelContext) throws -> BacklogUndo? {
        let undo = BacklogUndo.complete(self, BacklogUndo.Occasion(today: today, now: now))
        do {
            return try complete(today: today, now: now, in: context) ? undo : nil
        } catch {
            // `complete` throws only from its save, after the change.
            throw BacklogUndo.SaveFailed(undo: undo, underlying: error)
        }
    }

    /// `delete(includingPlanned:today:now:in:)`, returning how to undo it; nil
    /// when it was refused. A failed save throws `BacklogUndo.SaveFailed` with
    /// the undo.
    func deleteUndoably(
        includingPlanned: Bool = false, today: CalendarDay, now: Date, in context: ModelContext
    ) throws -> BacklogUndo? {
        let occasion = BacklogUndo.Occasion(today: today, now: now, includingPlanned: includingPlanned)
        guard let undo = markDeletedUndoably(occasion, in: context) else { return nil }
        do {
            try context.save()
        } catch {
            throw BacklogUndo.SaveFailed(undo: undo, underlying: error)
        }
        return undo
    }

    /// `deleteUndoably` without the save. Notes everything up front, choosing
    /// as `delete` chooses: no history means deleted.
    fileprivate func markDeletedUndoably(_ occasion: BacklogUndo.Occasion, in context: ModelContext) -> BacklogUndo? {
        guard !isGone else { return nil }
        let (today, now) = (occasion.today, occasion.now)
        let open = (blocks ?? []).filter(\.isOpen)
        let undo: BacklogUndo = if hasHistory(today: today, now: now) {
            .cancel(
                self,
                reopened: open.filter { !$0.isAhead(today: today, now: now) }.map {
                    BacklogUndo.ReopenedBlock(
                        block: $0, actualMinutes: $0.actualMinutes, reviews: DayReview.Stamp(of: [$0.day], in: context)
                    )
                },
                removed: open.filter { $0.isAhead(today: today, now: now) }.map { PlannedBlock($0, in: context) },
                occasion
            )
        } else {
            .delete(Snapshot(self, in: context), occasion)
        }
        let deletion = markDeleted(includingPlanned: occasion.includingPlanned, today: today, now: now, in: context)
        return deletion == .refused ? nil : undo
    }
}
