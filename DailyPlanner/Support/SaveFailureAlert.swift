import os
import SwiftData
import SwiftUI

/// The alert a screen shows when one of its saves fails: the change stays on
/// screen and pending in memory, where SwiftData's autosave and the next save
/// retry it, so nothing is undone. Shown once, then quiet until a save
/// succeeds: a failing store fails every save, and a checklist tick or a
/// focus change shouldn't each raise it again. The Backlog and the Timeline
/// each have their own; everything else shares the window's or sheet's
/// (`SaveFailureHost`). Kept out of the views so tests can drive it.
struct SaveFailureAlert: Equatable {
    static let title = "Couldn't Save the Change"
    static let message = "It isn't saved yet. The app keeps trying."

    /// Bound to the alert (`saveFailureAlert(_:rearmedBySavesOf:)`).
    var isPresented = false
    /// Reported since the last successful save.
    private var isQuiet = false
    /// The last failure is still waiting for a good save. An alert can be up
    /// without it: a good save doesn't take down one being read.
    var isUnsaved: Bool { isQuiet }
    /// Goes up each time the alert is due, so one that was never answered
    /// can be raised anew (`SaveFailureHosting`).
    private(set) var timesRaised = 0

    /// Shows the alert unless it already did since the last good save.
    mutating func report() {
        guard !isQuiet else { return }
        isQuiet = true
        isPresented = true
        timesRaised += 1
    }

    /// A save succeeded: the next failure shows again.
    mutating func succeeded() {
        isQuiet = false
    }

    /// Every good save of `context`, whoever made it, since a screen's saves
    /// don't all go through its alert (`saveFailureAlert(_:rearmedBySavesOf:)`).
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

    /// Runs a model call that saves (`UndoStep.register`'s);
    /// nil when it threw. `what` reads as "Undoing a Complete".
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
}

/// The one save-failure alert of a window or sheet, shown outside its tabs
/// and navigation stacks (`hostsSaveFailures(_:)`). A task's detail, the
/// checklist template screens and Undo report every failure here rather than
/// on an alert of their own, which would go with a screen that closes as its
/// save fails, or stay unseen behind another tab. One alert for all of them
/// also means two failures in a row (a draft, then Complete) show once.
@Observable
final class SaveFailureHost {
    static let unattached = SaveFailureHost()

    private var alert = SaveFailureAlert()
    /// The window's host, once this one's sheet has closed.
    private var successor: SaveFailureHost?

    /// Whether the alert is up, or about to be.
    var isPresented: Bool {
        get { alert.isPresented }
        set { alert.isPresented = newValue }
    }

    /// See `SaveFailureAlert.timesRaised`.
    var timesRaised: Int { alert.timesRaised }

    /// For `UndoStep.register`, whose handler outlives the screen.
    /// Follows `close(handingOverTo:)` for the same reason.
    var binding: Binding<SaveFailureAlert> {
        Binding { self.current.alert } set: { self.current.alert = $0 }
    }

    /// This host, or the window's once this one's sheet has closed.
    private var current: SaveFailureHost { successor?.current ?? self }

    /// See `SaveFailureAlert.report`.
    func report() { update { $0.report() } }

    /// See `SaveFailureAlert.succeeded`.
    func succeeded() { update { $0.succeeded() } }

    /// See `SaveFailureAlert.save`.
    func save(_ context: ModelContext, logger: Logger, _ what: String) {
        update { $0.save(context, logger: logger, what) }
    }

    /// See `SaveFailureAlert.attemptUndoable`.
    func attemptUndoable(
        logger: Logger, _ what: String, _ body: () throws -> BacklogUndo?
    ) -> BacklogUndo? {
        update { $0.attemptUndoable(logger: logger, what, body) }
    }

    /// See `SaveFailureAlert.attemptReopen`.
    func attemptReopen(
        logger: Logger, _ what: String, _ body: () throws -> Todo.Reopening?
    ) -> Todo.Reopening? {
        update { $0.attemptReopen(logger: logger, what, body) }
    }

    /// The sheet this host belongs to closed: an alert still up moves to
    /// `window`, unless its change was saved since, and so does anything
    /// reported from now on, such as a draft saved as the sheet's last screen
    /// disappears.
    func close(handingOverTo window: SaveFailureHost) {
        successor = window
        guard isPresented else { return }
        isPresented = false
        if alert.isUnsaved { window.report() }
    }

    /// On a copy: a good save tells the host it succeeded while `body` is
    /// still running, which would be a second access to `alert`.
    private func update<T>(_ body: (inout SaveFailureAlert) -> T) -> T {
        if let successor { return successor.update(body) }
        var copy = alert
        defer { alert = copy }
        return body(&copy)
    }
}

extension UndoStep {
    /// Offers the action to the window's undo (shake on iOS, ⌘Z and the Edit
    /// menu on the Mac), and once undone to its redo; a failed undo shows
    /// `failures`. The handler holds only the alert's binding, never the view
    /// or, but weakly, the undo manager: both hold the handler, so a closed
    /// window's undo history would never be freed.
    func register(
        on undoManager: UndoManager, in context: ModelContext, animation: Animation?,
        failures: Binding<SaveFailureAlert>, logger: Logger
    ) {
        undoManager.registerUndo(withTarget: context) { [weak undoManager] context in
            var redo: (any UndoStep)?
            withAnimation(animation) {
                redo = revert(in: context)
                // Nothing changed, so there's nothing to save, which also
                // says nothing about whether the store works.
                guard redo != nil else { return }
                let what = undoManager?.isRedoing == true ? "Redoing" : "Undoing"
                failures.wrappedValue.attempt(logger: logger, "\(what) \(actionName)") { try context.save() }
            }
            // After a failed save too: the change was made and stays pending.
            // Registered while undoing, it goes on the redo stack, and while
            // redoing back on the undo stack.
            guard let redo, let undoManager else { return }
            redo.register(on: undoManager, in: context, animation: animation, failures: failures, logger: logger)
        }
        undoManager.setActionName(actionName)
    }
}

extension View {
    /// The system alert for a failed save on the Backlog or the Timeline, with
    /// OK; VoiceOver reads it as it appears. Any good save of `context` lets
    /// the next failure show again, since tasks opened from there and the
    /// Timeline's block edits save on their own. It took every pending change
    /// along, so the store works.
    func saveFailureAlert(_ alert: Binding<SaveFailureAlert>, rearmedBySavesOf context: ModelContext) -> some View {
        saveFailureAlert(isPresented: alert.isPresented)
            .onReceive(SaveFailureAlert.goodSaves(of: context)) { _ in alert.wrappedValue.succeeded() }
    }

    fileprivate func saveFailureAlert(isPresented: Binding<Bool>, onOK: @escaping () -> Void = {}) -> some View {
        alert(SaveFailureAlert.title, isPresented: isPresented) {
            Button("OK", role: .cancel, action: onOK)
        } message: {
            Text(SaveFailureAlert.message)
        }
    }

    /// Shows `host`'s alert over this whole window or sheet, and hands the
    /// host to the screens in it. Goes outside the tabs and navigation
    /// stacks, so no screen closing or tab switch takes the alert along.
    func hostsSaveFailures(_ host: SaveFailureHost) -> some View { modifier(SaveFailureHosting(host: host)) }
}

extension EnvironmentValues {
    /// The window's or sheet's save-failure alert. Without one (previews) a
    /// failure is only logged.
    @Entry var saveFailures = SaveFailureHost.unattached
}

/// A modifier of its own, so a save redraws this and not the window's content.
private struct SaveFailureHosting: ViewModifier {
    let host: SaveFailureHost
    @Environment(\.modelContext) private var modelContext
    /// Follows the host a turn later, so the alert isn't raised in the same
    /// update that pops a screen, closes a dialog or switches the tab.
    @State private var isShown = false
    /// The raise under way; a failure meanwhile is shown by it.
    @State private var raising: Task<Void, Never>?

    /// Taking down an alert that is still animating in clears `isShown` once
    /// more when it has closed, up to 0.9 s later in UI tests on iOS 27.3,
    /// which would take a new alert down too.
    private static let closingTime = Duration.seconds(1.5)

    func body(content: Content) -> some View {
        content
            .environment(\.saveFailures, host)
            // Only OK dismisses it for the host: a sheet that closes under its
            // alert takes it down too, and that one moves to the window.
            .saveFailureAlert(isPresented: $isShown) { host.isPresented = false }
            // Not on `isPresented`: an alert the system dropped leaves that
            // true, and no later failure would change it.
            .onChange(of: host.timesRaised) {
                guard raising == nil else { return }
                raising = Task {
                    await raise()
                    raising = nil
                }
            }
            .onReceive(SaveFailureAlert.goodSaves(of: modelContext)) { _ in host.succeeded() }
    }

    /// A dropped alert can leave `isShown` true, so it goes down first.
    private func raise() async {
        if isShown {
            isShown = false
            try? await Task.sleep(for: Self.closingTime)
        }
        isShown = host.isPresented
    }
}
