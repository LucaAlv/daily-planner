import Foundation
import SwiftData
import Testing

@Suite("Backlog complete and delete")
struct BacklogCompleteDeleteTests {
    let store: Store

    init() throws { store = try Store() }

    var today: Date { Calendar.current.startOfDay(for: store.now) }

    func backlog() throws -> [Todo] {
        Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today)
    }

    // MARK: complete

    @Test func completeClosesTheTodoWithoutABlockAndSaves() throws {
        let todo = store.todo("Call the bank")
        #expect(try todo.complete(today: today, now: store.now, in: store.context))
        #expect(todo.completedAt == store.now)
        #expect(todo.cancelledAt == nil)
        #expect(todo.blocks?.isEmpty ?? true)
        #expect(!store.context.hasChanges)
        #expect(try backlog().isEmpty)
    }

    /// The missed session's day still reviews it.
    @Test func completeLeavesAnEarlierOpenBlockOpen() throws {
        let todo = store.todo()
        let missed = store.block(todo, day: -1)
        #expect(try todo.complete(today: today, now: store.now, in: store.context))
        #expect(missed.isOpen)
        #expect(missed.actualMinutes == nil)
    }

    @Test(arguments: [0, 1])
    func completeRefusesAPlannedTodo(day: Int) throws {
        let todo = store.todo()
        store.block(todo, day: day, startMinute: nil)
        #expect(try !todo.complete(today: today, now: store.now, in: store.context))
        #expect(todo.completedAt == nil)
    }

    @Test func completeRefusesAClosedTodo() throws {
        let done = store.todo("Done")
        done.completedAt = store.day(-1)
        let dropped = store.todo("Dropped")
        dropped.cancelledAt = store.day(-1)
        #expect(try !done.complete(today: today, now: store.now, in: store.context))
        #expect(try !dropped.complete(today: today, now: store.now, in: store.context))
        #expect(done.completedAt == store.day(-1))
        #expect(dropped.completedAt == nil)
    }

    // MARK: delete

    @Test func deleteRemovesANeverPlannedTodoAndItsChecklist() throws {
        let todo = store.todo("Typo")
        todo.addChecklistItem(title: "Step", in: store.context)
        let kept = store.todo("Kept", sortIndex: 1)
        try store.context.save()

        #expect(try todo.delete(today: today, now: store.now, in: store.context) == .deleted)
        #expect(!store.context.hasChanges)
        #expect(try store.fetch(FetchDescriptor<Todo>()).map(\.id) == [kept.id])
        #expect(try store.fetch(FetchDescriptor<ChecklistItem>()).isEmpty)
    }

    /// Past days keep their blocks, so finished reviews and the accuracy
    /// average don't change; the open one is closed as Drop closes it.
    @Test func deleteCancelsATodoWithHistory() throws {
        let todo = store.todo()
        let sentBack = store.block(todo, day: -3, outcome: .backlog)
        let missed = store.block(todo, day: -1, actualMinutes: 45)

        #expect(try todo.delete(today: today, now: store.now, in: store.context) == .cancelled)
        #expect(todo.cancelledAt == store.now)
        #expect(todo.completedAt == nil)
        #expect(sentBack.outcome == .backlog)
        #expect(missed.outcome == .dropped)
        #expect(missed.actualMinutes == nil)
        #expect(missed.isReviewLocked)
        #expect(!store.context.hasChanges)
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 2)
        #expect(try backlog().isEmpty)
    }

    @Test(arguments: [0, 1])
    func deleteRefusesAPlannedTodo(day: Int) throws {
        let todo = store.todo()
        let block = store.block(todo, day: day)
        #expect(try todo.delete(today: today, now: store.now, in: store.context) == .refused)
        #expect(todo.cancelledAt == nil)
        #expect(block.isOpen)
        #expect(try store.fetch(FetchDescriptor<Todo>()).count == 1)
    }

    @Test func deleteRefusesAClosedTodo() throws {
        let done = store.todo("Done")
        done.completedAt = store.day(-1)
        #expect(try done.delete(today: today, now: store.now, in: store.context) == .refused)
        #expect(done.cancelledAt == nil)
        #expect(try store.fetch(FetchDescriptor<Todo>()).count == 1)
    }

    // MARK: failed saves

    /// Nothing is rolled back: the change stays pending, and another todo's
    /// unsaved tick survives.
    @Test func failedCompleteLeavesTheChangePendingAndOtherEditsAlone() throws {
        let today = Calendar.current.startOfDay(for: .now)
        let store = try ReadOnlyStore {
            $0.insert(Todo(title: "Backlog", backlogSortIndex: 0))
            let other = Todo(title: "Ticked", backlogSortIndex: 1)
            $0.insert(other)
            $0.insert(Block(todo: other, day: today, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first { $0.title == "Backlog" })
        let otherBlock = try #require(try store.fetch(FetchDescriptor<Block>()).first)
        otherBlock.markDone(at: .now)

        #expect(throws: (any Error).self) { try todo.complete(today: today, now: .now, in: store.context) }
        #expect(todo.completedAt != nil)
        #expect(otherBlock.outcome == .done)
    }

    @Test func failedDeleteLeavesTheDeletionPendingAndOtherEditsAlone() throws {
        let today = Calendar.current.startOfDay(for: .now)
        let store = try ReadOnlyStore {
            $0.insert(Todo(title: "Typo", backlogSortIndex: 0))
            let other = Todo(title: "Ticked", backlogSortIndex: 1)
            $0.insert(other)
            $0.insert(Block(todo: other, day: today, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first { $0.title == "Typo" })
        let otherBlock = try #require(try store.fetch(FetchDescriptor<Block>()).first)
        otherBlock.markDone(at: .now)

        #expect(throws: (any Error).self) { try todo.delete(today: today, now: .now, in: store.context) }
        #expect(todo.isDeleted)
        #expect(otherBlock.outcome == .done)
    }
}
