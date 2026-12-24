import Foundation
import SwiftData

extension Block {
    /// Everything on a block that an action or a review can change.
    nonisolated struct State: Equatable {
        var day: CalendarDay
        var startMinute: Int?
        var plannedMinutes: Int
        var outcomeRaw: String?
        var actualMinutes: Int?
        var completedAt: Date?
        var movedTo: CalendarDay?

        var isOpen: Bool { outcomeRaw == nil }
    }

    /// See `State`. Writes only what differs, so nothing else syncs.
    var state: State {
        get {
            State(
                day: day, startMinute: startMinute, plannedMinutes: plannedMinutes, outcomeRaw: outcomeRaw,
                actualMinutes: actualMinutes, completedAt: completedAt, movedTo: movedTo
            )
        }
        set {
            if day != newValue.day { day = newValue.day }
            if startMinute != newValue.startMinute { startMinute = newValue.startMinute }
            if plannedMinutes != newValue.plannedMinutes { plannedMinutes = newValue.plannedMinutes }
            if outcomeRaw != newValue.outcomeRaw { outcomeRaw = newValue.outcomeRaw }
            if actualMinutes != newValue.actualMinutes { actualMinutes = newValue.actualMinutes }
            if completedAt != newValue.completedAt { completedAt = newValue.completedAt }
            if movedTo != newValue.movedTo { movedTo = newValue.movedTo }
        }
    }
}

/// A block by its ids, for an undo step (see `UndoStep`): one that Undo put
/// back is a new object with the ids of the one before.
nonisolated struct BlockKey: Hashable {
    let id: UUID
    /// Tells it from another device's copy of the same block.
    let copyID: UUID

    init(_ block: Block) {
        id = block.id
        copyID = block.copyID
    }

    /// The block as the store has it now, nil once it's gone.
    func find(in context: ModelContext) -> Block? {
        let id = id, copyID = copyID
        let copies = try? context.fetch(FetchDescriptor<Block>(predicate: #Predicate { $0.id == id }))
        return copies?.first { $0.copyID == copyID && !$0.isDeleted }
    }
}

/// What an action on a block changed on its task. Undo puts back only those
/// values, and of them only the ones still as the action left them, so an
/// edit made in between survives.
nonisolated struct TodoEdit {
    struct State {
        let completedAt: Date?
        let estimateMinutes: Int?
        let preferredDay: CalendarDay?
        let goal: Goal?

        init(_ todo: Todo) {
            completedAt = todo.completedAt
            estimateMinutes = todo.estimateMinutes
            preferredDay = todo.preferredDay
            goal = todo.goal
        }
    }

    let before: State
    let after: State

    /// Call it once the task's blocks are back as they were. Doesn't save.
    func revert(on todo: Todo) {
        if before.estimateMinutes != after.estimateMinutes, todo.estimateMinutes == after.estimateMinutes {
            todo.estimateMinutes = before.estimateMinutes
        }
        if before.preferredDay != after.preferredDay, todo.preferredDay == after.preferredDay {
            todo.preferredDay = before.preferredDay
        }
        guard before.completedAt != after.completedAt || before.goal !== after.goal else { return }
        if before.goal !== after.goal, todo.goal === after.goal, before.goal?.isGone != true {
            todo.goal = before.goal
        }
        // Stays completed while another of its blocks is done, as after an
        // untick (`Block.reopen`).
        if todo.completedAt == after.completedAt, before.completedAt != nil || !todo.hasDoneBlock {
            todo.completedAt = before.completedAt
        }
        todo.leaveClosedGoal()
    }
}

/// Undoes an edit of a block that stays: a tick, a move, a resize. Made by
/// `Block.undoably`.
nonisolated struct BlockEdit: UndoStep {
    enum Action: String {
        case markDone = "Mark Done"
        case markNotDone = "Mark Not Done"
        case move = "Move"
        case resize = "Change Length"
        case moveToAnytime = "Move to Anytime"
        case moveToTimeline = "Move to Timeline"
        case moveToAnotherDay = "Move to Another Day"
    }

    let action: Action
    let block: BlockKey
    let before: Block.State
    let after: Block.State
    let todo: TodoEdit?
    /// Whether another of the task's blocks was done, which keeps the task
    /// done whatever this block is. A copy of this one (iCloud) isn't another.
    let hadOtherDoneBlock: Bool
    let reviews: DayReview.Stamp

    var actionName: String { action.rawValue }

    /// Nothing happens unless the block is just as the edit left it: moved
    /// again, ticked or reviewed since, on this device or another, it stays.
    /// Nor when the block's day was reviewed since, its task was dropped, or
    /// the task has another open block on the day this one would open on. A
    /// task opened again since keeps that too: ticked, the block would be done
    /// in an open task.
    func revert(in context: ModelContext) -> (any UndoStep)? {
        guard let block = block.find(in: context), block.state == after, reviews.isCurrent(in: context),
              let todo = block.todo, todo.cancelledAt == nil
        else { return nil }
        let opensOnDay = before.isOpen && (!after.isOpen || before.day != after.day)
        guard !opensOnDay || !todo.hasOpenBlock(on: before.day, besides: self.block) else { return nil }
        let reopenedSince = todo.completedAt == nil && self.todo?.after.completedAt != nil
        guard before.outcomeRaw != Block.Outcome.done.rawValue || !reopenedSince else { return nil }
        return block.undoably(action, in: context) {
            block.state = before
            self.todo?.revert(on: todo)
            // The other done block may have been opened since, which leaves
            // this untick to open the task, as in `Block.reopen`: even one
            // completed with Mark as Complete, or completed again since, which
            // `TodoEdit` alone would keep. If no other block was done at the
            // edit, a task completed that way (a leftover's) stays completed.
            if before.isOpen, !after.isOpen, hadOtherDoneBlock, !todo.hasDoneBlock {
                todo.completedAt = nil
                todo.leaveClosedGoal()
            }
            return true
        }
    }
}

extension Block {
    /// Makes `change` and returns how to undo it; nil when it reports that
    /// nothing changed. Doesn't save.
    func undoably(_ action: BlockEdit.Action, in context: ModelContext, _ change: () -> Bool) -> BlockEdit? {
        let before = state
        let todoBefore = todo.map(TodoEdit.State.init)
        guard change() else { return nil }
        let after = state
        return BlockEdit(
            action: action, block: BlockKey(self), before: before, after: after,
            todo: todo.flatMap { todo in
                todoBefore.map { TodoEdit(before: $0, after: TodoEdit.State(todo)) }
            },
            hadOtherDoneBlock: (todo?.blocks ?? []).contains { $0.id != id && $0.outcome == .done },
            reviews: DayReview.Stamp(of: [before.day, after.day], in: context)
        )
    }
}

extension Todo {
    /// The rule `SyncRepair.mergeSameDayPlans` keeps: one open plan per task
    /// and day, or it deletes one of them.
    func hasOpenBlock(on day: CalendarDay, besides block: BlockKey) -> Bool {
        (blocks ?? []).contains { $0.isOpen && $0.day == day && BlockKey($0) != block }
    }
}
