import Foundation
import SwiftData
import Testing

/// What the next save stores after one that failed, with nothing fetched in
/// between: SwiftData alone writes the failed save's new models a second
/// time, whatever became of them since (`SaveRetryGuard`).
@Suite("Saving after a failed save")
struct SaveRetryGuardTests {
    private func store() throws -> FaultyStore {
        try FaultyStore { $0.insert(Goal(title: "Ship v1", horizon: .project, periodStart: nil)) }
    }

    /// Adds a task with a checklist item and fails to save it.
    private func addUnsavedTask(to goal: Goal, in store: FaultyStore) throws -> Todo {
        try store.refuseSaves()
        let todo = Todo(title: "Outline", backlogSortIndex: 0)
        store.context.insert(todo)
        todo.goal = goal
        todo.addChecklistItem(title: "Chapters", in: store.context)
        #expect(throws: (any Error).self) { try store.context.save() }
        return todo
    }

    /// The titles of the tasks and checklist items on disk.
    private func stored(in store: FaultyStore) throws -> [String] {
        let context = ModelContext(store.container)
        return try context.fetch(FetchDescriptor<Todo>()).map(\.title)
            + context.fetch(FetchDescriptor<ChecklistItem>()).map(\.title)
    }

    @Test(arguments: [0, 1, 3]) func aKeptTaskIsStoredOnce(furtherFailures: Int) throws {
        let store = try store()
        defer { store.remove() }
        let goal = try #require(try store.fetch(FetchDescriptor<Goal>()).first)
        _ = try addUnsavedTask(to: goal, in: store)
        for _ in 0..<furtherFailures { #expect(throws: (any Error).self) { try store.context.save() } }

        try store.acceptSaves()
        try store.context.save()

        #expect(try stored(in: store) == ["Outline", "Chapters"])
        #expect(goal.todos?.count == 1)
    }

    /// As a failed Add Task does: the task goes, its title stays in the field.
    @Test func aTaskTakenBackIsntStored() throws {
        let store = try store()
        defer { store.remove() }
        let goal = try #require(try store.fetch(FetchDescriptor<Goal>()).first)
        let todo = try addUnsavedTask(to: goal, in: store)
        goal.todos?.removeAll { $0 === todo }
        store.context.delete(todo)

        try store.acceptSaves()
        goal.notes = "By spring"
        try store.context.save()

        #expect(try stored(in: store).isEmpty)
        #expect(try ModelContext(store.container).fetch(FetchDescriptor<Goal>()).map(\.notes) == ["By spring"])
    }

    /// As a failed review does.
    @Test func aRolledBackTaskIsntStored() throws {
        let store = try store()
        defer { store.remove() }
        let goal = try #require(try store.fetch(FetchDescriptor<Goal>()).first)
        _ = try addUnsavedTask(to: goal, in: store)
        store.context.rollback()

        try store.acceptSaves()
        goal.notes = "By spring"
        try store.context.save()

        #expect(try stored(in: store).isEmpty)
        #expect(try ModelContext(store.container).fetch(FetchDescriptor<Goal>()).map(\.notes) == ["By spring"])
    }
}
