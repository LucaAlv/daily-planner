import Combine
import Foundation
import os
import SwiftData
import SwiftUI
import Testing

/// A failed save keeps the change and shows the screen's alert once, until a
/// save there succeeds (#146). Failures use `ReadOnlyStore`.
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

        guard case .complete(let undone) = try #require(undo) else {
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
        guard case .complete(let undone) = failed.undo else {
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

        guard case .delete(let snapshot) = try #require(undo) else {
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

        guard case .cancel(let cancelled, let reopened, _) = try #require(undo) else {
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
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Planned twice", backlogSortIndex: 0)
            $0.insert(todo)
            for offset in [-1, 1] {
                $0.insert(Block(todo: todo, day: CalendarDay(.now).adding(days: offset), startMinute: 600, plannedMinutes: 30))
            }
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let later = try #require(try store.fetch(FetchDescriptor<Block>()).first { $0.day > today })
        let failed = try #require(throws: BacklogUndo.SaveFailed.self) {
            try todo.deleteUndoably(includingPlanned: true, today: today, now: .now, in: store.context)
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
    // Value: protects=BacklogUndo.register's handler captures nothing that holds its undo manager; fails_when=register captures the manager or a view; why_new=the leak fixed in this branch; seam=none; no_claim=BacklogView's call site passing a binding that captures the view, or how a @State binding retains (AlertBox stands in for $failures)
    @Test func aRegisteredUndoDoesNotKeepItsUndoManagerAlive() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Backlog", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let alert = AlertBox()
        weak var released: UndoManager?

        autoreleasepool {
            let manager = UndoManager()
            manager.groupsByEvent = false
            released = manager
            manager.beginUndoGrouping()
            BacklogUndo.complete(todo).register(
                on: manager, in: store.context, animation: nil, failures: alert.binding, logger: logger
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
        let alert = AlertBox()
        let manager = UndoManager()
        manager.groupsByEvent = false
        manager.beginUndoGrouping()
        failed.undo.register(on: manager, in: store.context, animation: nil, failures: alert.binding, logger: logger)
        manager.endUndoGrouping()

        manager.undo()

        #expect(todo.completedAt == nil)
        #expect(alert.value.isPresented)
    }

    // Value: protects=a successful registered undo reverts the action, names it in the Undo menu and re-arms the alert; fails_when=the handler skips attempt's success or setActionName; why_new=aFailedRegisteredUndoShowsTheAlert covers failure only; seam=none; no_claim=how the Edit menu renders the name
    @Test func aSuccessfulRegisteredUndoRevertsAndRearmsTheAlert() throws {
        let store = try Store()
        let todo = store.todo("Backlog")
        let undo = try #require(try todo.completeUndoably(today: store.today, now: store.now, in: store.context))
        let alert = AlertBox()
        alert.value.report()
        alert.value.isPresented = false
        let manager = UndoManager()
        manager.groupsByEvent = false
        manager.beginUndoGrouping()
        undo.register(on: manager, in: store.context, animation: nil, failures: alert.binding, logger: logger)
        manager.endUndoGrouping()

        #expect(manager.undoActionName == undo.actionName)
        manager.undo()
        alert.value.report()

        #expect(todo.completedAt == nil)
        #expect(alert.value.isPresented)
    }

    // MARK: Reorder (D2)

    @Test func aFailedReorderKeepsTheNewOrder() throws {
        let store = try ReadOnlyStore {
            for (index, title) in ["A", "B", "C"].enumerated() {
                $0.insert(Todo(title: title, backlogSortIndex: Double(index)))
            }
        }
        defer { store.remove() }
        let rendered = Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today)
        var alert = SaveFailureAlert()

        try Todo.moveBacklog(
            fromOffsets: [0], toOffset: 3, rendered: rendered.map(\.id), today: today, in: store.context
        )
        alert.save(store.context, logger: logger, "backlog order")

        let order = Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today).map(\.title)
        #expect(order == ["B", "C", "A"])
        #expect(alert.isPresented)
    }

    // MARK: Checklist and templates (D3)

    @Test func aFailedChecklistAddKeepsTheItem() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Pack", backlogSortIndex: 0)) }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        var alert = SaveFailureAlert()

        _ = todo.addChecklistItem(title: "Charger", in: store.context)
        alert.save(store.context, logger: logger, "checklist item")

        #expect(todo.sortedChecklist.map(\.title) == ["Charger"])
        #expect(alert.isPresented)
    }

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

    @Test func aFailedNewTemplateKeepsTheTemplate() throws {
        let store = try ReadOnlyStore()
        defer { store.remove() }
        var alert = SaveFailureAlert()

        let template = ChecklistTemplate(name: "Trip Home")
        store.context.insert(template)
        alert.save(store.context, logger: logger, "new template")

        // Still pending, so the editor New Template opens shows it.
        #expect(store.context.insertedModelsArray.contains { $0 as? ChecklistTemplate === template })
        #expect(alert.isPresented)
    }

    @Test func theOpeningFailureShowsOncePerEditor() {
        var alert = SaveFailureAlert()
        var opening = OpeningSaveFailure()

        // First appearance after a failed create: the alert shows once.
        opening.report(opensWithFailure: true, into: &alert)
        #expect(alert.isPresented)

        // A later good save re-arms the alert, then the editor appears
        // again (Settings tab switch): the template is saved, so no alert.
        alert.isPresented = false
        alert.succeeded()
        opening.report(opensWithFailure: true, into: &alert)
        #expect(!alert.isPresented)
    }

    @Test func anEditorOpenedAfterAGoodCreateReportsNothing() {
        var alert = SaveFailureAlert()
        var opening = OpeningSaveFailure()

        opening.report(opensWithFailure: false, into: &alert)

        #expect(!alert.isPresented)
    }

    @Test func aFailedTemplateDeleteKeepsTheDeletion() throws {
        let store = try ReadOnlyStore { $0.insert(ChecklistTemplate(name: "Trip Home")) }
        defer { store.remove() }
        let template = try #require(try store.fetch(FetchDescriptor<ChecklistTemplate>()).first)
        var alert = SaveFailureAlert()

        store.context.delete(template)
        alert.save(store.context, logger: logger, "template delete")

        #expect(template.isDeleted)
        #expect(alert.isPresented)
    }

    @Test func aFailedTemplateItemAddKeepsTheItem() throws {
        let store = try ReadOnlyStore { $0.insert(ChecklistTemplate(name: "Trip Home")) }
        defer { store.remove() }
        let template = try #require(try store.fetch(FetchDescriptor<ChecklistTemplate>()).first)
        var alert = SaveFailureAlert()

        #expect(template.addItem("Charger"))
        alert.save(store.context, logger: logger, "template item")

        #expect(template.items == ["Charger"])
        #expect(alert.isPresented)
    }
}

/// A screen's `@State` alert, for code that takes it as a binding.
private final class AlertBox {
    var value = SaveFailureAlert()
    var binding: Binding<SaveFailureAlert> {
        Binding(get: { self.value }, set: { self.value = $0 })
    }
}
