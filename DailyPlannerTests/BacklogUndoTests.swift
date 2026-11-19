import Foundation
import SwiftData
import Testing

@Suite("Backlog undo")
struct BacklogUndoTests {
    let store: Store

    init() throws { store = try Store() }

    var today: Date { Calendar.current.startOfDay(for: store.now) }

    func backlog() throws -> [Todo] {
        Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today)
    }

    @Test func undoingCompletePutsTheTodoBackInTheBacklog() throws {
        let todo = store.todo("Call the bank")
        let undo = try #require(try todo.completeUndoably(today: today, now: store.now, in: store.context))
        #expect(undo.actionName == "Complete")

        try undo.perform(in: store.context)
        #expect(todo.completedAt == nil)
        #expect(!store.context.hasChanges)
        #expect(try backlog().map(\.id) == [todo.id])
    }

    /// Same id, order, dates, notes, estimate and checklist as before.
    @Test func undoingDeleteRestoresANeverPlannedTodoWithItsChecklist() throws {
        let todo = store.todo("Typo", sortIndex: 3)
        todo.notes = "Notes"
        todo.estimateMinutes = 30
        let created = todo.createdAt
        let first = try #require(todo.addChecklistItem(title: "First", in: store.context))
        first.isDone = true
        _ = todo.addChecklistItem(title: "Second", in: store.context)
        try store.context.save()
        let id = todo.id
        let itemIDs = todo.sortedChecklist.map(\.id)

        let undo = try #require(try todo.deleteUndoably(today: today, now: store.now, in: store.context))
        #expect(undo.actionName == "Delete")
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)

        try undo.perform(in: store.context)
        let restored = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        #expect(restored.id == id)
        #expect(restored.title == "Typo")
        #expect(restored.notes == "Notes")
        #expect(restored.estimateMinutes == 30)
        #expect(restored.backlogSortIndex == 3)
        #expect(restored.createdAt == created)
        #expect(restored.isOpen)
        #expect(restored.sortedChecklist.map(\.id) == itemIDs)
        #expect(restored.sortedChecklist.map(\.isDone) == [true, false])
        #expect(!store.context.hasChanges)
    }

    /// The dropped block opens again with its old actual time; a block
    /// that was already closed keeps its outcome.
    @Test func undoingDeleteOfATodoWithHistoryReopensWhatItClosed() throws {
        let todo = store.todo()
        let sentBack = store.block(todo, day: -3, outcome: .backlog)
        let missed = store.block(todo, day: -1, actualMinutes: 45)

        let undo = try #require(try todo.deleteUndoably(today: today, now: store.now, in: store.context))
        #expect(missed.outcome == .dropped)

        try undo.perform(in: store.context)
        #expect(todo.cancelledAt == nil)
        #expect(missed.isOpen)
        #expect(missed.actualMinutes == 45)
        #expect(sentBack.outcome == .backlog)
        #expect(!store.context.hasChanges)
        #expect(try backlog().map(\.id) == [todo.id])
    }

    @Test func refusedActionsHaveNothingToUndo() throws {
        let todo = store.todo()
        store.block(todo, day: 0)
        #expect(try todo.completeUndoably(today: today, now: store.now, in: store.context) == nil)
        #expect(try todo.deleteUndoably(today: today, now: store.now, in: store.context) == nil)
    }
}
