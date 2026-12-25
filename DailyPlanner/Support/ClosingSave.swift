import Foundation
import os
import SwiftData
import SwiftUI

/// A Complete or Delete that closes its screen as it saves. A failed save's
/// alert would close with the screen, so it goes to the window's
/// (`SaveFailureHost`). Kept out of the views so tests can drive it.
struct ClosingSave {
    let failures: SaveFailureHost
    let logger: Logger
    /// The window's, for a Complete or Delete; nil offers no undo.
    var undoManager: UndoManager?
    /// The undo's.
    var animation: Animation?
    /// Writes what's still being typed. Run before a Complete or Delete, which
    /// would otherwise close the screen, and note the task for Undo, without it.
    var commitDrafts: () -> Void = {}

    /// `TodoDetailView`'s Complete, which Undo takes back. Returns whether it
    /// acted: false only when refused (nothing changed, the screen stays). A
    /// failed save acted, keeps the change pending and shows the alert.
    func complete(_ todo: Todo, today: CalendarDay, now: Date, in context: ModelContext) -> Bool {
        act("Completing a todo", in: context) { try todo.completeUndoably(today: today, now: now, in: context) }
    }

    /// `TodoDetailView`'s Delete, as `complete`. It asked first, but Undo is
    /// offered all the same: without it ⌘Z would take back whatever came
    /// before the Delete.
    func delete(
        _ todo: Todo, includingPlanned: Bool, today: CalendarDay, now: Date, in context: ModelContext
    ) -> Bool {
        act("Deleting a todo", in: context) {
            try todo.deleteUndoably(includingPlanned: includingPlanned, today: today, now: now, in: context)
        }
    }

    private func act(_ what: String, in context: ModelContext, _ body: () throws -> BacklogUndo?) -> Bool {
        commitDrafts()
        guard let undo = failures.attemptUndoable(logger: logger, what, body) else { return false }
        if let undoManager {
            undo.register(
                on: undoManager, in: context, animation: animation, failures: failures.binding, logger: logger
            )
        }
        return true
    }

    /// `ChecklistTemplateEditor`'s Delete Template; nothing for a template
    /// already gone. `WhileStored` closes the editor once the template is
    /// gone, also while the delete is pending after a failed save.
    func delete(_ template: ChecklistTemplate, in context: ModelContext) {
        guard !template.isGone else { return }
        context.delete(template)
        failures.save(context, logger: logger, "template delete")
    }
}
