import os
import SwiftData
import SwiftUI

/// The alert a screen shows when one of its saves fails: the change stays on
/// screen and pending in memory, where SwiftData's autosave and the next save
/// retry it, so nothing is undone. Shown once, then quiet until a save on
/// that screen succeeds: a failing store fails every save, and a checklist
/// tick or a focus change shouldn't each raise it again. Kept out of the
/// views so tests can drive it.
struct SaveFailureAlert: Equatable {
    static let title = "Couldn't Save the Change"
    static let message = "It isn't saved yet. The app keeps trying."

    /// Bound to the alert (`saveFailureAlert(_:)`).
    var isPresented = false
    /// Reported since the last successful save.
    private var isQuiet = false

    /// Shows the alert unless this screen already did since its last good save.
    mutating func report() {
        guard !isQuiet else { return }
        isQuiet = true
        isPresented = true
    }

    /// A save on this screen succeeded: the next failure shows again.
    mutating func succeeded() {
        isQuiet = false
    }

    /// Every good save of `context`, whoever made it, for a screen whose
    /// saves don't all go through its alert (`saveFailureAlert(_:rearmedBySavesOf:)`).
    static func goodSaves(of context: ModelContext) -> NotificationCenter.Publisher {
        NotificationCenter.default.publisher(for: ModelContext.didSave, object: context)
    }

    /// Saves if there's anything to save. Never rolls back, which would
    /// discard every other pending edit in the shared context.
    mutating func save(_ context: ModelContext, logger: Logger, _ what: String) {
        guard context.hasChanges else { return }
        do {
            try context.save()
            succeeded()
        } catch {
            logger.error("Saving \(what, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            report()
        }
    }

    /// Runs a model call that saves itself (`BacklogUndo.perform`);
    /// nil when it threw. `what` reads as "Reopening a todo".
    @discardableResult
    mutating func attempt<T>(logger: Logger, _ what: String, _ body: () throws -> T) -> T? {
        do {
            let result = try body()
            succeeded()
            return result
        } catch {
            logger.error("\(what, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            report()
            return nil
        }
    }

    /// A backlog Complete or Delete: the undo to register, also when the save
    /// failed and the change stays pending (`BacklogUndo.SaveFailed`); nil
    /// when the action was refused, which saved nothing.
    mutating func attemptUndoable(
        logger: Logger, _ what: String, _ body: () throws -> BacklogUndo?
    ) -> BacklogUndo? {
        do {
            let undo = try body()
            if undo != nil { succeeded() }
            return undo
        } catch let failed as BacklogUndo.SaveFailed {
            logger.error("\(what, privacy: .public) failed: \(failed.underlying.localizedDescription, privacy: .public)")
            report()
            return failed.undo
        } catch {
            logger.error("\(what, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            report()
            return nil
        }
    }

    /// A `Todo.reopen`: where the task went, also when the save failed and the
    /// change stays pending (`Todo.ReopenSaveFailed`), so the note shows with
    /// the alert; nil when it was refused, which saved nothing.
    mutating func attemptReopen(
        logger: Logger, _ what: String, _ body: () throws -> Todo.Reopening?
    ) -> Todo.Reopening? {
        do {
            let reopening = try body()
            if reopening != nil { succeeded() }
            return reopening
        } catch let failed as Todo.ReopenSaveFailed {
            logger.error("\(what, privacy: .public) failed: \(failed.underlying.localizedDescription, privacy: .public)")
            report()
            return failed.reopening
        } catch {
            logger.error("\(what, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            report()
            return nil
        }
    }

    /// For a failure whose screen closed with no parent to show the alert:
    /// VoiceOver hears the message. High priority, as quick entry's, so the
    /// focus change as the screen closes doesn't cut it off.
    static func announce() {
        var announcement = AttributedString("\(title). \(message)")
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }
}

extension BacklogUndo {
    /// Offers the action to the window's undo (shake on iOS, ⌘Z and the Edit
    /// menu on the Mac); a failed undo shows `failures`. The handler holds
    /// only the alert's binding, never the view: the view holds this undo
    /// manager, which holds the handler, so a closed window's undo history
    /// would never be freed.
    func register(
        on undoManager: UndoManager, in context: ModelContext, animation: Animation?,
        failures: Binding<SaveFailureAlert>, logger: Logger
    ) {
        undoManager.registerUndo(withTarget: context) { context in
            failures.wrappedValue.attempt(logger: logger, "Undoing a \(actionName)") {
                try withAnimation(animation) { try perform(in: context) }
            }
        }
        undoManager.setActionName(actionName)
    }
}

extension View {
    /// The system alert for a failed save, with OK. VoiceOver reads it as it
    /// appears.
    func saveFailureAlert(_ alert: Binding<SaveFailureAlert>) -> some View {
        self.alert(SaveFailureAlert.title, isPresented: alert.isPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(SaveFailureAlert.message)
        }
    }

    /// The same for the Timeline, whose block edits and opened task save on
    /// their own: any good save of `context` lets the next failure show
    /// again. It took every pending change along, so the store works.
    func saveFailureAlert(_ alert: Binding<SaveFailureAlert>, rearmedBySavesOf context: ModelContext) -> some View {
        saveFailureAlert(alert)
            .onReceive(SaveFailureAlert.goodSaves(of: context)) { _ in alert.wrappedValue.succeeded() }
    }
}
