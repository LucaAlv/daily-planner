import Foundation
import SQLite3
import SwiftData
import Testing

/// Fresh in-memory store per test. The container is kept alive alongside its
/// context, since a context outliving its container fails in confusing ways.
struct Store {
    let container: ModelContainer
    let context: ModelContext
    /// Noon on the day EU daylight saving starts, so day steps cross a DST change.
    let now = Calendar.localGregorian.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 12))!

    init() throws {
        container = try AppSchema.inMemoryContainer()
        context = container.mainContext
    }

    /// The day of `now`.
    var today: CalendarDay { CalendarDay(now) }

    /// `offset` days from today.
    func day(_ offset: Int) -> CalendarDay {
        today.adding(days: offset)
    }

    /// `now` shifted by whole calendar days, an instant on that day; never
    /// ±86400, which breaks across DST.
    func instant(_ offset: Int) -> Date {
        Calendar.localGregorian.date(byAdding: .day, value: offset, to: now)!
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
            for: AppSchema.schema, configurations: ModelConfiguration(url: url, allowsSave: false)
        )
        context = container.mainContext
    }

    fileprivate static func seedStore(at url: URL, _ seed: (ModelContext) throws -> Void) throws {
        let writable = try ModelContainer(for: AppSchema.schema, configurations: ModelConfiguration(url: url))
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

/// A writable file-backed store that refuses inserts into one table until
/// `acceptInserts()`, so a save that adds such a row throws and any other one
/// works. A SQLite trigger does it, with no seam in production code. Call
/// `remove()` at the end of each test.
struct InsertRefusingStore {
    let container: ModelContainer
    let context: ModelContext
    private let directory: URL
    private var url: URL { directory.appendingPathComponent("test.store") }

    /// `table` is Core Data's name for the model's, such as `ZDAYREVIEW`.
    /// `seed` is saved before the trigger exists.
    init(refusing table: String, seed: (ModelContext) throws -> Void = { _ in }) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("InsertRefusingStore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("test.store")
        try ReadOnlyStore.seedStore(at: url, seed)
        // Overflows, an ordinary error that the save throws. `RAISE(ABORT)`
        // would crash: Core Data takes it for a locking conflict.
        try Self.execute(
            "CREATE TRIGGER refuseInsert BEFORE INSERT ON \(table) BEGIN SELECT abs(-9223372036854775807 - 1); END",
            at: url
        )
        container = try ModelContainer(for: AppSchema.schema, configurations: ModelConfiguration(url: url))
        context = container.mainContext
    }

    func acceptInserts() throws {
        try Self.execute("DROP TRIGGER refuseInsert", at: url)
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }

    /// Fails the test if SQLite refuses `sql`, such as for a table that isn't there.
    fileprivate static func execute(_ sql: String, at url: URL) throws {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        try #require(sqlite3_open(url.path, &database) == SQLITE_OK)
        // SwiftData's own connection can still hold a lock for a moment. SQLite
        // would otherwise fail at once with `SQLITE_BUSY`.
        sqlite3_busy_timeout(database, 5000)
        try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
    }
}

/// Of the saves in Finish, only the one that marks a day reviewed throws.
typealias ReviewRefusingStore = InsertRefusingStore

extension ReviewRefusingStore {
    init(seed: (ModelContext) throws -> Void) throws {
        try self.init(refusing: "ZDAYREVIEW", seed: seed)
    }

    func acceptReviews() throws { try acceptInserts() }
}

/// A writable file-backed store that a test makes fail and then work again,
/// with no seam in production code: the test changes the SQLite file under
/// SwiftData. For a save that fails and then succeeds on a retry, call
/// `refuseSaves()` before the first and `acceptSaves()` before the second.
/// Works until told otherwise. Opened by `AppStore`, so a retry meets what it
/// meets in the app (`SaveRetryGuard`). Call `remove()` at the end of each test.
struct FaultyStore {
    let container: ModelContainer
    let context: ModelContext
    private let store: AppStore
    private let directory: URL
    private var url: URL { directory.appendingPathComponent("test.store") }

    /// `seed` is saved before the store opens.
    init(seed: (ModelContext) throws -> Void = { _ in }) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FaultyStore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("test.store")
        try ReadOnlyStore.seedStore(at: url, seed)
        store = AppStore(storeURL: url) {
            try ModelContainer(for: AppSchema.schema, configurations: ModelConfiguration(url: url))
        }
        container = try #require(store.container)
        context = container.mainContext
    }

    /// Every save that writes a model throws until `acceptSaves()`, and
    /// leaves its changes pending in the context, as a full disk does.
    func refuseSaves() throws {
        for trigger in Self.triggers {
            // Overflows, as in `InsertRefusingStore`.
            try InsertRefusingStore.execute("""
                CREATE TRIGGER \(trigger.name) BEFORE \(trigger.event) ON \(trigger.table) \
                BEGIN SELECT abs(-9223372036854775807 - 1); END
                """, at: url)
        }
    }

    func acceptSaves() throws {
        for trigger in Self.triggers { try InsertRefusingStore.execute("DROP TRIGGER \(trigger.name)", at: url) }
    }

    /// One per kind of write to each model's table, by Core Data's names.
    private static var triggers: [(name: String, event: String, table: String)] {
        AppSchema.schema.entities.flatMap { entity in
            ["INSERT", "UPDATE", "DELETE"].map { event in
                ("refuse_\(event)_\(entity.name)", event, "Z\(entity.name.uppercased())")
            }
        }
    }

    /// Every fetch of goals throws until `acceptGoalFetches()`: a column each
    /// one reads goes by another name. A goal already read stays readable, so
    /// read what the test needs first.
    func refuseGoalFetches() throws {
        try InsertRefusingStore.execute("ALTER TABLE ZGOAL RENAME COLUMN ZCONTINUESID TO ZHIDDEN", at: url)
    }

    func acceptGoalFetches() throws {
        try InsertRefusingStore.execute("ALTER TABLE ZGOAL RENAME COLUMN ZHIDDEN TO ZCONTINUESID", at: url)
    }

    /// As `refuseGoalFetches()`, for tasks and their blocks, for good.
    func refuseTaskFetches() throws {
        try InsertRefusingStore.execute("ALTER TABLE ZTODO RENAME COLUMN ZNOTES TO ZHIDDEN", at: url)
        try InsertRefusingStore.execute("ALTER TABLE ZBLOCK RENAME COLUMN ZCOPYID TO ZHIDDEN", at: url)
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
        Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: store.today).map(\.title)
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
            store.todo("C", sortIndex: 2, createdAt: store.instant(-1)),
            store.todo("B", sortIndex: 1, createdAt: store.instant(0)),
            store.todo("D", sortIndex: 2, createdAt: store.instant(0)),
            store.todo("A", sortIndex: 1, createdAt: store.instant(-2)),
        ]
        #expect(Todo.backlog(from: todos, today: store.today).map(\.title) == ["A", "B", "C", "D"])
    }

    @Test func equalIndexAndCreationAreOrderedById() {
        let todos = ["A", "B", "C"].map { store.todo($0, sortIndex: 1, createdAt: store.now) }
        let byID = todos.sorted { $0.id.uuidString < $1.id.uuidString }.map(\.title)
        #expect(Todo.backlog(from: todos, today: store.today).map(\.title) == byID)
        #expect(Todo.backlog(from: todos.reversed(), today: store.today).map(\.title) == byID)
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

    func unreviewed(includingToday: Bool = false) throws -> [CalendarDay] {
        DayReview.unreviewedDays(
            blocks: try store.fetch(), reviews: try store.fetch(),
            today: store.today, includingToday: includingToday
        )
    }

    @Test func pastDayWithBlocksAndNoReviewIsListed() throws {
        store.block(store.todo(), day: -1, outcome: .done)
        #expect(try unreviewed() == [store.day(-1)])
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
        #expect(try unreviewed() == [store.day(-1)])
    }

    @Test func reviewedDayWithADoneBlockWithoutActualTimeIsListed() throws {
        store.block(store.todo(), day: -1, outcome: .done)
        store.review(day: -1)
        #expect(try unreviewed() == [store.day(-1)])
    }

    @Test func todayIsListedOnlyDuringTheEveningSession() throws {
        store.block(store.todo(), day: 0)
        #expect(try unreviewed(includingToday: false).isEmpty)
        #expect(try unreviewed(includingToday: true) == [store.day(0)])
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
        #expect(try unreviewed() == [store.day(-2)])
    }

    @Test func daysAreSortedOldestFirst() throws {
        let todo = store.todo()
        for offset in [-1, -3, -2] { store.block(todo, day: offset) }
        #expect(try unreviewed() == [store.day(-3), store.day(-2), store.day(-1)])
    }

    @Test func blocksWithoutTodoAreIgnored() throws {
        store.block(store.todo(), day: -1).todo = nil
        #expect(try unreviewed().isEmpty)
    }
}
