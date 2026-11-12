import Foundation
import SwiftData
import Testing

/// Fresh in-memory store per test. The container is kept alive alongside its
/// context, since a context outliving its container fails in confusing ways.
struct Store {
    let container: ModelContainer
    let context: ModelContext
    /// Noon on the day EU daylight saving starts, so day steps cross a DST change.
    let now = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 12))!

    init() throws {
        container = try ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        context = container.mainContext
    }

    /// `now` shifted by whole calendar days; never ±86400, which breaks across DST.
    func day(_ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: now)!
    }

    @discardableResult
    func todo(_ title: String = "Task", sortIndex: Double = 0, createdAt: Date? = nil) -> Todo {
        let todo = Todo(title: title, backlogSortIndex: sortIndex)
        if let createdAt { todo.createdAt = createdAt }
        context.insert(todo)
        return todo
    }

    @discardableResult
    func block(
        _ todo: Todo, day offset: Int, startMinute: Int? = 9 * 60, plannedMinutes: Int = 30,
        outcome: Block.Outcome? = nil, actualMinutes: Int? = nil
    ) -> Block {
        let block = Block(todo: todo, day: day(offset), startMinute: startMinute, plannedMinutes: plannedMinutes)
        block.outcome = outcome
        block.actualMinutes = actualMinutes
        context.insert(block)
        return block
    }

    func review(day offset: Int) {
        context.insert(DayReview(day: day(offset)))
    }

    func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T> = FetchDescriptor<T>()) throws -> [T] {
        try context.fetch(descriptor)
    }
}

/// A file-backed store that opens read-only, so every save really throws
/// (Cocoa error 513) with no seam in production code. In-memory plus
/// `allowsSave: false` fails at container load, hence the file. Call `remove()`
/// at the end of each test.
struct ReadOnlyStore {
    let container: ModelContainer
    let context: ModelContext
    private let directory: URL

    /// `seed` runs on a writable container at the same URL, which is saved and
    /// released before the store reopens read-only.
    init(seed: (ModelContext) throws -> Void = { _ in }) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ReadOnlyStore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("test.store")
        try Self.seedStore(at: url, seed)
        container = try ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(url: url, allowsSave: false)
        )
        context = container.mainContext
    }

    private static func seedStore(at url: URL, _ seed: (ModelContext) throws -> Void) throws {
        let writable = try ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(url: url)
        )
        try seed(writable.mainContext)
        try writable.mainContext.save()
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }

    func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T> = FetchDescriptor<T>()) throws -> [T] {
        try context.fetch(descriptor)
    }
}

@Suite("Backlog")
struct BacklogTests {
    let store: Store

    init() throws { store = try Store() }

    func backlogTitles() throws -> [String] {
        Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: store.now).map(\.title)
    }

    @Test func todoWithoutBlocksIsInBacklog() throws {
        store.todo("Inbox")
        #expect(try backlogTitles() == ["Inbox"])
    }

    @Test func completedAndCancelledTodosAreExcluded() throws {
        store.todo("Done").completedAt = store.now
        store.todo("Dropped").cancelledAt = store.now
        store.todo("Open")
        #expect(try backlogTitles() == ["Open"])
    }

    @Test(arguments: [9 * 60, nil] as [Int?])
    func openBlockTodayRemovesFromBacklog(startMinute: Int?) throws {
        store.block(store.todo(), day: 0, startMinute: startMinute)
        #expect(try backlogTitles().isEmpty)
    }

    @Test func openBlockTomorrowRemovesFromBacklog() throws {
        store.block(store.todo(), day: 1)
        #expect(try backlogTitles().isEmpty)
    }

    @Test func todoWhoseOnlyOpenBlockIsPastReturnsToBacklog() throws {
        store.block(store.todo("Missed"), day: -1)
        #expect(try backlogTitles() == ["Missed"])
    }

    /// The block rule in isolation: in the app, marking a block done also sets
    /// the todo's `completedAt`, which excludes it on its own.
    @Test(arguments: [Block.Outcome.done, .moved, .backlog])
    func closedBlockTodayDoesNotCountAsOpen(outcome: Block.Outcome) throws {
        store.block(store.todo("Rescheduled"), day: 0, outcome: outcome)
        #expect(try backlogTitles() == ["Rescheduled"])
    }

    @Test func backlogIsSortedBySortIndexThenCreation() {
        let todos = [
            store.todo("C", sortIndex: 2, createdAt: store.day(-1)),
            store.todo("B", sortIndex: 1, createdAt: store.day(0)),
            store.todo("D", sortIndex: 2, createdAt: store.day(0)),
            store.todo("A", sortIndex: 1, createdAt: store.day(-2)),
        ]
        #expect(Todo.backlog(from: todos, today: store.now).map(\.title) == ["A", "B", "C", "D"])
    }

    @Test func equalIndexAndCreationAreOrderedById() {
        let todos = ["A", "B", "C"].map { store.todo($0, sortIndex: 1, createdAt: store.now) }
        let byID = todos.sorted { $0.id.uuidString < $1.id.uuidString }.map(\.title)
        #expect(Todo.backlog(from: todos, today: store.now).map(\.title) == byID)
        #expect(Todo.backlog(from: todos.reversed(), today: store.now).map(\.title) == byID)
    }

    @Test func openDescriptorFetchesExactlyTheOpenTodos() throws {
        store.todo("Open")
        store.todo("Done").completedAt = store.now
        store.todo("Dropped").cancelledAt = store.now
        #expect(try store.fetch(Todo.openDescriptor).map(\.title) == ["Open"])
    }
}

@Suite("Unreviewed days")
struct UnreviewedDaysTests {
    let store: Store

    init() throws { store = try Store() }

    func unreviewed(includingToday: Bool = false) throws -> [Date] {
        DayReview.unreviewedDays(
            blocks: try store.fetch(), reviews: try store.fetch(),
            today: store.now, includingToday: includingToday
        )
    }

    func startOfDay(_ offset: Int) -> Date {
        Calendar.current.startOfDay(for: store.day(offset))
    }

    @Test func pastDayWithBlocksAndNoReviewIsListed() throws {
        store.block(store.todo(), day: -1, outcome: .done)
        #expect(try unreviewed() == [startOfDay(-1)])
    }

    @Test func reviewedDayIsNotListed() throws {
        store.block(store.todo(), day: -1, outcome: .done).actualMinutes = 30
        store.block(store.todo(), day: -1, outcome: .backlog)
        store.review(day: -1)
        #expect(try unreviewed().isEmpty)
    }

    /// A block added or unticked after the review brings the day back.
    @Test func reviewedDayWithAnOpenBlockIsListed() throws {
        store.block(store.todo(), day: -1, outcome: .backlog)
        store.block(store.todo(), day: -1)
        store.review(day: -1)
        #expect(try unreviewed() == [startOfDay(-1)])
    }

    @Test func reviewedDayWithADoneBlockWithoutActualTimeIsListed() throws {
        store.block(store.todo(), day: -1, outcome: .done)
        store.review(day: -1)
        #expect(try unreviewed() == [startOfDay(-1)])
    }

    @Test func todayIsListedOnlyDuringTheEveningSession() throws {
        store.block(store.todo(), day: 0)
        #expect(try unreviewed(includingToday: false).isEmpty)
        #expect(try unreviewed(includingToday: true) == [startOfDay(0)])
    }

    @Test func futureDaysAreNeverListed() throws {
        store.block(store.todo(), day: 1)
        #expect(try unreviewed(includingToday: true).isEmpty)
    }

    @Test func eachDayIsListedOnceAndDuplicateReviewsStillCount() throws {
        let todo = store.todo()
        store.block(todo, day: -2)
        store.block(todo, day: -2, startMinute: nil)
        store.block(todo, day: -1, outcome: .moved)
        store.review(day: -1)
        store.review(day: -1)
        #expect(try unreviewed() == [startOfDay(-2)])
    }

    @Test func daysAreSortedOldestFirst() throws {
        let todo = store.todo()
        for offset in [-1, -3, -2] { store.block(todo, day: offset) }
        #expect(try unreviewed() == [startOfDay(-3), startOfDay(-2), startOfDay(-1)])
    }

    @Test func blocksWithoutTodoAreIgnored() throws {
        store.block(store.todo(), day: -1).todo = nil
        #expect(try unreviewed().isEmpty)
    }
}
