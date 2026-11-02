import Foundation
import SwiftData
import Testing

@Suite("Backlog reorder")
struct BacklogReorderTests {
    let store: Store

    init() throws { store = try Store() }

    /// Open todos at the given indices, in the order given.
    @discardableResult
    func seed(_ titles: [String], indices: [Double]? = nil) -> [Todo] {
        titles.enumerated().map { offset, title in
            store.todo(title, sortIndex: indices?[offset] ?? Double(offset))
        }
    }

    func visible() throws -> [Todo] {
        Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: store.now)
    }

    func backlogTitles() throws -> [String] { try visible().map(\.title) }

    /// Every open todo, hidden ones included, in the one global order.
    func globalTitles() throws -> [String] {
        try store.fetch(Todo.openDescriptor).sorted(by: Todo.isInBacklogOrder).map(\.title)
    }

    /// A drop on what the view currently renders.
    func move(_ source: [Int], to destination: Int, rendered: [UUID]? = nil) throws {
        try Todo.moveBacklog(
            fromOffsets: IndexSet(source), toOffset: destination,
            rendered: try rendered ?? visible().map(\.id), today: store.now, in: store.context
        )
    }

    @Test(arguments: [
        // `List.onMove` offsets, as in `ChecklistTests.move`.
        ([0], 3, ["B", "C", "A"]),
        ([2], 0, ["C", "A", "B"]),
        ([0], 2, ["B", "A", "C"]),
        ([1], 1, ["A", "B", "C"]),
        ([0, 2], 2, ["B", "A", "C"]),
        // Accessibility "Move Up" (i → i-1) and "Move Down" (i → i+2).
        ([2], 1, ["A", "C", "B"]),
        ([1], 0, ["B", "A", "C"]),
        ([1], 3, ["A", "C", "B"]),
    ] as [([Int], Int, [String])])
    func offsets(source: [Int], destination: Int, expected: [String]) throws {
        seed(["A", "B", "C"])
        try move(source, to: destination)
        #expect(try backlogTitles() == expected)
        #expect(try visible().map(\.backlogSortIndex) == [0, 1, 2])
    }

    @Test func hiddenTodosKeepTheirSlot() throws {
        let todos = seed(["V1", "H", "V2", "V3"])
        let scheduled = store.block(todos[1], day: 1)
        try move([2], to: 0)
        #expect(try backlogTitles() == ["V3", "V1", "V2"])
        #expect(try globalTitles() == ["V3", "H", "V1", "V2"])

        scheduled.outcome = .backlog
        #expect(try backlogTitles() == ["V3", "H", "V1", "V2"])
    }

    @Test func scheduledTodoIsRenumberedWithoutBeingPassed() throws {
        let todos = seed(["V1", "H", "V2"], indices: [0, 1, 2])
        store.block(todos[1], day: 1)
        try move([1], to: 0)
        #expect(try globalTitles() == ["V2", "H", "V1"])
        #expect(todos.map(\.backlogSortIndex) == [2, 1, 0])
    }

    @Test func tiedIndicesBecomeStrictlyIncreasingInTheShownOrder() throws {
        let created = store.now
        for title in ["A", "B", "C"] { store.todo(title, sortIndex: 0, createdAt: created) }
        let before = try backlogTitles()
        try move([2], to: 0)
        #expect(try backlogTitles() == [before[2], before[0], before[1]])
        #expect(try visible().map(\.backlogSortIndex) == [0, 1, 2])
    }

    @Test(arguments: [
        ([1], 1), ([1], 2),
        // Out of range, as when `@Query` changed between render and drop.
        ([5], 0), ([-1], 0), ([0], 4), ([0], -1),
    ] as [([Int], Int)])
    func noOpAndOutOfRangeMovesWriteNothing(source: [Int], destination: Int) throws {
        seed(["A", "B", "C"], indices: [3, 7, 9])
        try store.context.save()
        try move(source, to: destination)
        #expect(!store.context.hasChanges)
        #expect(try visible().map(\.backlogSortIndex) == [3, 7, 9])
    }

    @Test func staleRenderWritesNothing() throws {
        let todos = seed(["A", "B", "C"], indices: [3, 7, 9])
        try store.context.save()
        let rendered = try visible().map(\.id)
        // B gets scheduled after the render, so offsets 0 and 2 are in range
        // but point at different rows now.
        store.block(todos[1], day: 0)
        try store.context.save()
        try move([0], to: 2, rendered: rendered)
        #expect(!store.context.hasChanges)
        #expect(todos.map(\.backlogSortIndex) == [3, 7, 9])
    }

    @Test func captureAfterAMoveStillLandsLast() throws {
        seed(["A", "B", "C"])
        try move([2], to: 0)
        try Todo.capture(title: "New", in: store.context)
        #expect(try backlogTitles() == ["C", "A", "B", "New"])
    }

    @Test func completedAndCancelledTodosAreNotRenumbered() throws {
        let todos = seed(["A", "Done", "B", "Dropped", "C"], indices: [0, 10, 1, 20, 2])
        todos[1].completedAt = store.now
        todos[3].cancelledAt = store.now
        try move([2], to: 0)
        #expect(try backlogTitles() == ["C", "A", "B"])
        #expect(todos[1].backlogSortIndex == 10)
        #expect(todos[3].backlogSortIndex == 20)
    }

    /// The stored index of a completed todo is stale after a reorder, so a
    /// reopened one can land anywhere, usually last.
    @Test func reopenedCompletedTodoComesBackWithItsStaleIndex() throws {
        let todos = seed(["A", "B", "C", "D"])
        let block = store.block(todos[3], day: -1)
        block.markDone(at: store.day(-1))
        try move([1], to: 0)
        #expect(try backlogTitles() == ["B", "A", "C"])

        var draft = ReviewDraft(blocks: Block.review(on: store.day(-1), from: try store.fetch()))
        draft.setChoice(.backlog, for: block)
        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(), draft: draft,
            targetDay: store.day(1), now: store.now, in: store.context
        )
        #expect(try backlogTitles() == ["B", "A", "C", "D"])
        #expect(todos[3].backlogSortIndex == 3)
    }
}
