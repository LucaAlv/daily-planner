import Foundation
import SwiftData

/// How to take one of the user's changes back, for the undo of the window it
/// was made in (shake or ⌘Z, `register(on:in:animation:failures:logger:)`).
///
/// Written out per action rather than left to `ModelContext.undoManager`,
/// which records everything on the main context, Review's Finish included,
/// puts old values back over newer ones, and crashes when a saved deletion is
/// undone (tried for #133). A step only knows its own action, so nothing gets
/// on the undo stack that a screen didn't put there: not Finish, `SyncRepair`,
/// an import from iCloud or `PlannerActions`.
///
/// It holds the ids of the rows it's about, not the models: undoing a Delete
/// inserts new ones, and the steps from before the Delete must find them.
nonisolated protocol UndoStep {
    /// In the app's own words for the action: the Edit menu shows it as
    /// "Undo Move".
    var actionName: String { get }

    /// Takes the change back without saving and returns the step that makes
    /// it again, for Redo. Nil, with nothing changed, when the row is gone or
    /// something newer (another window or device, the evening review) changed
    /// it since: undo never brings a deleted task back or overwrites what
    /// came after.
    func revert(in context: ModelContext) -> (any UndoStep)?
}

nonisolated extension UndoStep {
    /// `revert(in:)`, saved. A failed save is rethrown with the change still
    /// pending, as the action's own failure leaves it. Never `rollback()`,
    /// which would discard every other pending edit.
    @discardableResult
    func perform(in context: ModelContext) throws -> (any UndoStep)? {
        guard let redo = revert(in: context) else { return nil }
        try context.save()
        return redo
    }
}
