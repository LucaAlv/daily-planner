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

        guard case .cancel(let cancelled, let reopened) = try #require(undo) else {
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

    /// The handler mustn't hold the undo manager that holds it: a closed
    /// window's undo history would never be freed.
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
