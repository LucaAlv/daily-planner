import Combine
import Foundation
import os
import SwiftData
import SwiftUI
import Testing

/// A failed save keeps the change and shows one alert, then stays quiet until
/// a save succeeds (#146, #162). Failures use `ReadOnlyStore`.
@Suite("Save failure")
struct SaveFailureTests {
    let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "SaveFailureTests")
    var today: CalendarDay { CalendarDay(.now) }

    // MARK: The alert

    @Test func aFailedSavePresentsTheAlertAndKeepsTheChange() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Call the bank", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        var alert = SaveFailureAlert()

        todo.rename(to: "Call the bank today")
        alert.save(store.context, logger: logger, "title")

        #expect(alert.isPresented)
        #expect(todo.title == "Call the bank today")
    }

    /// A failing store fails every save: one alert says so (D5).
    @Test func aSecondFailureAfterOKStaysQuiet() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Call the bank", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        var alert = SaveFailureAlert()
        todo.notes = "First"
        alert.save(store.context, logger: logger, "notes")
        alert.isPresented = false

        todo.notes = "Second"
        alert.save(store.context, logger: logger, "notes")

        #expect(!alert.isPresented)
    }

    @Test func aSuccessfulSaveRearmsTheAlert() throws {
        let store = try Store()
        var alert = SaveFailureAlert()
        alert.report()
        alert.isPresented = false

        store.todo("Saved")
        alert.save(store.context, logger: logger, "todo")
        #expect(!alert.isPresented)
        alert.report()

        #expect(alert.isPresented)
    }

    /// Nothing was saved, so nothing says the store works again.
    @Test func aSaveWithNoChangesDoesNothing() throws {
        let store = try Store()
        var alert = SaveFailureAlert()
        alert.report()
        alert.isPresented = false

        alert.save(store.context, logger: logger, "nothing")
        alert.report()

        #expect(!alert.isPresented)
    }

    @Test func attemptReportsAThrowAndReturnsNil() {
        var alert = SaveFailureAlert()
        struct Failure: Error {}
        let result: Int? = alert.attempt(logger: logger, "Reopening a todo") { throw Failure() }
        #expect(result == nil)
        #expect(alert.isPresented)
    }

    @Test func attemptRearmsOnSuccess() {
        var alert = SaveFailureAlert()
        alert.report()
        alert.isPresented = false

        let result = alert.attempt(logger: logger, "Reopening a todo") { 7 }
        alert.report()

        #expect(result == 7)
        #expect(alert.isPresented)
    }

    // MARK: The window's alert

    /// Leaving a task with an edited title and completing it are two failed
    /// saves in a row: one alert says so, and neither change is lost (#162).
    @Test func twoFailuresThroughOneHostShowOneAlert() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Call the bank", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let host = SaveFailureHost()

        todo.rename(to: "Call the bank today")
        host.save(store.context, logger: logger, "title")
        #expect(host.isPresented)
        host.isPresented = false
        let acted = closing(host).complete(todo, today: today, now: .now, in: store.context)

        #expect(acted)
        #expect(!host.isPresented)
        #expect(todo.title == "Call the bank today")
        #expect(todo.completedAt != nil)
    }

    /// The window hears every good save of the context, also one the host is
    /// making: that must not be a second access to the alert being changed.
    @Test func aGoodSaveThroughTheHostRearmsItWhileItListens() throws {
        let store = try Store()
        let host = SaveFailureHost()
        let listening = SaveFailureAlert.goodSaves(of: store.context).sink { _ in host.succeeded() }
        defer { listening.cancel() }
        host.report()
        host.isPresented = false

        store.todo("Saved")
        host.save(store.context, logger: logger, "todo")
        host.report()

        #expect(host.isPresented)
    }

    /// iOS can drop an alert, or take it down without OK (a sheet is in the
    /// way). Once saves work again, the next failure must raise it anew.
    @Test func anAlertNeverAnsweredIsRaisedAgainAfterAGoodSave() {
        let host = SaveFailureHost()
        host.report()
        let raised = host.timesRaised

        host.succeeded()
        host.report()

        #expect(host.isPresented)
        #expect(host.timesRaised == raised + 1)
    }

    @Test func aQuietHostIsNotRaisedAgain() {
        let host = SaveFailureHost()
        host.report()
        let raised = host.timesRaised
        host.isPresented = false

        host.report()

        #expect(host.timesRaised == raised)
    }

    // MARK: A sheet's alert

    /// Recently Completed closes with its alert up (an evening reminder's tap
    /// closes the sheet): the window shows it instead.
    @Test func anAlertStillUpAsItsSheetClosesMovesToTheWindow() {
        let sheet = SaveFailureHost()
        let window = SaveFailureHost()
        sheet.report()

        sheet.close(handingOverTo: window)

        #expect(window.isPresented)
        #expect(window.timesRaised == 1)
        #expect(!sheet.isPresented)
    }

    /// The sheet's alert is still up, but its change was saved since: moved to
    /// the window it would be wrong, and would keep the next failure quiet.
    @Test func anAlertWhoseChangeWasSavedSinceStaysBehindAsItsSheetCloses() {
        let sheet = SaveFailureHost()
        let window = SaveFailureHost()
        sheet.report()
        sheet.succeeded()

        sheet.close(handingOverTo: window)

        #expect(!window.isPresented)
        #expect(!sheet.isPresented)

        window.report()

        #expect(window.timesRaised == 1)
    }

    @Test func aDismissedAlertStaysDismissedAsItsSheetCloses() {
        let sheet = SaveFailureHost()
        let window = SaveFailureHost()
        sheet.report()
        sheet.isPresented = false

        sheet.close(handingOverTo: window)

        #expect(!window.isPresented)
    }

    /// The window's alert was already answered for the same failing store: the
    /// sheet's must not raise it a second time.
    @Test func aWindowAlreadyAnsweredStaysQuietAsAnAlertMovesToIt() {
        let sheet = SaveFailureHost()
        let window = SaveFailureHost()
        window.report()
        window.isPresented = false
        sheet.report()

        sheet.close(handingOverTo: window)

        #expect(!window.isPresented)
        #expect(window.timesRaised == 1)
    }

    /// Notes edited in a task opened from the sheet are saved as the task
    /// disappears, which can be after the sheet has closed.
    @Test func aDraftThatFailsAfterItsSheetClosedShowsOnTheWindow() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Call the bank", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let sheet = SaveFailureHost()
        let window = SaveFailureHost()
        sheet.close(handingOverTo: window)

        todo.notes = "Ask about the card"
        sheet.save(store.context, logger: logger, "notes")

        #expect(window.isPresented)
        #expect(!sheet.isPresented)
        #expect(todo.notes == "Ask about the card")
    }

    /// Recently Completed's Reopen: the task moved all the same, so its note
    /// shows along with the alert.
    @Test func aFailedReopenThroughAHostShowsItsAlertAndStillSaysWhereTheTaskWent() throws {
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Call the bank", backlogSortIndex: 0)
            todo.completedAt = .now
            $0.insert(todo)
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let host = SaveFailureHost()

        let reopening = host.attemptReopen(logger: logger, "Reopening a todo") {
            try todo.reopen(today: today, in: store.context)
        }

        #expect(reopening != nil)
        #expect(host.isPresented)
        #expect(todo.completedAt == nil)
    }

    // MARK: Complete and Delete (D1)

    /// The row stays gone and the user still gets an Undo.
    @Test func aFailedCompleteKeepsTheChangeAndStillOffersUndo() throws {
        let store = try ReadOnlyStore {
            $0.insert(Todo(title: "Backlog", backlogSortIndex: 0))
            $0.insert(Todo(title: "Other", backlogSortIndex: 1))
        }
        defer { store.remove() }
        let todos = try store.fetch(FetchDescriptor<Todo>())
        let todo = try #require(todos.first { $0.title == "Backlog" })
        let other = try #require(todos.first { $0.title == "Other" })
        other.notes = "Pending"
        var alert = SaveFailureAlert()

        let undo = alert.attemptUndoable(logger: logger, "Completing a todo") {
            try todo.completeUndoably(today: today, now: .now, in: store.context)
        }

        guard case .complete(let undone, _) = try #require(undo) else {
            Issue.record("Expected a complete undo")
            return
        }
        #expect(undone === todo)
        #expect(todo.completedAt != nil)
        #expect(other.notes == "Pending")
        #expect(alert.isPresented)
    }

    @Test func aFailedCompleteThrowsSaveFailedWithItsUndo() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Backlog", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)

        let failed = try #require(throws: BacklogUndo.SaveFailed.self) {
            try todo.completeUndoably(today: today, now: .now, in: store.context)
        }
        guard case .complete(let undone, _) = failed.undo else {
            Issue.record("Expected a complete undo")
            return
        }
        #expect(undone === todo)
    }

    @Test func aFailedDeleteOfANeverPlannedTodoKeepsTheDeletionAndOffersUndo() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Typo", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let id = todo.id
        var alert = SaveFailureAlert()

        let undo = alert.attemptUndoable(logger: logger, "Deleting a todo") {
            try todo.deleteUndoably(today: today, now: .now, in: store.context)
        }

        guard case .delete(let snapshot, _) = try #require(undo) else {
            Issue.record("Expected a delete undo")
            return
        }
        #expect(snapshot.id == id)
        #expect(todo.isDeleted)
        #expect(alert.isPresented)
    }

    @Test func aFailedDeleteOfATodoWithHistoryKeepsTheCancelAndOffersUndo() throws {
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Planned once", backlogSortIndex: 0)
            $0.insert(todo)
            $0.insert(Block(todo: todo, day: CalendarDay(.now).adding(days: -1), startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        var alert = SaveFailureAlert()

        let undo = alert.attemptUndoable(logger: logger, "Deleting a todo") {
            try todo.deleteUndoably(today: today, now: .now, in: store.context)
        }

        guard case .cancel(let cancelled, let reopened, _, _) = try #require(undo) else {
            Issue.record("Expected a cancel undo")
            return
        }
        #expect(cancelled === todo)
        #expect(reopened.count == 1)
        #expect(todo.cancelledAt != nil)
        #expect(todo.blocks?.first?.outcome == .dropped)
        #expect(alert.isPresented)
    }

    @Test func aSuccessfulCompleteRearmsTheAlert() throws {
        let store = try Store()
        let todo = store.todo("Backlog")
        var alert = SaveFailureAlert()
        alert.report()
        alert.isPresented = false

        let undo = alert.attemptUndoable(logger: logger, "Completing a todo") {
            try todo.completeUndoably(today: store.today, now: store.now, in: store.context)
        }
        alert.report()

        #expect(undo != nil)
        #expect(alert.isPresented)
    }

    /// A refused Complete saved nothing, so nothing says the store works again.
    // Value: protects=a refused Complete or Delete neither alerts nor re-arms the quiet alert; fails_when=attemptUndoable re-arms on a nil undo; why_new=only the undo and SaveFailed paths were tested; seam=none; no_claim=none beyond protects
    @Test func aRefusedCompleteStaysQuiet() {
        var alert = SaveFailureAlert()
        alert.report()
        alert.isPresented = false

        let undo = alert.attemptUndoable(logger: logger, "Completing a todo") { nil }
        alert.report()

        #expect(undo == nil)
        #expect(!alert.isPresented)
    }

    // Value: protects=an error other than SaveFailed shows the alert and offers no undo; fails_when=the generic catch is dropped or returns an undo; why_new=only SaveFailed throws were tested; seam=none; no_claim=no production path throws another error today
    @Test func attemptUndoableReportsAnotherThrowAndOffersNoUndo() {
        var alert = SaveFailureAlert()
        struct Failure: Error {}

        let undo = alert.attemptUndoable(logger: logger, "Completing a todo") { throw Failure() }

        #expect(undo == nil)
        #expect(alert.isPresented)
    }

    /// The Timeline's block edits and the task opened from it save without
    /// going through its alert, so it listens for good saves instead.
    // Value: protects=a good save made elsewhere re-arms the alert, and a failed one or another store's doesn't; fails_when=goodSaves(of:) publishes failed saves, or every context's, or none; why_new=the other tests re-arm through the alert's own calls; seam=none; no_claim=that TimelineTab listens (a view)
    @Test func onlyAGoodSaveOfTheContextRearmsTheAlert() throws {
        final class Screen { var alert = SaveFailureAlert() }
        let store = try Store()
        let other = try Store()
        let failing = try ReadOnlyStore()
        defer { failing.remove() }
        func showsAgain(after save: () throws -> Void, of context: ModelContext) rethrows -> Bool {
            let screen = Screen()
            screen.alert.report()
            screen.alert.isPresented = false
            let listening = SaveFailureAlert.goodSaves(of: context).sink { _ in screen.alert.succeeded() }
            defer { listening.cancel() }
            try save()
            screen.alert.report()
            return screen.alert.isPresented
        }

        store.todo()
        other.todo()
        failing.context.insert(Todo(title: "Unsaved", backlogSortIndex: 0))

        #expect(try !showsAgain(after: { try other.context.save() }, of: store.context))
        #expect(try showsAgain(after: { try store.context.save() }, of: store.context))
        #expect(!showsAgain(after: { #expect(throws: (any Error).self) { try failing.context.save() } }, of: failing.context))
    }

    // MARK: Undo (D6)

    /// No rollback: the undo stays pending and so does every other edit.
    @Test func aFailedUndoKeepsItsChangeAndOtherEdits() throws {
        let store = try ReadOnlyStore {
            $0.insert(Todo(title: "Backlog", backlogSortIndex: 0))
            $0.insert(Todo(title: "Other", backlogSortIndex: 1))
        }
        defer { store.remove() }
        let todos = try store.fetch(FetchDescriptor<Todo>())
        let todo = try #require(todos.first { $0.title == "Backlog" })
        let other = try #require(todos.first { $0.title == "Other" })
        let failed = try #require(throws: BacklogUndo.SaveFailed.self) {
            try todo.completeUndoably(today: today, now: .now, in: store.context)
        }
        other.notes = "Pending"
        let captured = Todo(title: "Captured", backlogSortIndex: 2)
        store.context.insert(captured)

        #expect(throws: (any Error).self) { try failed.undo.perform(in: store.context) }

        #expect(todo.completedAt == nil)
        #expect(other.notes == "Pending")
        #expect(store.context.insertedModelsArray.contains { $0 as? Todo === captured })
        #expect(store.context.hasChanges)
    }

    /// No rollback for a Delete either: the restored task stays pending.
    // Value: protects=a failed save while undoing a Delete keeps the restored task and other edits pending; fails_when=perform(in:) rolls back again; why_new=aFailedUndoKeepsItsChangeAndOtherEdits covers Complete only; seam=none; no_claim=real disk-full or CloudKit errors (ReadOnlyStore stands in)
    @Test func aFailedUndoOfADeleteKeepsTheRestoredTaskAndOtherEdits() throws {
        let store = try ReadOnlyStore {
            $0.insert(Todo(title: "Typo", backlogSortIndex: 0))
            $0.insert(Todo(title: "Other", backlogSortIndex: 1))
        }
        defer { store.remove() }
        let todos = try store.fetch(FetchDescriptor<Todo>())
        let todo = try #require(todos.first { $0.title == "Typo" })
        let other = try #require(todos.first { $0.title == "Other" })
        let id = todo.id
        let failed = try #require(throws: BacklogUndo.SaveFailed.self) {
            try todo.deleteUndoably(today: today, now: .now, in: store.context)
        }
        other.notes = "Pending"

        #expect(throws: (any Error).self) { try failed.undo.perform(in: store.context) }

        #expect(store.context.insertedModelsArray.contains { ($0 as? Todo)?.id == id })
        #expect(other.notes == "Pending")
        #expect(store.context.hasChanges)
    }

    /// Review's Finish and sync repair roll the shared context back when their
    /// own save fails, which brings back a task whose Delete was still
    /// pending: Undo then has nothing to restore.
    // Value: protects=undoing a failed Delete after a rollback inserts no second task with that id, which would sync as a duplicate; fails_when=perform(in:) restores the snapshot without checking the original came back; why_new=no test undid a Delete whose task came back; seam=none; no_claim=which screen rolls back (context.rollback() stands in for Review's Finish and SyncRepair)
    @Test func undoingAFailedDeleteAfterARollbackDoesNotDuplicateTheTask() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Typo", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let id = todo.id
        let failed = try #require(throws: BacklogUndo.SaveFailed.self) {
            try todo.deleteUndoably(today: today, now: .now, in: store.context)
        }
        store.context.rollback()

        try? failed.undo.perform(in: store.context)

        // Not a fetch by id: right after a rollback SwiftData's fetches miss
        // or repeat models; a second insert is the duplicate.
        #expect(!store.context.insertedModelsArray.contains { ($0 as? Todo)?.id == id })
        #expect(!todo.isDeleted)
    }

    /// The same for a cancelled task's later block, which Delete removed.
    // Value: protects=undoing a failed Cancel after a rollback inserts no second block with that id; fails_when=perform(in:) restores a removed block without checking the original came back; why_new=the rollback test above has no blocks, and its check is on the task; seam=none; no_claim=which screen rolls back (context.rollback() stands in for Review's Finish and SyncRepair)
    @Test func undoingAFailedCancelAfterARollbackDoesNotDuplicateItsLaterBlock() throws {
        // Read once: a run that crosses midnight between two reads would take
        // the later block for today's (#226).
        let now = Date.now, today = CalendarDay(now)
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Planned twice", backlogSortIndex: 0)
            $0.insert(todo)
            for offset in [-1, 1] {
                $0.insert(Block(todo: todo, day: today.adding(days: offset), startMinute: 600, plannedMinutes: 30))
            }
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let later = try #require(try store.fetch(FetchDescriptor<Block>()).first { $0.day > today })
        let failed = try #require(throws: BacklogUndo.SaveFailed.self) {
            try todo.deleteUndoably(includingPlanned: true, today: today, now: now, in: store.context)
        }
        #expect(later.isDeleted)
        store.context.rollback()

        try? failed.undo.perform(in: store.context)

        #expect(!store.context.insertedModelsArray.contains { $0 is Block })
        #expect(!later.isDeleted)
    }

    // Value: protects=a failed save while undoing a Cancel keeps the task open, its block reopened and other edits pending; fails_when=perform(in:) rolls back again; why_new=no failing-store test undid a Cancel; seam=none; no_claim=real disk-full or CloudKit errors (ReadOnlyStore stands in)
    @Test func aFailedUndoOfACancelKeepsItsChangeAndOtherEdits() throws {
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Planned once", backlogSortIndex: 0)
            $0.insert(todo)
            $0.insert(Todo(title: "Other", backlogSortIndex: 1))
            $0.insert(Block(todo: todo, day: CalendarDay(.now).adding(days: -1), startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let todos = try store.fetch(FetchDescriptor<Todo>())
        let todo = try #require(todos.first { $0.title == "Planned once" })
        let other = try #require(todos.first { $0.title == "Other" })
        let failed = try #require(throws: BacklogUndo.SaveFailed.self) {
            try todo.deleteUndoably(today: today, now: .now, in: store.context)
        }
        other.notes = "Pending"

        #expect(throws: (any Error).self) { try failed.undo.perform(in: store.context) }

        #expect(todo.cancelledAt == nil)
        #expect(todo.blocks?.first?.outcome == nil)
        #expect(other.notes == "Pending")
        #expect(store.context.hasChanges)
    }

    /// The handler mustn't hold the undo manager that holds it: a closed
    /// window's undo history would never be freed.
    // Value: protects=BacklogUndo.register's handler captures nothing that holds its undo manager; fails_when=register captures the manager or a view; why_new=the leak fixed in this branch; seam=none; no_claim=BacklogView's call site passing a binding that captures the view, or how a @State binding retains (SaveFailureHost.binding stands in for it)
    @Test func aRegisteredUndoDoesNotKeepItsUndoManagerAlive() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Backlog", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let host = SaveFailureHost()
        weak var released: UndoManager?

        autoreleasepool {
            let manager = UndoManager()
            manager.groupsByEvent = false
            released = manager
            manager.beginUndoGrouping()
            BacklogUndo.complete(todo, BacklogUndo.Occasion(today: today, now: .now)).register(
                on: manager, in: store.context, animation: nil, failures: host.binding, logger: logger
            )
            manager.endUndoGrouping()
            #expect(manager.canUndo)
        }

        #expect(released == nil)
    }

    @Test func aFailedRegisteredUndoShowsTheAlert() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Backlog", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let failed = try #require(throws: BacklogUndo.SaveFailed.self) {
            try todo.completeUndoably(today: today, now: .now, in: store.context)
        }
        let host = SaveFailureHost()
        let manager = UndoManager()
        manager.groupsByEvent = false
        manager.beginUndoGrouping()
        failed.undo.register(on: manager, in: store.context, animation: nil, failures: host.binding, logger: logger)
        manager.endUndoGrouping()

        manager.undo()

        #expect(todo.completedAt == nil)
        #expect(host.isPresented)
    }

    // Value: protects=a successful registered undo reverts the action, names it in the Undo menu and re-arms the alert; fails_when=the handler skips attempt's success or setActionName; why_new=aFailedRegisteredUndoShowsTheAlert covers failure only; seam=none; no_claim=how the Edit menu renders the name
    @Test func aSuccessfulRegisteredUndoRevertsAndRearmsTheAlert() throws {
        let store = try Store()
        let todo = store.todo("Backlog")
        let undo = try #require(try todo.completeUndoably(today: store.today, now: store.now, in: store.context))
        let host = SaveFailureHost()
        host.report()
        host.isPresented = false
        let manager = UndoManager()
        manager.groupsByEvent = false
        manager.beginUndoGrouping()
        undo.register(on: manager, in: store.context, animation: nil, failures: host.binding, logger: logger)
        manager.endUndoGrouping()

        #expect(manager.undoActionName == undo.actionName)
        manager.undo()
        host.report()

        #expect(todo.completedAt == nil)
        #expect(host.isPresented)
    }

    // MARK: A failed change stays pending

    /// Reorder, checklist add, template delete and template item add each
    /// keep their change in memory and show the alert (D2, D3).
    @Test(arguments: PendingChange.allCases)
    fileprivate func aFailedSaveKeepsTheChangeAndShowsTheAlert(_ change: PendingChange) throws {
        let store = try ReadOnlyStore(seed: change.seed)
        defer { store.remove() }
        var alert = SaveFailureAlert()

        try change.make(in: store, today: today)
        alert.save(store.context, logger: logger, change.testDescription)

        #expect(try change.isKept(in: store, today: today))
        #expect(alert.isPresented)
    }

    // MARK: Checklist ticks

    /// Two ticks in a row on a failing store: one alert.
    @Test func failedChecklistTicksShowOneAlert() throws {
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Pack", backlogSortIndex: 0)
            $0.insert(todo)
            _ = todo.addChecklistItem(title: "Charger", in: $0)
        }
        defer { store.remove() }
        let item = try #require(try store.fetch(FetchDescriptor<ChecklistItem>()).first)
        var alert = SaveFailureAlert()

        item.isDone.toggle()
        alert.save(store.context, logger: logger, "checklist tick")
        #expect(alert.isPresented)
        alert.isPresented = false
        item.isDone.toggle()
        item.isDone.toggle()
        alert.save(store.context, logger: logger, "checklist tick")

        #expect(item.isDone)
        #expect(!alert.isPresented)
    }

    // MARK: New Template

    private func existingTemplates(_ store: ReadOnlyStore) throws -> [ChecklistTemplate] {
        try store.fetch(FetchDescriptor<ChecklistTemplate>())
    }

    @Test(arguments: ["", "  \n "])
    func aBlankNameMakesNothing(name: String) throws {
        let store = try ReadOnlyStore()
        defer { store.remove() }
        let host = SaveFailureHost()

        let template = NewTemplate.create(named: name, among: [], in: store.context, failures: host, logger: logger)

        #expect(template == nil)
        #expect(store.context.insertedModelsArray.isEmpty)
        #expect(!host.isPresented)
    }

    /// The new template opens all the same, under the window's alert.
    @Test func aFailedNewTemplateStaysPendingAndShowsTheAlert() throws {
        let store = try ReadOnlyStore()
        defer { store.remove() }
        let host = SaveFailureHost()

        let template = try #require(NewTemplate.create(
            named: " Trip Home ", among: [], in: store.context, failures: host, logger: logger
        ))

        #expect(template.name == "Trip Home")
        #expect(store.context.insertedModelsArray.contains { $0 as? ChecklistTemplate === template })
        #expect(host.isPresented)
    }

    /// Nothing is made or saved, so there's no failure to show, also with an
    /// earlier template's save still pending.
    @Test func aTakenNameOpensThatTemplateAndSaysNothing() throws {
        let store = try ReadOnlyStore { $0.insert(ChecklistTemplate(name: "Trip Home")) }
        defer { store.remove() }
        let existing = try existingTemplates(store)
        _ = NewTemplate.create(
            named: "Gym Bag", among: existing, in: store.context, failures: SaveFailureHost(), logger: logger
        )
        let host = SaveFailureHost()

        let opened = NewTemplate.create(
            named: " trip home ", among: existing, in: store.context, failures: host, logger: logger
        )

        #expect(opened === existing.first)
        #expect(!host.isPresented)
        #expect(store.context.insertedModelsArray.filter { $0 is ChecklistTemplate }.count == 1)
    }

    @Test func aGoodNewTemplateIsSavedAndRearmsTheAlert() throws {
        let store = try Store()
        let host = SaveFailureHost()
        host.report()
        host.isPresented = false

        let saved = NewTemplate.create(named: "Gym Bag", among: [], in: store.context, failures: host, logger: logger)

        #expect(saved?.name == "Gym Bag")
        #expect(try store.fetch(FetchDescriptor<ChecklistTemplate>()).count == 1)
        #expect(!store.context.hasChanges)
        #expect(!host.isPresented)
        host.report()
        #expect(host.isPresented)
    }

    // MARK: Closing screens

    private func closing(_ host: SaveFailureHost) -> ClosingSave { ClosingSave(failures: host, logger: logger) }

    @Test func aFailedCompleteClosesAndShowsTheWindowsAlert() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Call the bank", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let host = SaveFailureHost()

        let acted = closing(host).complete(todo, today: today, now: .now, in: store.context)

        #expect(acted)
        #expect(host.isPresented)
        #expect(todo.completedAt != nil)
    }

    /// A task with history is cancelled, one without is deleted.
    @Test(arguments: [true, false])
    func aFailedDeleteClosesAndShowsTheWindowsAlert(hasHistory: Bool) throws {
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Typo", backlogSortIndex: 0)
            $0.insert(todo)
            guard hasHistory else { return }
            $0.insert(Block(todo: todo, day: CalendarDay(.now).adding(days: -1), startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let host = SaveFailureHost()

        let acted = closing(host).delete(
            todo, includingPlanned: false, today: today, now: .now, in: store.context
        )

        #expect(acted)
        #expect(host.isPresented)
        #expect(hasHistory ? todo.cancelledAt != nil : todo.isDeleted)
    }

    @Test func aFailedTemplateDeleteShowsTheWindowsAlert() throws {
        let store = try ReadOnlyStore { $0.insert(ChecklistTemplate(name: "Trip Home")) }
        defer { store.remove() }
        let template = try #require(try store.fetch(FetchDescriptor<ChecklistTemplate>()).first)
        let host = SaveFailureHost()

        closing(host).delete(template, in: store.context)

        #expect(host.isPresented)
        #expect(template.isDeleted)
    }

    /// A second Delete Template while the first is still pending after a
    /// failed save (a double tap as the editor closes) is not a second
    /// failure to report.
    @Test func aTemplateDeletePendingAfterAFailureIsNotReportedAgain() throws {
        let store = try ReadOnlyStore { $0.insert(ChecklistTemplate(name: "Trip Home")) }
        defer { store.remove() }
        let template = try #require(try store.fetch(FetchDescriptor<ChecklistTemplate>()).first)
        let host = SaveFailureHost()
        let closing = closing(host)

        closing.delete(template, in: store.context)
        host.isPresented = false
        // So a second report would show.
        host.succeeded()
        closing.delete(template, in: store.context)

        #expect(!host.isPresented)
        #expect(template.isDeleted)
    }

    /// The screen stays: nothing changed, so nothing failed.
    @Test func aRefusedCompleteOrDeleteActsOnNothingAndSaysNothing() throws {
        let store = try ReadOnlyStore {
            let done = Todo(title: "Done", backlogSortIndex: 0)
            done.completedAt = .now
            $0.insert(done)
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let host = SaveFailureHost()
        let closing = closing(host)

        #expect(!closing.complete(todo, today: today, now: .now, in: store.context))
        #expect(!closing.delete(todo, includingPlanned: false, today: today, now: .now, in: store.context))

        #expect(!host.isPresented)
        #expect(!todo.isDeleted)
        #expect(todo.cancelledAt == nil)
    }

    @Test func aGoodCompleteActsAndSaysNothing() throws {
        let store = try Store()
        let todo = store.todo("Call the bank")
        let host = SaveFailureHost()

        let acted = closing(host).complete(todo, today: store.today, now: store.now, in: store.context)

        #expect(acted)
        #expect(todo.completedAt == store.now)
        #expect(!store.context.hasChanges)
        #expect(!host.isPresented)
    }

    @Test func aGoodDeleteActsAndSaysNothing() throws {
        let store = try Store()
        let todo = store.todo("Typo")
        try store.context.save()
        let host = SaveFailureHost()

        let acted = closing(host).delete(
            todo, includingPlanned: false, today: store.today, now: store.now, in: store.context
        )

        #expect(acted)
        #expect(todo.isGone)
        #expect(!store.context.hasChanges)
        #expect(!host.isPresented)
    }

    @Test func aGoodTemplateDeleteSaysNothing() throws {
        let store = try Store()
        let template = ChecklistTemplate(name: "Trip Home")
        store.context.insert(template)
        try store.context.save()
        let host = SaveFailureHost()

        closing(host).delete(template, in: store.context)

        #expect(template.isGone)
        #expect(!store.context.hasChanges)
        #expect(!host.isPresented)
    }

    /// Delete failing keeps its change pending (never a rollback, which would
    /// take every other pending edit along).
    @Test func aFailedDeleteKeepsItsChangeAndAnUnrelatedEdit() throws {
        let store = try ReadOnlyStore {
            $0.insert(Todo(title: "Typo", backlogSortIndex: 0))
            $0.insert(Todo(title: "Other", backlogSortIndex: 1))
            let planned = Todo(title: "Planned once", backlogSortIndex: 2)
            $0.insert(planned)
            $0.insert(Block(todo: planned, day: CalendarDay(.now).adding(days: -1), startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let todos = try store.fetch(FetchDescriptor<Todo>())
        let typo = try #require(todos.first { $0.title == "Typo" })
        let other = try #require(todos.first { $0.title == "Other" })
        let planned = try #require(todos.first { $0.title == "Planned once" })
        other.rename(to: "Other, renamed")
        let host = SaveFailureHost()
        let closing = closing(host)

        #expect(closing.delete(typo, includingPlanned: false, today: today, now: .now, in: store.context))
        #expect(closing.delete(planned, includingPlanned: false, today: today, now: .now, in: store.context))

        #expect(typo.isDeleted)
        #expect(planned.cancelledAt != nil)
        #expect(other.title == "Other, renamed")
        #expect(host.isPresented)
    }

    /// Timeline's Delete Task takes a task planned for today; the Backlog's
    /// Delete refuses it (`includingPlanned`).
    @Test(arguments: [true, false])
    func deletingAPlannedTaskActsOnlyWhenPlannedOnesAreIncluded(includingPlanned: Bool) throws {
        let store = try Store()
        let todo = store.todo("Planned today")
        store.block(todo, day: 0, startMinute: 15 * 60)
        try store.context.save()
        let host = SaveFailureHost()

        let acted = closing(host).delete(
            todo, includingPlanned: includingPlanned, today: store.today, now: store.now, in: store.context
        )

        #expect(acted == includingPlanned)
        #expect(todo.isGone == includingPlanned)
        #expect(!host.isPresented)
    }

    @Test func aTemplateAlreadyGoneIsNotDeletedAgain() throws {
        let store = try Store()
        let template = ChecklistTemplate(name: "Trip Home")
        store.context.insert(template)
        try store.context.save()
        store.context.delete(template)
        try store.context.save()
        let host = SaveFailureHost()

        closing(host).delete(template, in: store.context)

        #expect(!host.isPresented)
        #expect(!store.context.hasChanges)
    }

    /// Deleted by another device's sync (here, another context) while the
    /// editor still holds it: nothing is deleted, or reported, a second time.
    @Test func aTemplateDeletedElsewhereIsLeftAlone() throws {
        let store = try Store()
        store.context.insert(ChecklistTemplate(name: "Trip Home"))
        try store.context.save()
        let template = try #require(try store.fetch(FetchDescriptor<ChecklistTemplate>()).first)
        let other = ModelContext(store.container)
        for gone in try other.fetch(FetchDescriptor<ChecklistTemplate>()) { other.delete(gone) }
        try other.save()
        #expect(template.isGone)
        let host = SaveFailureHost()

        closing(host).delete(template, in: store.context)

        #expect(!host.isPresented)
        #expect(!store.context.hasChanges)
    }
}

/// A change a screen makes before its save fails (D2, D3): each is seeded,
/// made on a read-only store, and checked to still be there.
fileprivate enum PendingChange: CaseIterable, CustomTestStringConvertible {
    case reorder, checklistAdd, templateDelete, templateItemAdd

    var testDescription: String {
        switch self {
        case .reorder: "reorder"
        case .checklistAdd: "checklist add"
        case .templateDelete: "template delete"
        case .templateItemAdd: "template item add"
        }
    }

    func seed(_ context: ModelContext) {
        switch self {
        case .reorder:
            for (index, title) in ["A", "B", "C"].enumerated() {
                context.insert(Todo(title: title, backlogSortIndex: Double(index)))
            }
        case .checklistAdd:
            context.insert(Todo(title: "Pack", backlogSortIndex: 0))
        case .templateDelete, .templateItemAdd:
            context.insert(ChecklistTemplate(name: "Trip Home"))
        }
    }

    func make(in store: ReadOnlyStore, today: CalendarDay) throws {
        switch self {
        case .reorder:
            let rendered = Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today)
            try Todo.moveBacklog(
                fromOffsets: [0], toOffset: 3, rendered: rendered.map(\.id), today: today, in: store.context
            )
        case .checklistAdd:
            _ = try todo(in: store).addChecklistItem(title: "Charger", in: store.context)
        case .templateDelete:
            store.context.delete(try template(in: store))
        case .templateItemAdd:
            #expect(try template(in: store).addItem("Charger"))
        }
    }

    func isKept(in store: ReadOnlyStore, today: CalendarDay) throws -> Bool {
        switch self {
        case .reorder:
            try Todo.backlog(from: store.fetch(Todo.openDescriptor), today: today).map(\.title) == ["B", "C", "A"]
        case .checklistAdd:
            try todo(in: store).sortedChecklist.map(\.title) == ["Charger"]
        case .templateDelete:
            // A pending delete no longer fetches.
            store.context.deletedModelsArray.contains { $0 is ChecklistTemplate }
        case .templateItemAdd:
            try template(in: store).items == ["Charger"]
        }
    }

    private func todo(in store: ReadOnlyStore) throws -> Todo {
        try #require(try store.fetch(FetchDescriptor<Todo>()).first)
    }

    private func template(in store: ReadOnlyStore) throws -> ChecklistTemplate {
        try #require(try store.fetch(FetchDescriptor<ChecklistTemplate>()).first)
    }
}
