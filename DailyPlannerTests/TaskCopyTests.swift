import Foundation
import SwiftData
import Testing

/// Copies of one task (Undo restores a deleted one under its old id while
/// another device still has the original), with blocks on either: Complete
/// Task, Plan Task and what Siri suggests go by one rule for whose block it
/// is (`PlannerActions.taskBlocks(_:)`).
@Suite("Task copies")
struct TaskCopyTests {
    let store: Store
    /// The copy lookups keep, the first created, and the other.
    let kept: Todo
    let other: Todo

    init() throws {
        store = try Store()
        kept = store.todo("Write report", sortIndex: 0, createdAt: store.instant(-2))
        other = store.todo("Write report", sortIndex: 1, createdAt: store.instant(-1))
        other.id = kept.id
    }

    func actions(_ store: Store) -> PlannerActions {
        PlannerActions(
            context: store.context,
            clock: DayClock(now: { store.now }, dayStartHour: { 6 }, notificationCenter: NotificationCenter()),
            isImportHolding: { false }, settings: { PlannerActionsTests.settings }
        )
    }

    /// The n-th `copyID`, in the order `SyncRepair` sorts them.
    func copyID(_ index: Int) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-00000000000\(index)")!
    }

    /// Copies of one block: the one the repair keeps on the other copy of
    /// the task, the one it deletes on the task lookups keep.
    func splitBlock(day: Int = 0) -> (kept: Block, deleted: Block) {
        let first = store.block(other, day: day)
        first.copyID = copyID(1)
        let second = store.block(kept, day: day)
        second.copyID = copyID(2)
        second.id = first.id
        return (first, second)
    }

    // Value: protects=a task whose only block today hangs on its other copy is suggested as planned, refused by Plan Task for that day, and ticked on the Timeline by Complete Task, which completes the task itself; fails_when=one of them reads only the kept copy's own blocks, so Complete says "Completed" and leaves the block open for the review (#192); why_new=no test gives a task two copies and a block; seam=none; no_claim=what the app's own lists show of two copies
    @Test func aBlockOnTheOtherCopyIsTheTasks() async throws {
        store.todo("Inbox", sortIndex: -1)
        let block = store.block(other, day: 0)
        try store.context.save()
        let actions = actions(store)

        let suggested = try actions.suggestedTasks()
        #expect(suggested.map(\.title) == ["Write report", "Inbox"])
        #expect(suggested.map(\.status) == [.planned, .backlog])
        #expect(try actions.backlog(limit: nil).tasks.map(\.title) == ["Inbox"])
        await #expect(throws: PlannerError.alreadyPlanned("Write report", on: store.day(0))) {
            try await actions.planTask(id: kept.id, on: store.day(1), startMinute: nil, minutes: 30)
        }
        let completed = try await actions.completeTask(id: kept.id)

        #expect(completed.tickedOn == store.day(0))
        #expect(completed.task.status == .done)
        #expect(block.outcome == .done)
        #expect(kept.completedAt == store.now)
        #expect(!store.context.hasChanges)
        #expect(try actions.suggestedTasks().map(\.title) == ["Inbox"])
    }

    // Value: protects=ticking a block whose kept copy hangs on the other copy of the task completes the task lookups keep, before the repair and after it; fails_when=only the copy the block hangs on is completed, so Siri says "Ticked off" and the task stays open (#192); why_new=aBlockOnTheOtherCopyIsTheTasks has one copy of the block; seam=none; no_claim=none
    @Test func tickingABlockOnTheOtherCopyCompletesTheTask() async throws {
        let blocks = splitBlock()
        try store.context.save()
        let actions = actions(store)

        let completed = try await actions.completeTask(id: kept.id)

        #expect(completed.tickedOn == store.day(0))
        #expect(completed.task.status == .done)
        #expect(blocks.kept.outcome == .done)
        #expect(kept.completedAt == store.now)
        #expect(try actions.tasks(ids: [kept.id]).map(\.status) == [.done])
        #expect(try SyncRepair.run(in: store.context).merged == 1)
        #expect(try actions.tasks(ids: [kept.id]).map(\.status) == [.done])
        #expect(try store.fetch(FetchDescriptor<Block>()).map(\.outcome) == [.done])
    }

    // Value: protects=a task whose block today was sent back on the copy the repair keeps, and is still open on the other, is suggested from the backlog; fails_when=the planned groups go by merged blocks and the backlog by each task's own, so it's in neither (#192); why_new=the tests above have open copies only; seam=none; no_claim=none
    @Test func aTaskWhoseBlockWasSentBackOnOneCopyIsStillSuggested() throws {
        let blocks = splitBlock()
        blocks.kept.outcome = .backlog
        try store.context.save()

        let suggested = try actions(store).suggestedTasks()

        #expect(suggested.map(\.title) == ["Write report"])
        #expect(suggested.map(\.status) == [.backlog])
        #expect(try actions(store).backlog(limit: nil).tasks.map(\.title) == ["Write report"])
    }

    // Value: protects=a task suggested from the backlog can be planned and completed at once, though a copy of its block is still open on it, whether the repair will merge that copy or never does (one `copyID`), and the repair changes nothing after; fails_when=Todo.plan and Todo.complete read the open copy and refuse with "couldn't plan the task" (#192); why_new=aTaskWhoseBlockWasSentBackOnOneCopyIsStillSuggested checks the reads only; seam=none; no_claim=none
    @Test(arguments: [false, true], [false, true])
    func aTaskSuggestedFromTheBacklogCanBePlannedAndCompleted(planned: Bool, sharing: Bool) async throws {
        let blocks = splitBlock()
        blocks.kept.outcome = .backlog
        if sharing { blocks.deleted.copyID = blocks.kept.copyID }
        try store.context.save()
        let actions = actions(store)

        if planned {
            let item = try await actions.planTask(id: kept.id, on: store.day(1), startMinute: nil, minutes: 30)
            #expect(item.day == store.day(1))
        } else {
            #expect(try await actions.completeTask(id: kept.id).tickedOn == nil)
        }

        #expect(!store.context.hasChanges)
        let status = planned ? TaskStatus.planned : .done
        #expect(try actions.tasks(ids: [kept.id]).map(\.status) == [status])
        #expect(try SyncRepair.run(in: store.context).merged == (sharing ? 0 : 1))
        #expect(try actions.tasks(ids: [kept.id]).map(\.status) == [status])
        #expect((kept.blocks ?? []).filter(\.isOpen).map(\.day) == (planned ? [store.day(1)] : []))
    }

    // Value: protects=Complete Task on a task whose block today is one the repair will keep on a copy of the task that hasn't arrived says it couldn't, and changes nothing; fails_when=the guard after Todo.complete goes, so Siri says "Completed" of a task still open, or the merged values stay on the copy; why_new=no test reaches notCompleted (#193); seam=none; no_claim=that CloudKit delivers a block before its task
    /// Sync brought the block's kept copy before the task it hangs on, so the
    /// block isn't any task's yet, while its other copy holds this one.
    @Test func aTaskHeldByABlockWhoseOwnTaskHasntArrivedIsntCompleted() async throws {
        let blocks = splitBlock()
        blocks.kept.startMinute = 10 * 60
        blocks.deleted.startMinute = 9 * 60
        blocks.kept.todo = nil
        try store.context.save()

        await #expect(throws: PlannerError.notCompleted) { try await actions(store).completeTask(id: kept.id) }

        #expect(kept.isOpen)
        #expect(blocks.deleted.isOpen && blocks.deleted.startMinute == 9 * 60)
        #expect(blocks.kept.isOpen && blocks.kept.startMinute == 10 * 60)
    }

    // Value: protects=a Plan Task whose save fails leaves the task's block copies as they were; fails_when=the merged values it wrote ahead of the plan stay pending, so the repair waits for the next save; why_new=aFailedPlanTaskThrowsNotSavedAndLeavesTheTaskInTheBacklog has no blocks; seam=none (read-only store); no_claim=real disk-full or CloudKit errors
    @Test func aFailedPlanTaskLeavesTheBlockCopiesAsTheyWere() async throws {
        let copyIDs = [copyID(1), copyID(2)]
        let clock = DayClock(notificationCenter: NotificationCenter())
        let today = clock.today
        let store = try ReadOnlyStore { context in
            let todo = Todo(title: "Seed", backlogSortIndex: 0)
            context.insert(todo)
            let id = UUID()
            for copyID in copyIDs {
                let copy = Block(todo: todo, day: today, startMinute: nil, plannedMinutes: 30)
                context.insert(copy)
                copy.id = id
                copy.copyID = copyID
                if copyID == copyIDs[0] { copy.outcome = .backlog }
            }
        }
        defer { store.remove() }
        let actions = PlannerActions(context: store.context, clock: clock, isImportHolding: { false })
        let seed = try #require(try store.fetch(FetchDescriptor<Todo>()).first)

        await #expect(throws: PlannerError.notSaved) {
            try await actions.planTask(id: seed.id, on: today, startMinute: nil, minutes: 30)
        }

        let copies = (seed.blocks ?? []).sorted { $0.copyID.uuidString < $1.copyID.uuidString }
        #expect(copies.map(\.copyID) == copyIDs)
        #expect(copies.map(\.outcome) == [.backlog, nil])
    }

    // MARK: Any copies

    /// Fills `store` with a task in one to three copies and up to two blocks
    /// in one to three copies each, all from `seed`. Returns the task's id.
    func fill(_ store: Store, seed: UInt64) throws -> UUID {
        var numbers = BlockCopyReadsTests.Numbers(state: seed)
        func pick<T>(_ values: [T]) -> T { values.randomElement(using: &numbers)! }
        func uuid() -> UUID { UUID(derivedFrom: "\(numbers.next())") }
        let id = uuid()
        let tasks = (0..<pick([1, 2, 2, 3])).map { index in
            let todo = store.todo("Task", sortIndex: Double(index), createdAt: store.instant(-index - 1))
            todo.id = id
            switch pick([0, 0, 0, 0, 0, 1, 2]) {
            case 1: todo.completedAt = store.instant(-1)
            case 2: todo.cancelledAt = store.instant(-1)
            default: break
            }
            return todo
        }
        for _ in 0..<pick([1, 1, 2]) {
            let blockID = uuid()
            let shared = uuid()
            let sharing = pick([false, false, true])
            for _ in 0..<pick([1, 2, 2, 3]) {
                let outcomes: [Block.Outcome?] = [nil, nil, nil, .moved, .backlog, .dropped]
                let block = store.block(
                    pick(tasks), day: pick([-1, 0, 0, 1, 2]), startMinute: pick([nil, 14 * 60]), outcome: pick(outcomes)
                )
                block.id = blockID
                block.copyID = sharing ? shared : uuid()
            }
        }
        try store.context.save()
        return id
    }

    // Value: protects=for any copies of a task and its blocks, the suggestions, Complete Task and Plan Task agree on whether the task is planned, and say after the repair what they said before; fails_when=one of them goes by another rule for whose a block is, or by a block's stored values (#192, #185); why_new=the tests above have one shape each; seam=none; no_claim=which copy of a task should win
    @Test(arguments: 0..<60)
    func anyCopiesOfATaskReadAndActAlike(seed: UInt64) async throws {
        let today = store.day(0), later = store.day(4)
        let (reading, completing, planning) = (try Store(), try Store(), try Store())
        let id = try fill(reading, seed: seed)
        _ = try fill(completing, seed: seed)
        _ = try fill(planning, seed: seed)
        let task = try #require(try actions(reading).tasks(ids: [id]).first)
        let suggested = try actions(reading).suggestedTasks()
        let isOpenToday = try actions(reading).dayPlan(on: today).items.contains { $0.outcome == .open }

        #expect(suggested == (task.status == .planned || task.status == .backlog ? [task] : []))
        #expect(try actions(reading).backlog(limit: nil).tasks == (task.status == .backlog ? [task] : []))
        var completed: CompletedTask?
        var refusal: PlannerError?
        do { completed = try await actions(completing).completeTask(id: id) } catch { refusal = error as? PlannerError }
        var plan: PlanItemInfo?
        var planRefusal: PlannerError?
        do {
            plan = try await actions(planning).planTask(id: id, on: later, startMinute: nil, minutes: 30)
        } catch { planRefusal = error as? PlannerError }
        switch task.status {
        case .backlog:
            #expect(completed?.task.status == .done && completed?.tickedOn == nil)
            #expect(plan?.day == later)
        case .planned:
            if isOpenToday {
                #expect(completed?.task.status == .done && completed?.tickedOn == today)
                #expect(planRefusal == .alreadyPlanned("Task", on: today))
            } else {
                guard case .plannedLater(_, let day) = refusal else {
                    Issue.record("Expected a refusal naming the later day, got \(String(describing: refusal))")
                    return
                }
                #expect(planRefusal == .alreadyPlanned("Task", on: day))
            }
        case .done, .cancelled:
            #expect(refusal == .taskClosed("Task", done: task.status == .done))
            #expect(planRefusal == refusal)
        }

        for store in [reading, completing, planning] {
            let before = try actions(store).tasks(ids: [id])
            try SyncRepair.run(in: store.context)
            #expect(try actions(store).tasks(ids: [id]) == before)
        }
        #expect(try actions(reading).suggestedTasks() == suggested)
    }
}

/// Each write is saved by the time its answer is put together. When the
/// task and its blocks can't be read again then, an error would say the write failed, and
/// the retry would add the task a second time.
@MainActor
@Suite("The answer to a saved write, when the task can't be read again")
struct SavedWriteAnswerTests {
    let store: FaultyStore
    let actions: PlannerActions

    init() throws {
        let store = try FaultyStore {
            let todo = Todo(title: "Write docs", estimateMinutes: 30, backlogSortIndex: 0)
            $0.insert(todo)
            // Missed, so the task is back in the backlog with a block to read.
            $0.insert(Block(todo: todo, day: CalendarDay(.now).adding(days: -2), startMinute: 540, plannedMinutes: 30))
            $0.insert(Goal(title: "Ship v1", horizon: .project, periodStart: nil))
        }
        self.store = store
        actions = PlannerActions(
            context: store.context, clock: DayClock(notificationCenter: NotificationCenter()), isImportHolding: { false }
        )
    }

    /// Runs `write` with every fetch of tasks and blocks failing once it has
    /// saved, and checks that they do.
    func answer<T>(_ write: () async throws -> T) async throws -> T {
        let observer = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: store.context, queue: nil
        ) { [store] _ in
            MainActor.assumeIsolated { #expect(throws: Never.self) { try store.refuseTaskFetches() } }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        let answer = try await write()
        #expect(throws: (any Error).self) { try store.fetch(FetchDescriptor<Todo>()) }
        #expect(throws: (any Error).self) { try store.fetch(FetchDescriptor<Block>()) }
        return answer
    }

    @Test func addTask() async throws {
        defer { store.remove() }
        let added = try await answer { try await actions.addTask(title: "New", estimateMinutes: nil, notes: nil) }
        #expect(added.title == "New")
        #expect(added.status == .backlog)
    }

    @Test func completeTask() async throws {
        defer { store.remove() }
        let id = try #require(try store.fetch(FetchDescriptor<Todo>()).first?.id)
        let completed = try await answer { try await actions.completeTask(id: id) }
        #expect(completed.task.status == .done)
    }

    @Test func setTaskGoal() async throws {
        defer { store.remove() }
        let id = try #require(try store.fetch(FetchDescriptor<Todo>()).first?.id)
        let goalID = try #require(try store.fetch(FetchDescriptor<Goal>()).first?.id)
        let task = try await answer { try await actions.setTaskGoal(taskID: id, goalID: goalID) }
        #expect(task.goal?.id == goalID)
        #expect(task.status == .backlog)
    }

    @Test func planTask() async throws {
        defer { store.remove() }
        let id = try #require(try store.fetch(FetchDescriptor<Todo>()).first?.id)
        let tomorrow = CalendarDay(.now).next
        let item = try await answer {
            try await actions.planTask(id: id, on: tomorrow, startMinute: nil, minutes: nil)
        }
        #expect(item.day == tomorrow)
        #expect(item.minutes == 30)
        #expect(item.task.status == .planned)
    }
}
