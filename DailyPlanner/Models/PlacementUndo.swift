import Foundation
import SwiftData

/// Undoes a block an action added to the plan (`Todo.planUndoably`) or took
/// off it (`Block.removalUndo`). Each is the other's opposite, so undoing one
/// gives the other, for Redo.
nonisolated struct PlacementUndo: UndoStep {
    enum Action: String {
        /// A drop from the backlog, or an Add to … action.
        case plan = "Plan Task"
        case remove = "Remove"
    }

    /// What was done to the block; undo does the opposite.
    enum Change { case added, removed }

    let action: Action
    let change: Change
    let todoID: UUID
    let block: Todo.PlannedBlock
    /// What it changed on the task: planning fills in an estimate and answers
    /// the day it was marked for.
    let todo: TodoEdit
    /// The task afterwards: whether it was open, and its other open blocks.
    let wasOpen: Bool
    let otherOpenBlocks: Set<BlockKey>

    var actionName: String { action.rawValue }
    var blockID: UUID { block.key.id }

    init(_ action: Action, _ change: Change, block: Todo.PlannedBlock, of todo: Todo, edit: TodoEdit) {
        self.action = action
        self.change = change
        todoID = todo.id
        self.block = block
        self.todo = edit
        wasOpen = todo.isOpen
        otherOpenBlocks = Self.openBlocks(of: todo, besides: block.key)
    }

    func revert(in context: ModelContext) -> (any UndoStep)? {
        guard let todo = Todo.find(todoID, in: context), todo.cancelledAt == nil else { return nil }
        let before = TodoEdit.State(todo)
        switch change {
        case .added:
            // Moved, ticked or reviewed since, it stays.
            guard let added = block.key.find(in: context), added.state == block.state,
                  block.reviews.isCurrent(in: context)
            else { return nil }
            let noted = Todo.PlannedBlock(added, in: context)
            // Out of the relationship first, as in `Block.removeFromPlan`.
            todo.blocks?.removeAll { $0 === added }
            context.delete(added)
            self.todo.revert(on: todo)
            return PlacementUndo(
                action, .removed, block: noted, of: todo, edit: TodoEdit(before: before, after: TodoEdit.State(todo))
            )
        case .removed:
            // Completed, reopened or planned again since, on any day, the
            // task has moved on: the block would be a plan nobody made.
            guard todo.isOpen == wasOpen,
                  Self.openBlocks(of: todo, besides: block.key).isSubset(of: otherOpenBlocks),
                  block.canRestore(to: todo, in: context)
            else { return nil }
            block.restore(to: todo, in: context)
            self.todo.revert(on: todo)
            guard let restored = block.key.find(in: context) else { return nil }
            return PlacementUndo(
                action, .added, block: Todo.PlannedBlock(restored, in: context), of: todo,
                edit: TodoEdit(before: before, after: TodoEdit.State(todo))
            )
        }
    }

    private static func openBlocks(of todo: Todo, besides block: BlockKey) -> Set<BlockKey> {
        Set((todo.blocks ?? []).filter(\.isOpen).map(BlockKey.init)).subtracting([block])
    }
}

extension Todo {
    /// `plan(on:startMinute:minutes:today:in:)`, returning how to undo it; nil
    /// when it was refused. A failed save leaves nothing behind, so there's
    /// nothing to undo either.
    func planUndoably(
        on day: CalendarDay, startMinute: Int?, minutes: Int, today: CalendarDay, in context: ModelContext
    ) throws -> PlacementUndo? {
        guard !isGone else { return nil }
        let before = TodoEdit.State(self)
        guard let block = try plan(on: day, startMinute: startMinute, minutes: minutes, today: today, in: context)
        else { return nil }
        return PlacementUndo(
            .plan, .added, block: PlannedBlock(block, in: context), of: self,
            edit: TodoEdit(before: before, after: TodoEdit.State(self))
        )
    }
}

extension Block {
    /// How to undo `removeFromPlan`, noted before it, since a deleted block
    /// can't be asked afterwards. It holds after a failed save too, which
    /// leaves the removal pending. Nil for a block without a task.
    func removalUndo(in context: ModelContext) -> PlacementUndo? {
        guard let todo else { return nil }
        let state = TodoEdit.State(todo)
        return PlacementUndo(
            .remove, .removed, block: Todo.PlannedBlock(self, in: context), of: todo,
            edit: TodoEdit(before: state, after: state)
        )
    }
}
