import Foundation
import SwiftData
import Testing

@Suite("Backlog undo")
struct BacklogUndoTests {
    let store: Store

    init() throws { store = try Store() }

    var today: CalendarDay { store.today }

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

    /// Review sent it back for a day; the mark comes back with it.
    @Test func undoingDeleteKeepsTheDayTheTaskWasMarkedFor() throws {
        let todo = store.todo()
        todo.preferredDay = store.day(1)
        let undo = try #require(try todo.deleteUndoably(today: today, now: store.now, in: store.context))

        try undo.perform(in: store.context)

        #expect(try store.fetch(FetchDescriptor<Todo>()).map(\.preferredDay) == [store.day(1)])
    }

    // MARK: Redo

    @Test func redoingCompleteCompletesTheTaskAgain() throws {
        let todo = store.todo()
        let undo = try #require(try todo.completeUndoably(today: today, now: store.now, in: store.context))
        let redo = try #require(try undo.perform(in: store.context))
        #expect(redo.actionName == "Complete")

        let again = try #require(try redo.perform(in: store.context))

        #expect(todo.completedAt == store.now)
        #expect(!store.context.hasChanges)
        try again.perform(in: store.context)
        #expect(todo.isOpen)
    }

    /// Deleted again, or cancelled again with its history.
    @Test(arguments: [false, true])
    func redoingDeleteDeletesTheTaskAgain(hasHistory: Bool) throws {
        let todo = store.todo("Typo")
        if hasHistory { store.block(todo, day: -1) }
        store.block(todo, day: 1)
        let undo = try #require(
            try todo.deleteUndoably(includingPlanned: true, today: today, now: store.now, in: store.context)
        )
        let redo = try #require(try undo.perform(in: store.context))
        #expect(redo.actionName == "Delete")

        let again = try #require(try redo.perform(in: store.context))

        #expect(try store.fetch(FetchDescriptor<Todo>()).allSatisfy { $0.cancelledAt != nil })
        #expect(try store.fetch(FetchDescriptor<Block>()).allSatisfy { $0.outcome == .dropped })
        try again.perform(in: store.context)
        let back = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        #expect(back.isOpen)
        #expect(try store.fetch(FetchDescriptor<Block>()).filter(\.isOpen).count == (hasHistory ? 2 : 1))
    }

    /// The task went on since the undo: Redo doesn't take that away.
    @Test func redoLeavesATaskChangedSinceTheUndo() throws {
        let todo = store.todo("Typo")
        let undo = try #require(try todo.deleteUndoably(today: today, now: store.now, in: store.context))
        let redo = try #require(try undo.perform(in: store.context))
        let back = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        back.notes = "Not a typo"
        try store.context.save()

        #expect(try redo.perform(in: store.context) == nil)
        #expect(try store.fetch(FetchDescriptor<Todo>()).map(\.notes) == ["Not a typo"])
    }

    // MARK: Changed since

    /// Completed, reopened and completed again elsewhere: the newer
    /// completion isn't this action's.
    @Test func undoingCompleteLeavesANewerCompletion() throws {
        let todo = store.todo()
        let undo = try #require(try todo.completeUndoably(today: today, now: store.now, in: store.context))
        try todo.reopen(today: today, in: store.context)
        try todo.complete(today: today, now: store.instant(1), in: store.context)

        #expect(try undo.perform(in: store.context) == nil)
        #expect(todo.completedAt == store.instant(1))
    }

    /// The review ticked the missed session of the completed task: opening
    /// the task again would leave it open with a done block.
    @Test func undoingCompleteLeavesATaskTheReviewTickedSince() throws {
        let todo = store.todo()
        let missed = store.block(todo, day: -1)
        let undo = try #require(try todo.completeUndoably(today: today, now: store.now, in: store.context))
        var draft = ReviewDraft()
        draft.setChoice(.done(actualMinutes: 30), for: missed)
        try DayReview.finish(
            day: store.day(-1), blocks: [missed], draft: draft, targetDay: today, now: store.now, in: store.context
        )

        #expect(try undo.perform(in: store.context) == nil)
        #expect(todo.completedAt == store.now)
    }

    /// The day was reviewed after the Delete: the task comes back, but not
    /// its block there, which would open the day again.
    @Test(arguments: [false, true])
    func undoingDeleteOpensNoBlockOnADayReviewedSince(hasHistory: Bool) throws {
        let todo = store.todo()
        store.block(todo, day: 0, startMinute: hasHistory ? 9 * 60 : 15 * 60)
        store.block(todo, day: 1)
        let undo = try #require(
            try todo.deleteUndoably(includingPlanned: true, today: today, now: store.now, in: store.context)
        )
        try DayReview.finish(
            day: today, blocks: try store.fetch(), draft: ReviewDraft(), targetDay: store.day(1), now: store.now,
            in: store.context
        )

        try undo.perform(in: store.context)

        #expect(try store.fetch(FetchDescriptor<Todo>()).map(\.isOpen) == [true])
        let blocks = try store.fetch(FetchDescriptor<Block>())
        #expect(blocks.filter(\.isOpen).map(\.day) == [store.day(1)])
        #expect(DayReview.unreviewedDays(
            blocks: blocks, reviews: try store.fetch(), today: today, includingToday: true
        ).isEmpty)
    }
}
