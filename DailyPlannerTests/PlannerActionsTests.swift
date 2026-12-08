import Foundation
import SwiftData
import Testing

/// The action layer Siri, Shortcuts and the MCP server share
/// (`PlannerActions`): its write gate, save policy, lookup and orders.
@Suite("Planner actions")
struct PlannerActionsTests {
    /// Stand-in for the system clock, moved by each test.
    final class FakeNow {
        var date: Date
        init(_ date: Date) { self.date = date }
    }

    /// Counts the context's saves.
    final class SaveCounter {
        private(set) var count = 0
        nonisolated(unsafe) private var observer: NSObjectProtocol?

        init(_ context: ModelContext) {
            observer = NotificationCenter.default.addObserver(
                forName: ModelContext.didSave, object: context, queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.count += 1 }
            }
        }

        deinit { observer.map(NotificationCenter.default.removeObserver) }
    }

    let store: Store
    let fakeNow: FakeNow
    let clock: DayClock

    init() throws {
        store = try Store()
        fakeNow = FakeNow(store.now)
        clock = DayClock(now: { [fakeNow] in fakeNow.date }, notificationCenter: NotificationCenter())
    }

    func actions(
        isImportHolding: @escaping () -> Bool = { false },
        sleep: @escaping (Duration) async throws -> Void = { _ in }
    ) -> PlannerActions {
        PlannerActions(context: store.context, clock: clock, isImportHolding: isImportHolding, sleep: sleep)
    }

    // MARK: Add Task

    @Test func addTaskTrimsTheTitleAndSavesItsNotesInTheSameSave() async throws {
        let saves = SaveCounter(store.context)
        let task = try await actions().addTask(
            title: "  Call the bank \n", estimateMinutes: 30, notes: "  Ask about the fee\n"
        )
        #expect(task.title == "Call the bank")
        #expect(task.estimateMinutes == 30)
        #expect(task.notes == "Ask about the fee")
        #expect(task.status == .backlog)
        #expect(saves.count == 1)
        #expect(!store.context.hasChanges)
        let stored = try store.fetch(Todo.openDescriptor)
        #expect(stored.map(\.id) == [task.id])
        #expect(stored.map(\.notes) == ["Ask about the fee"])
    }

    @Test(arguments: ["", "   ", " \t\n "])
    func addTaskRefusesABlankTitleAndAddsNothing(title: String) async throws {
        await #expect(throws: PlannerError.blankTitle) {
            try await actions().addTask(title: title, estimateMinutes: nil, notes: "Notes")
        }
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
        #expect(!store.context.hasChanges)
    }

    // MARK: Write gate

    /// A point on both clocks the import watch reads, moved by the fake sleep.
    final class FakeMoment {
        var moment: LaunchImport.Moment
        /// Every sleep so far, in order.
        var slept: [Duration] = []
        init(_ moment: LaunchImport.Moment) { self.moment = moment }

        func advance(by duration: Duration) {
            slept.append(duration)
            let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
            moment = LaunchImport.Moment(
                date: moment.date.addingTimeInterval(seconds), instant: moment.instant + duration
            )
        }

        var totalSlept: Duration { slept.reduce(.zero, +) }
    }

    /// A real watch in a build that syncs, armed at the fake moment's start
    /// and still checking for an account, so it holds.
    func armedWatch(_ fake: FakeMoment) -> LaunchImportWatch {
        let watch = LaunchImportWatch(syncs: true, center: NotificationCenter(), now: { fake.moment })
        watch.arm(at: fake.moment)
        return watch
    }

    @Test func aWriteWaitsWhileTheImportWatchHoldsAndGoesAheadWhenAnImportEnds() async throws {
        let fake = FakeMoment(LaunchImport.Moment(date: store.now, instant: .now))
        let launch = fake.moment
        let watch = armedWatch(fake)
        var titlesWhileWaiting: [[String]] = []
        let actions = actions(isImportHolding: { watch.isHolding }, sleep: { [store] duration in
            titlesWhileWaiting.append(try store.fetch(Todo.openDescriptor).map(\.title))
            fake.advance(by: duration)
            if fake.slept.count == 2 { watch.importEnded(startedAt: launch.date, endedAt: fake.moment.date) }
        })

        _ = try await actions.addTask(title: "Call the bank", estimateMinutes: nil, notes: nil)

        #expect(titlesWhileWaiting == [[], []])
        #expect(try store.fetch(Todo.openDescriptor).map(\.title) == ["Call the bank"])
    }

    @Test func aWriteGoesAheadWhenTheHoldTimesOut() async throws {
        let fake = FakeMoment(LaunchImport.Moment(date: store.now, instant: .now))
        let watch = armedWatch(fake)
        let actions = actions(isImportHolding: { watch.isHolding }, sleep: { fake.advance(by: $0) })

        _ = try await actions.addTask(title: "Call the bank", estimateMinutes: nil, notes: nil)

        #expect(try store.fetch(Todo.openDescriptor).map(\.title) == ["Call the bank"])
        #expect(fake.totalSlept >= LaunchImport.cap)
        #expect(fake.totalSlept <= LaunchImport.cap + .seconds(1))
    }

    /// A hold that never lets go, its cap's own wake missed: the write stops
    /// waiting on its own.
    @Test func aWriteStopsWaitingOnAHoldThatNeverEnds() async throws {
        let fake = FakeMoment(LaunchImport.Moment(date: store.now, instant: .now))
        // Slept but never moved: the hold can't see time pass.
        let actions = actions(isImportHolding: { true }, sleep: { fake.slept.append($0) })

        _ = try await actions.addTask(title: "Call the bank", estimateMinutes: nil, notes: nil)

        #expect(try store.fetch(Todo.openDescriptor).map(\.title) == ["Call the bank"])
        #expect(fake.totalSlept >= LaunchImport.cap)
        #expect(fake.totalSlept <= LaunchImport.cap + .seconds(1))
    }

    /// Siri or a shortcut giving up during the wait writes nothing.
    @Test func aWriteCancelledWhileWaitingWritesNothing() async throws {
        let actions = actions(isImportHolding: { true }, sleep: { _ in throw CancellationError() })

        await #expect(throws: CancellationError.self) {
            try await actions.addTask(title: "Call the bank", estimateMinutes: nil, notes: nil)
        }
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
    }

    // MARK: Get Backlog

    @Test func getBacklogListsMarkedTasksFirstThenBacklogOrderWithoutPlannedOrClosedTasks() throws {
        store.todo("Inbox", sortIndex: 0)
        store.todo("Marked for the day after", sortIndex: 1).preferredDay = store.day(2)
        store.todo("Marked for tomorrow", sortIndex: 2).preferredDay = store.day(1)
        store.block(store.todo("Planned today", sortIndex: 3), day: 0)
        store.todo("Done", sortIndex: 4).completedAt = store.now
        store.todo("Dropped", sortIndex: 5).cancelledAt = store.now
        store.todo("Someday", sortIndex: 6)
        try store.context.save()

        let backlog = try actions().backlog(limit: nil).tasks

        #expect(backlog.map(\.title) == ["Marked for tomorrow", "Marked for the day after", "Inbox", "Someday"])
        #expect(backlog.map(\.markedFor) == [store.day(1), store.day(2), nil, nil])
        #expect(backlog.allSatisfy { $0.status == .backlog })
        #expect(try actions().backlog(limit: 3).tasks.map(\.title) == ["Marked for tomorrow", "Marked for the day after", "Inbox"])
        #expect(try actions().backlog(limit: 0).tasks.isEmpty)
    }

    /// No notification when the day turns in the background: the read asks
    /// the clock itself.
    @Test func getBacklogReadsTheDateAfresh() throws {
        store.block(store.todo("Missed"), day: 0)
        try store.context.save()
        #expect(try actions().backlog(limit: nil).tasks.isEmpty)

        fakeNow.date = store.instant(1)

        #expect(try actions().backlog(limit: nil).tasks.map(\.title) == ["Missed"])
    }

    /// The limit trims the list, not the count Siri says.
    @Test func getBacklogCountsTheWholeBacklogWhenALimitTrimsIt() throws {
        for index in 0..<7 { store.todo("Task \(index)", sortIndex: Double(index)) }
        store.block(store.todo("Planned today", sortIndex: 7), day: 0)
        try store.context.save()

        let page = try actions().backlog(limit: 3)

        #expect(page.tasks.map(\.title) == ["Task 0", "Task 1", "Task 2"])
        #expect(page.total == 7)
        let summary = String(localized: page.spokenSummary)
        #expect(summary.hasPrefix("7 tasks in your backlog, starting with Task 0"))
        #expect(summary.contains("Task 2"))
        #expect(String(localized: try actions().backlog(limit: 0).spokenSummary) == "7 tasks in your backlog.")
    }

    @Test func getBacklogSaysTheWholeBacklogWhenItFits() throws {
        #expect(String(localized: try actions().backlog(limit: nil).spokenSummary) == "Your backlog is empty.")

        store.todo("Inbox", sortIndex: 0)
        try store.context.save()
        #expect(String(localized: try actions().backlog(limit: nil).spokenSummary) == "1 task in your backlog: Inbox.")

        store.todo("Someday", sortIndex: 1)
        try store.context.save()
        let both = String(localized: try actions().backlog(limit: nil).spokenSummary)
        #expect(both.hasPrefix("2 tasks in your backlog: Inbox"))
        #expect(both.hasSuffix("Someday."))
    }

    // MARK: Lookup

    /// A task restored by undo under its old id while another device still
    /// has the original: the earliest copy is the task.
    @Test func aDuplicatedIdResolvesToTheEarliestCopy() throws {
        let original = store.todo("Original", sortIndex: 0, createdAt: store.instant(-2))
        store.todo("Restored copy", sortIndex: 1, createdAt: store.instant(-1)).id = original.id
        let other = store.todo("Other", sortIndex: 2)
        try store.context.save()

        let found = try actions().tasks(ids: [other.id, original.id, UUID()])

        #expect(found.map(\.title) == ["Other", "Original"])
        #expect(try actions().backlog(limit: nil).tasks.map(\.title) == ["Original", "Other"])
    }

    /// The earliest copy is the task even when it was done before the undo
    /// restored an open copy: every query then sees the done task, none of
    /// them the open copy. The copy is inserted first, so keeping whichever
    /// copy comes first fails.
    @Test func aDuplicatedIdWhoseEarliestCopyIsClosedIsClosedEverywhere() throws {
        let copy = store.todo("Restored copy", sortIndex: 0, createdAt: store.instant(-1))
        let original = store.todo("Original", sortIndex: 1, createdAt: store.instant(-2))
        original.completedAt = store.now
        copy.id = original.id
        try store.context.save()

        let found = try actions().tasks(ids: [original.id])
        #expect(found.map(\.title) == ["Original"])
        #expect(found.map(\.status) == [.done])
        #expect(try actions().backlog(limit: nil).tasks.isEmpty)
        #expect(try actions().backlog(limit: nil).total == 0)
        #expect(try actions().suggestedTasks().isEmpty)
        #expect(try actions().tasks(matching: "copy").isEmpty)
    }

    @Test func aDeletedTaskIsNotReturned() throws {
        let deleted = store.todo("Deleted")
        try store.context.save()
        store.context.delete(deleted)
        try store.context.save()

        #expect(try actions().tasks(ids: [deleted.id]).isEmpty)
    }

    /// The earliest copy deleted, here before the save: the other is the task.
    @Test func aDeletedCopyOfADuplicateIsSkipped() throws {
        let original = store.todo("Original", createdAt: store.instant(-2))
        store.todo("Restored copy", createdAt: store.instant(-1)).id = original.id
        try store.context.save()
        store.context.delete(original)

        #expect(try actions().tasks(ids: [original.id]).map(\.title) == ["Restored copy"])
        #expect(try actions().backlog(limit: nil).tasks.map(\.title) == ["Restored copy"])
    }

    @Test func tasksMatchingFindOpenTasksByPartOfTheTitleInAnyCase() throws {
        store.todo("Buy milk", sortIndex: 0)
        store.block(store.todo("Bank transfer", sortIndex: 1), day: 0)
        store.todo("Call the bank", sortIndex: 2)
        store.todo("Bank statement", sortIndex: 3).completedAt = store.now
        try store.context.save()

        let found = try actions().tasks(matching: "BANK")

        // The backlog first, as suggested, then the planned ones.
        #expect(found.map(\.title) == ["Call the bank", "Bank transfer"])
        #expect(found.map(\.status) == [.backlog, .planned])
    }

    @Test func suggestedTasksAreTheBacklogInItsOrder() throws {
        store.todo("Inbox", sortIndex: 0)
        store.todo("Marked", sortIndex: 1).preferredDay = store.day(1)
        store.block(store.todo("Planned", sortIndex: 2), day: 0)
        try store.context.save()

        #expect(try actions().suggestedTasks().map(\.title) == ["Marked", "Inbox"])
    }
}

/// An Add Task whose save throws, on a real read-only store.
@Suite("Planner actions, save fails")
struct FailedPlannerActionsTests {
    @Test func aFailedAddTaskThrowsNotSavedAndTheBacklogLeavesItOut() async throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Seed", backlogSortIndex: 0)) }
        defer { store.remove() }
        let actions = PlannerActions(
            context: store.context, clock: DayClock(notificationCenter: NotificationCenter()),
            isImportHolding: { false }
        )

        await #expect(throws: PlannerError.notSaved) {
            try await actions.addTask(title: "New", estimateMinutes: 30, notes: "Notes")
        }
        // The first fetch after a failed save still returns the insert
        // (`FailedCaptureTests`): the read leaves it out anyway.
        let titles = try actions.backlog(limit: nil).tasks.map(\.title)
        #expect(titles == ["Seed"])
    }
}
