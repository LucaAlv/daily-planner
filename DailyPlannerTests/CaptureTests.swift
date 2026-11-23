import Foundation
import SwiftData
import Testing

@Suite("Capture")
struct CaptureTests {
    let store: Store

    init() throws { store = try Store() }

    @discardableResult
    func capture(_ title: String, estimate: Int? = nil) throws -> Todo? {
        try Todo.capture(title: title, estimateMinutes: estimate, in: store.context)
    }

    @Test(arguments: ["", "   ", "\n", " \t\n "])
    func blankTitleCreatesNothing(title: String) throws {
        #expect(try capture(title) == nil)
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
        #expect(!store.context.hasChanges)
    }

    @Test func outerWhitespaceIsTrimmedInnerKept() throws {
        let todo = try #require(try capture("  Call  the bank \n"))
        #expect(todo.title == "Call  the bank")
    }

    @Test func capturedTodoIsSavedOpenAndUnestimated() throws {
        try capture("Buy milk")
        // A fetch on the same context also returns unsaved inserts, so the
        // save is proven by the context having nothing pending.
        #expect(!store.context.hasChanges)
        let todos = try store.fetch(Todo.openDescriptor)
        #expect(todos.map(\.title) == ["Buy milk"])
        #expect(todos.first?.estimateMinutes == nil)
    }

    @Test func estimateIsStoredAndSaved() throws {
        try capture("Call the bank", estimate: 30)
        #expect(!store.context.hasChanges)
        #expect(try store.fetch(Todo.openDescriptor).first?.estimateMinutes == 30)
    }

    @Test(arguments: [0, -15])
    func nonPositiveEstimateIsStoredAsNone(estimate: Int) throws {
        #expect(try capture("Call the bank", estimate: estimate)?.estimateMinutes == nil)
    }

    @Test func firstTodoGetsIndexZero() throws {
        #expect(try capture("First")?.backlogSortIndex == 0)
    }

    @Test(arguments: [([0, 0], 1), ([3, 1], 4)] as [([Double], Double)])
    func indexGoesAfterHighestOpenIndex(existing: [Double], expected: Double) throws {
        for index in existing { store.todo(sortIndex: index) }
        #expect(try capture("New")?.backlogSortIndex == expected)
    }

    @Test func scheduledOpenTodoCountsTowardHighestIndex() throws {
        store.todo(sortIndex: 1)
        // Far enough ahead to be scheduled against the real clock too, so the
        // test still fails if capture ever filters through the backlog.
        store.block(store.todo("Scheduled", sortIndex: 5), day: 1000)
        #expect(try capture("New")?.backlogSortIndex == 6)
    }

    @Test func completedAndCancelledTodosDoNotCount() throws {
        store.todo(sortIndex: 1)
        store.todo("Done", sortIndex: 7).completedAt = store.now
        store.todo("Dropped", sortIndex: 9).cancelledAt = store.now
        #expect(try capture("New")?.backlogSortIndex == 2)
    }

    @Test func capturedTodoComesLastInBacklog() throws {
        // Created later than the capture, so only the sort index can put "New" last.
        store.todo("A", sortIndex: 0, createdAt: .distantFuture)
        store.todo("B", sortIndex: 2, createdAt: .distantFuture)
        try capture("New")
        let backlog = Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: store.today)
        #expect(backlog.map(\.title) == ["A", "B", "New"])
    }
}

/// A capture whose save throws, on a real read-only store.
@Suite("Capture, save fails")
struct FailedCaptureTests {
    func seeded() throws -> ReadOnlyStore {
        try ReadOnlyStore { $0.insert(Todo(title: "Seed", backlogSortIndex: 0)) }
    }

    func captureFails(in store: ReadOnlyStore) {
        #expect(throws: (any Error).self) {
            try Todo.capture(title: "New", estimateMinutes: 30, in: store.context)
        }
    }

    /// What `@Query` shows once it has refetched. Probed: the first fetch after
    /// a failed save still returns the insert, even after `capture` deleted it;
    /// the delete only shows in a fetch after pending changes are processed. The
    /// app gets that second fetch from the change notification the delete
    /// posts, and a hostless test has to ask for it.
    func openTitles(in store: ReadOnlyStore) throws -> [String] {
        _ = try store.fetch(Todo.openDescriptor)
        store.context.processPendingChanges()
        return try store.fetch(Todo.openDescriptor).map(\.title)
    }

    @Test func failedSaveThrowsAndLeavesNoTodo() throws {
        let store = try seeded()
        defer { store.remove() }
        captureFails(in: store)
        // A failed save leaves the insert in the context, so this fails if the
        // `context.delete(todo)` in `capture` goes.
        #expect(try openTitles(in: store) == ["Seed"])
    }

    @Test func laterSaveDoesNotPersistFailedCapture() throws {
        let store = try seeded()
        defer { store.remove() }
        captureFails(in: store)
        // Any write still pending would throw on this store. Not asserting
        // `!hasChanges` beforehand: the insert and delete pair stays pending.
        try store.context.save()
    }

    @Test func failedCaptureKeepsOtherPendingEdits() throws {
        let store = try seeded()
        defer { store.remove() }
        let seed = try #require(try store.fetch(Todo.openDescriptor).first)
        seed.title = "Renamed"
        captureFails(in: store)
        // Fails if `context.delete(todo)` becomes `rollback()`, which would
        // discard the rename too.
        #expect(seed.title == "Renamed")
        #expect(try openTitles(in: store) == ["Renamed"])
    }
}
