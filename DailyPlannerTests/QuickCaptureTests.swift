import Foundation
import os
import SwiftData
import Testing

/// Add Task on a goal's page and on Plan's goals page, which goes by quick
/// entry's rules: a failed save keeps the typed title and shows quick entry's
/// line under the field (#219). Failures use `FaultyStore`.
@Suite("Add Task on a goal")
struct QuickCaptureTests {
    let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "QuickCaptureTests")

    func store() throws -> FaultyStore {
        try FaultyStore {
            $0.insert(Goal(title: "Write the docs", horizon: .week, periodStart: CalendarDay(.now)))
        }
    }

    func goal(in store: FaultyStore) throws -> Goal {
        try #require(try store.fetch(FetchDescriptor<Goal>()).first)
    }

    /// Nothing typed is lost, nothing half-made shows in the goal, and
    /// return tries again.
    @Test func aFailedAddTaskKeepsTheTitleAndShowsTheLine() throws {
        let store = try store()
        defer { store.remove() }
        let goal = try goal(in: store)
        var entry = QuickEntryState(title: "Outline")
        try store.refuseSaves()

        let result = QuickCapture.submit(&entry, goal: goal, in: store.context, animation: nil, logger: logger)

        #expect(result.captured == nil)
        #expect(result.keepsFocus)
        #expect(entry.title == "Outline")
        #expect(entry.saveFailed)
        #expect(goal.sortedTodos.open.isEmpty)
        // The second fetch, as `FailedCaptureTests.openTitles` explains.
        _ = try store.fetch(Todo.openDescriptor)
        store.context.processPendingChanges()
        #expect(try store.fetch(Todo.openDescriptor).isEmpty)
    }

    @Test func aSecondReturnAddsTheTaskOnceTheStoreWorks() throws {
        let store = try store()
        defer { store.remove() }
        let goal = try goal(in: store)
        var entry = QuickEntryState(title: "Outline")
        try store.refuseSaves()
        _ = QuickCapture.submit(&entry, goal: goal, in: store.context, animation: nil, logger: logger)
        try store.acceptSaves()

        let result = QuickCapture.submit(&entry, goal: goal, in: store.context, animation: nil, logger: logger)

        #expect(result.keepsFocus)
        #expect(entry == QuickEntryState())
        #expect(goal.sortedTodos.open.map(\.title) == ["Outline"])
        #expect(!store.context.hasChanges)
        let saved = try ModelContext(store.container).fetch(FetchDescriptor<Todo>())
        #expect(saved.map(\.goal?.title) == ["Write the docs"])
    }
}
