import Foundation
import SwiftData

/// Undoes a task made on the timeline (`Todo.createPlanned`: a hold, a sized
/// drag or a log) by taking the task and its block away again, and brings
/// them back for Redo. Made by `Block.creationUndo`.
nonisolated struct CreationUndo: UndoStep {
    enum Action: String {
        case newTask = "New Task"
        case logWork = "Log Work Done"
    }

    let action: Action
    let made: Todo.Snapshot
    /// Whether the task is there now, so undo takes it away.
    let isThere: Bool

    var actionName: String { action.rawValue }

    /// Only while the task is just as it was made: notes, a checklist or a
    /// goal added since would go with it, and a tick or a review is newer.
    func revert(in context: ModelContext) -> (any UndoStep)? {
        if isThere {
            guard let todo = made.unchangedTodo(in: context) else { return nil }
            let noted = Todo.Snapshot(todo, in: context)
            // Not left to the cascade, which only runs in a save.
            let blocks = todo.blocks ?? []
            todo.blocks?.removeAll()
            blocks.forEach(context.delete)
            context.delete(todo)
            return CreationUndo(action: action, made: noted, isThere: false)
        }
        // Without its block there'd be a backlog task nobody made.
        guard made.blocks.allSatisfy({ $0.reviews.isCurrent(in: context) }), let todo = made.restore(in: context)
        else { return nil }
        return CreationUndo(action: action, made: Todo.Snapshot(todo, in: context), isThere: true)
    }
}

extension Block {
    /// How to undo the `Todo.createPlanned` that just made this block; nil
    /// for a block without a task.
    func creationUndo(in context: ModelContext) -> CreationUndo? {
        guard let todo else { return nil }
        return CreationUndo(
            action: outcome == .done ? .logWork : .newTask, made: Todo.Snapshot(todo, in: context), isThere: true
        )
    }
}
