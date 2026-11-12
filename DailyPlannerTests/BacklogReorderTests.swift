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

    /// Saves, runs `body`, and returns how many records it changed: one
    /// CloudKit write each once the store syncs.
    func writes(_ body: () throws -> Void) throws -> Int {
        try store.context.save()
        try body()
        return store.context.changedModelsArray.count
    }

    @Test(arguments: [
        // `List.onMove` offsets, as in `ChecklistTests.move`. Seeded at 0, 1, 2:
        // the moved row takes the midpoint of its neighbours, or a step past
        // the end, and the others keep theirs.
        ([0], 3, ["B", "C", "A"], [1, 2, 3]),
        ([2], 0, ["C", "A", "B"], [-1, 0, 1]),
        ([0], 2, ["B", "A", "C"], [1, 1.5, 2]),
        ([1], 1, ["A", "B", "C"], [0, 1, 2]),
        ([0, 2], 2, ["B", "A", "C"], [1, 2, 3]),
        // Accessibility "Move Up" (i → i-1) and "Move Down" (i → i+2).
        ([2], 1, ["A", "C", "B"], [0, 0.5, 1]),
        ([1], 0, ["B", "A", "C"], [-1, 0, 2]),
        ([1], 3, ["A", "C", "B"], [0, 2, 3]),
    ] as [([Int], Int, [String], [Double])])
    func offsets(source: [Int], destination: Int, expected: [String], indices: [Double]) throws {
        seed(["A", "B", "C"])
        try move(source, to: destination)
        #expect(try backlogTitles() == expected)
        #expect(try visible().map(\.backlogSortIndex) == indices)
    }

    /// The full renumber this replaced wrote every row a long move shifted.
    @Test(arguments: [([0], 6), ([5], 0), ([1], 5), ([4], 1)] as [([Int], Int)])
    func aSingleMoveWritesOneRecord(source: [Int], destination: Int) throws {
        seed(["A", "B", "C", "D", "E", "F"])
        let expected = try visible().reordered(fromOffsets: IndexSet(source), toOffset: destination).map(\.title)
        #expect(try writes { try move(source, to: destination) } == 1)
        #expect(try backlogTitles() == expected)
    }

    @Test func movesToEitherEndStepPastTheEnds() throws {
        let todos = seed(["A", "B", "C"], indices: [4, 6, 9])
        try move([0], to: 3)
        #expect(try backlogTitles() == ["B", "C", "A"])
        #expect(todos[0].backlogSortIndex == 10)
        try move([2], to: 0)
        #expect(try backlogTitles() == ["A", "B", "C"])
        #expect(todos[0].backlogSortIndex == 5)
        #expect(todos[1...].map(\.backlogSortIndex) == [6, 9])
    }

    @Test func tiedNeighboursAreRenumbered() throws {
        let created = store.now
        for title in ["A", "B"] { store.todo(title, sortIndex: 0, createdAt: created) }
        store.todo("C", sortIndex: 1, createdAt: created)
        let before = try backlogTitles()
        try move([2], to: 1)
        #expect(try backlogTitles() == [before[0], "C", before[1]])
        #expect(try visible().map(\.backlogSortIndex) == [0, 1, 2])
    }

    /// Ties sort by creation and id, so they can stay until a move lands
    /// between them.
    @Test func tiesElsewhereStillWriteOneRecord() throws {
        let created = store.now
        for title in ["A", "B", "C"] { store.todo(title, sortIndex: 0, createdAt: created) }
        store.todo("D", sortIndex: 1, createdAt: created)
        let before = try backlogTitles()
        #expect(try writes { try move([2], to: 0) } == 1)
        #expect(try backlogTitles() == [before[2], before[0], before[1], "D"])
        #expect(try visible().map(\.backlogSortIndex) == [-1, 0, 0, 1])
    }

    @Test(arguments: [
        // No `Double` between two adjacent values.
        ([1, 1.0.nextUp, 2], [2], 1, ["A", "C", "B"]),
        // A step of 1 is lost past a huge index.
        ([0, 1e300, 1e301], [0], 3, ["B", "C", "A"]),
        ([-1e301, -1e300, 0], [2], 0, ["C", "A", "B"]),
    ] as [([Double], [Int], Int, [String])])
    func noRoomRespacesUntilItFits(indices: [Double], source: [Int], destination: Int, expected: [String]) throws {
        seed(["A", "B", "C"], indices: indices)
        try move(source, to: destination)
        #expect(try backlogTitles() == expected)
        #expect(try visible().map(\.backlogSortIndex) == [0, 1, 2])
    }

    /// SQLite stores NaN as NULL, which reads back as 0, so a NaN index can't
    /// outlive a save (or a CloudKit import, which saves). Infinity is stored.
    @Test func aSaveTurnsANaNIndexIntoZeroButKeepsInfinity() throws {
        store.todo("A", sortIndex: .nan)
        store.todo("B", sortIndex: .infinity)
        try store.context.save()
        let fresh = ModelContext(store.container)
        let stored = try fresh.fetch(FetchDescriptor<Todo>(sortBy: [SortDescriptor(\.title)]))
        #expect(stored.map(\.backlogSortIndex) == [0, .infinity])
    }

    /// Only an unsaved NaN can reach the order (see above). It sorts last,
    /// like infinity, so the view and the move agree; moving it gives it a
    /// finite index like any moved row, and the others keep theirs. Unsaved,
    /// since a save would turn it into 0.
    @Test func anUnsavedNaNIndexSortsLastAndMovesLikeAnyRow() throws {
        seed(["A", "B", "C"], indices: [0, .nan, 2])
        #expect(try backlogTitles() == ["A", "C", "B"])
        try move([2], to: 0)
        #expect(try backlogTitles() == ["B", "A", "C"])
        #expect(try visible().map(\.backlogSortIndex) == [-1, 0, 2])
    }

    /// Non-finite indices sort to the ends; any move heals them next to their
    /// finite neighbours and leaves the rest alone, so one corrupt row costs
    /// one write, not a renumber.
    @Test func nonFiniteIndicesAreHealedWithoutRenumberingTheRest() throws {
        let todos = seed(["A", "B", "C", "D", "E"], indices: [0, 1, 2, .infinity, -.infinity])
        #expect(try backlogTitles() == ["E", "A", "B", "C", "D"])
        #expect(try writes { try move([1], to: 3) } == 3)
        #expect(try backlogTitles() == ["E", "B", "A", "C", "D"])
        #expect(todos.map(\.backlogSortIndex) == [1.5, 1, 2, 3, 0])
    }

    /// Ties on index and creation fall back to the id, compared as a `UUID`;
    /// its byte order is the `uuidString` order `Block.timeline` uses.
    @Test func tiesSortByIDInUUIDStringOrder() throws {
        let created = store.now
        for offset in 0..<20 { store.todo("T\(offset)", sortIndex: 0, createdAt: created) }
        let shown = try visible()
        #expect(shown.map(\.id.uuidString) == shown.map(\.id.uuidString).sorted())
    }

    /// No room between H and C, so the window widens to B and D, which bound
    /// three evenly spaced indices: H's stays, and only E and C are written.
    @Test func respacingWritesOnlyTheTodosAroundTheGap() throws {
        let todos = seed(["A", "B", "H", "C", "D", "E"], indices: [0, 1, 2, 2.0.nextUp, 5, 6])
        store.block(todos[2], day: 1)
        #expect(try writes { try move([4], to: 2) } == 2)
        #expect(try backlogTitles() == ["A", "B", "E", "C", "D"])
        #expect(try globalTitles() == ["A", "B", "H", "E", "C", "D"])
        #expect(todos.map(\.backlogSortIndex) == [0, 1, 2, 4, 5, 3])
    }

    /// Tied neighbours widen the window over the hidden todo, which is
    /// respaced in place; the row before the window keeps its index.
    @Test func respacingKeepsAHiddenTodoInPlace() throws {
        let todos = ["V1", "H", "V2", "V3"].enumerated().map { offset, title in
            store.todo(title, sortIndex: 0, createdAt: store.now.addingTimeInterval(Double(offset)))
        }
        store.block(todos[1], day: 1)
        #expect(try writes { try move([2], to: 1) } == 3)
        #expect(try globalTitles() == ["V1", "H", "V3", "V2"])
        #expect(todos.map(\.backlogSortIndex) == [0, 1, 3, 2])
    }

    /// Each move halves the gap after A, so `Double` runs out after about 52
    /// moves; one respace makes room again and the order never slips.
    @Test func repeatedMovesIntoOneGapRespaceOnce() throws {
        let todos = seed(["A", "B", "C"], indices: [1, 2, 3])
        var renumbers = 0
        for _ in 0..<100 {
            let expected = try visible().reordered(fromOffsets: [2], toOffset: 1).map(\.title)
            let written = try writes { try move([2], to: 1) }
            #expect(try backlogTitles() == expected)
            if written > 1 { renumbers += 1 }
        }
        #expect(renumbers == 1)
        #expect(todos[0].backlogSortIndex == 0)
    }

    @Test func hiddenTodosKeepTheirPlaceAmongRowsThatDidntMove() throws {
        let todos = seed(["V1", "H", "V2", "V3"])
        let scheduled = store.block(todos[1], day: 1)
        #expect(try writes { try move([2], to: 0) } == 1)
        #expect(try backlogTitles() == ["V3", "V1", "V2"])
        #expect(try globalTitles() == ["V3", "V1", "H", "V2"])

        scheduled.outcome = .backlog
        #expect(try backlogTitles() == ["V3", "V1", "H", "V2"])
    }

    /// The moved row passes only the hidden todos it has to, so it stays on
    /// its own side of one between its new neighbours.
    @Test(arguments: [
        (["V1", "V2", "H", "V3"], [0], 2, ["V2", "V1", "H", "V3"]),
        (["V1", "H", "V2", "V3"], [2], 1, ["V1", "H", "V3", "V2"]),
        // To either end: inside leading and trailing hidden todos.
        (["H1", "V1", "V2", "H2"], [1], 0, ["H1", "V2", "V1", "H2"]),
        (["H1", "V1", "V2", "H2"], [0], 2, ["H1", "V2", "V1", "H2"]),
    ] as [([String], [Int], Int, [String])])
    func aMovedRowKeepsItsSideOfHiddenTodosInTheGap(
        titles: [String], source: [Int], destination: Int, expected: [String]
    ) throws {
        for todo in seed(titles) where todo.title.hasPrefix("H") { store.block(todo, day: 1) }
        #expect(try writes { try move(source, to: destination) } == 1)
        #expect(try globalTitles() == expected)
    }

    /// Random single-row drops over a backlog with hidden todos: the backlog
    /// shows the drop, every other open todo keeps its global order, and the
    /// indices stay distinct. Packed indices (adjacent `Double`s) leave no room
    /// anywhere, so that run respaces over and over.
    @Test(arguments: [false, true])
    func randomMovesOnlyMoveTheDraggedRow(packed: Bool) throws {
        let indices = (0..<10).reduce(into: [Double]()) { indices, offset in
            indices.append(offset == 0 ? 1 : packed ? indices[offset - 1].nextUp : Double(offset + 1))
        }
        let todos = seed((0..<10).map { "T\($0)" }, indices: indices)
        for todo in [todos[0], todos[4], todos[9]] { store.block(todo, day: 1) }
        var random = SeededRandom(state: 42)
        var respaces = 0
        for _ in 0..<300 {
            let shown = try visible()
            let source = Int.random(in: shown.indices, using: &random)
            let destination = Int.random(in: 0...shown.count, using: &random)
            let dragged = shown[source].title
            let others = try globalTitles().filter { $0 != dragged }
            let expected = shown.reordered(fromOffsets: [source], toOffset: destination).map(\.title)

            let written = try writes { try move([source], to: destination) }
            #expect(try backlogTitles() == expected)
            #expect(try globalTitles().filter { $0 != dragged } == others)
            let stored = try store.fetch(Todo.openDescriptor).sorted(by: Todo.isInBacklogOrder).map(\.backlogSortIndex)
            #expect(zip(stored, stored.dropFirst()).allSatisfy { $0 < $1 })
            #expect((written == 0) == (expected == shown.map(\.title)))
            if written > 1 { respaces += 1 }
        }
        if packed { #expect(respaces > 0) }
    }

    /// The first row's move picks the side for all of them, so D, which
    /// came from below, lands on A's side of H.
    @Test func severalRowsMoveAsOneBlock() throws {
        let todos = seed(["A", "B", "H", "C", "D"])
        store.block(todos[2], day: 1)
        #expect(try writes { try move([0, 3], to: 2) } == 2)
        #expect(try backlogTitles() == ["B", "A", "D", "C"])
        #expect(try globalTitles() == ["B", "A", "D", "H", "C"])
        let shown = try visible().map(\.backlogSortIndex)
        #expect(zip(shown, shown.dropFirst()).allSatisfy { $0 < $1 })
        // Evenly spaced between B (1) and H (2).
        #expect(todos[0].backlogSortIndex > 1 && todos[4].backlogSortIndex < 2)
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

    @Test(arguments: [([2], 0, ["C", "A", "B"]), ([0], 3, ["B", "C", "A"])] as [([Int], Int, [String])])
    func captureAfterAMoveStillLandsLast(source: [Int], destination: Int, expected: [String]) throws {
        seed(["A", "B", "C"])
        try move(source, to: destination)
        try Todo.capture(title: "New", in: store.context)
        #expect(try backlogTitles() == expected + ["New"])
    }

    @Test func completedAndCancelledTodosAreNotWritten() throws {
        let todos = seed(["A", "Done", "B", "Dropped", "C"], indices: [1, 10, 1.0.nextUp, 20, 2])
        todos[1].completedAt = store.now
        todos[3].cancelledAt = store.now
        // No room between A and B, so this renumbers the open todos.
        try move([2], to: 1)
        #expect(try backlogTitles() == ["A", "C", "B"])
        #expect(try visible().map(\.backlogSortIndex) == [0, 1, 2])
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

/// A deterministic generator, so a failing random sequence reproduces.
private struct SeededRandom: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        // SplitMix64.
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
