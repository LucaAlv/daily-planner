import Foundation
import os
import SwiftData

/// A Complete or Delete that closes its screen as it saves. A failed save's
/// alert would close with the screen, so it goes to the window's
/// (`SaveFailureHost`). Kept out of the views so tests can drive it.
struct ClosingSave {
    let failures: SaveFailureHost
    let logger: Logger

    /// `TodoDetailView`'s Complete. Returns whether it acted: false only when
    /// refused (nothing changed, the screen stays). A failed save acted, keeps
    /// the change pending and shows the alert.
    func complete(_ todo: Todo, today: CalendarDay, now: Date, in context: ModelContext) -> Bool {
        do {
            return try todo.complete(today: today, now: now, in: context)
        } catch {
            logger.error("Completing a todo failed: \(error.localizedDescription, privacy: .public)")
            failures.report()
            return true
        }
    }

    /// `TodoDetailView`'s Delete. Returns whether it acted, as `complete` does.
    func delete(
        _ todo: Todo, includingPlanned: Bool, today: CalendarDay, now: Date, in context: ModelContext
    ) -> Bool {
        do {
            return try todo.delete(includingPlanned: includingPlanned, today: today, now: now, in: context) != .refused
        } catch {
            logger.error("Deleting a todo failed: \(error.localizedDescription, privacy: .public)")
            failures.report()
            return true
        }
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
