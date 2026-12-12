import Foundation
import os
import SwiftData

/// A Complete or Delete that closes its screen as it saves. A failed save's
/// alert would close with the screen, so the screen it goes back to shows one
/// (`onSaveFailed`), or with none to go back to, VoiceOver hears it
/// (`SaveFailureAlert.announce`). Kept out of the views so tests can drive it.
struct ClosingSave {
    let onSaveFailed: (() -> Void)?
    let logger: Logger
    /// Tests swap it for a recorder.
    var announce: @MainActor () -> Void = SaveFailureAlert.announce

    /// `TodoDetailView`'s Complete. Returns whether it acted: false only when
    /// refused (nothing changed, the screen stays). A failed save acted, keeps
    /// the change pending and hands the failure on.
    func complete(_ todo: Todo, today: CalendarDay, now: Date, in context: ModelContext) -> Bool {
        do {
            return try todo.complete(today: today, now: now, in: context)
        } catch {
            logger.error("Completing a todo failed: \(error.localizedDescription, privacy: .public)")
            reportFailure()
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
            reportFailure()
            return true
        }
    }

    /// `ChecklistTemplateEditor`'s Delete Template; nothing for a template
    /// already gone. `WhileStored` closes the editor once the template is
    /// gone, also while the delete is pending after a failed save.
    func delete(_ template: ChecklistTemplate, in context: ModelContext) {
        guard !template.isGone else { return }
        context.delete(template)
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            logger.error("Saving template delete failed: \(error.localizedDescription, privacy: .public)")
            reportFailure()
        }
    }

    private func reportFailure() {
        if let onSaveFailed { onSaveFailed() } else { announce() }
    }
}
