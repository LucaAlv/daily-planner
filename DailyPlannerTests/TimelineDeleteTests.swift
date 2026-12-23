import Foundation
import SwiftData
import Testing

/// Delete Task on the Timeline, which reaches planned tasks; the Backlog's
/// own Delete refuses them (`BacklogCompleteDeleteTests`). `Store.now` is
/// noon.
@Suite("Timeline delete")
struct TimelineDeleteTests {
    let store: Store

    init() throws { store = try Store() }

    var today: CalendarDay { store.today }

    /// Nothing happened yet, so nothing is left for a review to count.
    @Test func deleteRemovesATaskThatHasNotStartedWithItsBlocks() throws {
        let todo = store.todo("Typo")
        todo.addChecklistItem(title: "Step", in: store.context)
        store.block(todo, day: 0, startMinute: 15 * 60)
        store.block(todo, day: 0, startMinute: nil)
        store.block(todo, day: 1, startMinute: 9 * 60)
        let kept = store.block(store.todo("Kept"), day: 0, startMinute: 16 * 60)
        try store.context.save()

        let deletion = try todo.delete(includingPlanned: true, today: today, now: store.now, in: store.context)

        #expect(deletion == .deleted)
        #expect(try store.fetch(FetchDescriptor<Todo>()).map(\.title) == ["Kept"])
        #expect(try store.fetch(FetchDescriptor<Block>()).map(\.id) == [kept.id])
        #expect(try store.fetch(FetchDescriptor<ChecklistItem>()).isEmpty)
        #expect(!store.context.hasChanges)
    }

    /// A session that started or was missed stays for its day's review,
    /// closed as Drop closes it. The task's later blocks never happened, so
    /// they go, and their days' reviews don't count them.
    /// At noon: missed at 9:00, under way since 11:45, and yesterday's.
    @Test(arguments: ["missed", "under way", "yesterday"])
    func deleteCancelsATaskWithAStartedOrMissedBlock(session: String) throws {
        let day = session == "yesterday" ? -1 : 0
        let todo = store.todo()
        let started = store.block(todo, day: day, startMinute: session == "under way" ? 705 : 540)
        store.block(todo, day: 0, startMinute: 15 * 60)
        store.block(todo, day: 1)
        try store.context.save()

        let deletion = try todo.delete(includingPlanned: true, today: today, now: store.now, in: store.context)

        #expect(deletion == .cancelled)
        #expect(todo.cancelledAt == store.now)
        #expect(started.outcome == .dropped)
        let blocks = try store.fetch(FetchDescriptor<Block>())
        #expect(blocks.map(\.id) == [started.id])
        #expect(todo.blocks?.map(\.id) == [started.id])
        #expect(Block.timeline(on: store.day(day), from: blocks).isEmpty)
        #expect(DaySummary(day: store.day(1), from: blocks, draft: ReviewDraft()).plannedCount == 0)
        #expect(!store.context.hasChanges)
    }

    /// At 00:30 the Timeline still shows the evening's day, so what's ahead
    /// on it hasn't started: a block at 1:00, or an anytime one. One since
    /// 0:15 has, whether it's in that day's night or on the new date.
    @Test(arguments: [
        (0, 25 * 60, .deleted), (0, nil, .deleted), (0, 24 * 60 + 15, .cancelled), (1, 15, .cancelled),
    ] as [(Int, Int?, Todo.Deletion)])
    func deleteInTheNightGoesByTheTimelinesDay(day: Int, startMinute: Int?, expected: Todo.Deletion) throws {
        let todo = store.todo()
        store.block(todo, day: day, startMinute: startMinute)
        try store.context.save()
        let night = TimelineGeometry.instant(minute: 24 * 60 + 30, on: today)

        #expect(try todo.delete(includingPlanned: true, today: today, now: night, in: store.context) == expected)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty == (expected == .deleted))
    }

    /// A done task is a record of the day: unticking it comes first.
    @Test func deleteRefusesADoneTask() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0)
        block.markDone(at: store.now)

        let deletion = try todo.delete(includingPlanned: true, today: today, now: store.now, in: store.context)

        #expect(deletion == .refused)
        #expect(todo.cancelledAt == nil)
        #expect(block.outcome == .done)
    }

    // MARK: The block's menu

    /// Open blocks of open tasks, started or not; never a done block, or a
    /// leftover, whose task is a record already.
    @Test func theMenuOffersDeleteTaskOnAnOpenTask() {
        let deletion = BlockRemoval.deletingTask { _ in .saved }
        #expect(deletion.title == "Delete Task")
        #expect(deletion.allows(store.block(store.todo(), day: 0, startMinute: 15 * 60)))
        #expect(deletion.allows(store.block(store.todo(), day: 0, startMinute: 9 * 60)))
        #expect(deletion.allows(store.block(store.todo(), day: 0, startMinute: nil)))

        let done = store.block(store.todo(), day: 0)
        done.markDone(at: store.now)
        #expect(!deletion.allows(done))
        let finished = store.todo()
        finished.completedAt = store.now
        #expect(!deletion.allows(store.block(finished, day: 1)))
    }

    /// The title is read before the task is gone.
    @Test func theMenuAnnouncesTheDeletedTask() throws {
        let block = store.block(store.todo("Run"), day: 1)
        let deletion = BlockRemoval.deletingTask {
            let deleted = try? $0.todo?.delete(
                includingPlanned: true, today: store.today, now: store.now, in: store.context
            )
            return deleted == .deleted ? .saved : .unchanged
        }
        #expect(deletion.remove(block) == "Run deleted")
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
    }

    // MARK: The detail's question

    /// The detail was opened from one block, so its question says when the
    /// task goes from other days too. A session carried over from yesterday
    /// is closed and stays.
    @Test func theQuestionMentionsOtherPlannedDays() {
        let todo = store.todo()
        store.block(todo, day: -1, outcome: .moved)
        store.block(todo, day: 0, startMinute: 15 * 60)
        store.block(todo, day: 0, startMinute: nil)
        #expect(
            BlockRemoval.deletionMessage(for: todo)
                == "It comes off the timeline, and its notes and checklist go with it."
        )

        store.block(todo, day: 1)
        #expect(
            BlockRemoval.deletionMessage(for: todo)
                == "It comes off the timeline on every day it's planned, and its notes and checklist go with it."
        )
    }

    // MARK: Undo

    @Test func undoPutsATaskThatHasNotStartedBackOnItsDays() throws {
        let goal = Goal(title: "Fly the drone", horizon: .project, periodStart: nil)
        store.context.insert(goal)
        let todo = store.todo("Solder the frame")
        todo.goal = goal
        let timed = store.block(todo, day: 0, startMinute: 15 * 60, plannedMinutes: 45).id
        let anytime = store.block(todo, day: 1, startMinute: nil, plannedMinutes: 20).id
        try store.context.save()

        let undo = try #require(
            try todo.deleteUndoably(includingPlanned: true, today: today, now: store.now, in: store.context)
        )
        #expect(undo.actionName == "Delete")
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)

        try undo.perform(in: store.context)

        let blocks = try store.fetch(FetchDescriptor<Block>())
        #expect(blocks.count == 2)
        let onToday = try #require(Block.timeline(on: today, from: blocks).first)
        #expect(onToday.id == timed)
        #expect(onToday.startMinute == 15 * 60)
        #expect(onToday.plannedMinutes == 45)
        #expect(onToday.todo?.title == "Solder the frame")
        #expect(onToday.todo?.goal === goal)
        let onTomorrow = try #require(Block.anytime(on: store.day(1), from: blocks).first)
        #expect(onTomorrow.id == anytime)
        #expect(onTomorrow.plannedMinutes == 20)
        #expect(!store.context.hasChanges)
    }

    /// The goal went after the Delete: the task comes back without one.
    @Test func undoLeavesOutAGoalDeletedSince() throws {
        let goal = Goal(title: "Fly the drone", horizon: .project, periodStart: nil)
        store.context.insert(goal)
        let todo = store.todo("Solder the frame")
        todo.goal = goal
        store.block(todo, day: 1)
        try store.context.save()
        let undo = try #require(
            try todo.deleteUndoably(includingPlanned: true, today: today, now: store.now, in: store.context)
        )
        store.context.delete(goal)
        try store.context.save()

        try undo.perform(in: store.context)

        let restored = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        #expect(restored.goal == nil)
        #expect(restored.blocks?.count == 1)
    }

    @Test func undoPutsBackTheBlocksOfACancelledTask() throws {
        let todo = store.todo()
        let missed = store.block(todo, day: 0, startMinute: 9 * 60)
        let later = store.block(todo, day: 1, startMinute: 10 * 60, plannedMinutes: 45).id
        try store.context.save()

        let undo = try #require(
            try todo.deleteUndoably(includingPlanned: true, today: today, now: store.now, in: store.context)
        )
        try undo.perform(in: store.context)

        #expect(todo.isOpen)
        #expect(missed.isOpen)
        let blocks = try store.fetch(FetchDescriptor<Block>())
        #expect(blocks.count == 2)
        let onTomorrow = try #require(Block.timeline(on: store.day(1), from: blocks).first)
        #expect(onTomorrow.id == later)
        #expect(onTomorrow.startMinute == 10 * 60)
        #expect(onTomorrow.plannedMinutes == 45)
        #expect(onTomorrow.todo === todo)
        #expect(!store.context.hasChanges)
    }

    /// Its goal was continued after the Delete, which left a cancelled task
    /// behind: open again, the task belongs with the goal that took over.
    @Test func undoMovesACancelledTaskOffAGoalClosedSince() throws {
        let goal = Goal(title: "Fly the drone", horizon: .week, periodStart: today)
        store.context.insert(goal)
        let todo = store.todo("Solder the frame")
        todo.goal = goal
        store.block(todo, day: 0, startMinute: 9 * 60)
        try store.context.save()
        let undo = try #require(
            try todo.deleteUndoably(includingPlanned: true, today: today, now: store.now, in: store.context)
        )
        let closing = try goal.close(.continued, continuingAt: store.day(7), now: store.now, in: store.context)
        guard case .continued(let next) = closing else {
            Issue.record("Expected the goal to continue")
            return
        }

        try undo.perform(in: store.context)

        #expect(todo.isOpen)
        #expect(todo.goal === next)
        #expect(!store.context.hasChanges)
    }

    /// The same for a task that hadn't started, so Delete removed it: it
    /// comes back as a new object, on the goal that took over.
    // Value: protects=undoing a Delete puts the task back on the goal that continued its closed one; fails_when=Snapshot.restore drops its leaveClosedGoal call; why_new=only the cancel undo is tested with a goal closed since, and it calls leaveClosedGoal on its own; seam=none; no_claim=goals closed as achieved, returned or dropped
    @Test func undoMovesADeletedTaskOffAGoalClosedSince() throws {
        let goal = Goal(title: "Fly the drone", horizon: .week, periodStart: today)
        store.context.insert(goal)
        let todo = store.todo("Solder the frame")
        todo.goal = goal
        store.block(todo, day: 1)
        try store.context.save()
        let undo = try #require(
            try todo.deleteUndoably(includingPlanned: true, today: today, now: store.now, in: store.context)
        )
        guard case .delete = undo else {
            Issue.record("Expected a delete undo")
            return
        }
        let closing = try goal.close(.continued, continuingAt: store.day(7), now: store.now, in: store.context)
        guard case .continued(let next) = closing else {
            Issue.record("Expected the goal to continue")
            return
        }

        try undo.perform(in: store.context)

        let restored = try #require(try store.fetch(FetchDescriptor<Todo>()).first { $0.title == "Solder the frame" })
        #expect(restored.isOpen)
        #expect(restored.goal === next)
        #expect(!store.context.hasChanges)
    }

    /// Another device can get a restored block before the original's
    /// deletion. Its sync repair mustn't delete the restored one as a second
    /// copy: once the deletion arrived too, neither would be left.
    @Test(arguments: [false, true])
    func syncRepairKeepsARestoredBlockBesideItsOriginal(wasCancelled: Bool) throws {
        let todo = store.todo()
        if wasCancelled { store.block(todo, day: 0, startMinute: 9 * 60) }
        let planned = store.block(todo, day: 1)
        // The smallest there is: a block with any other would be the one to go.
        planned.copyID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000000"))
        try store.context.save()
        let (id, copyID) = (planned.id, planned.copyID)
        let undo = try #require(
            try todo.deleteUndoably(includingPlanned: true, today: today, now: store.now, in: store.context)
        )
        try undo.perform(in: store.context)
        let restored = try #require(try store.fetch(FetchDescriptor<Block>()).first { $0.day == store.day(1) })

        // The original, as the other device still has it.
        let original = store.block(store.todo(), day: 1)
        original.id = id
        original.copyID = copyID
        try store.context.save()
        try SyncRepair.run(in: store.context)
        store.context.delete(original)
        try store.context.save()

        let left = try store.fetch(FetchDescriptor<Block>()).filter { $0.day == store.day(1) }
        #expect(left.map(\.persistentModelID) == [restored.persistentModelID])
    }

    // MARK: Failed save

    /// Off the timeline either way; the next save retries it.
    @Test func aFailedDeleteTakesTheBlocksOffTheTimelineAndOffersUndo() throws {
        let tomorrow = CalendarDay(.now).next
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Typo", backlogSortIndex: 0)
            $0.insert(todo)
            $0.insert(Block(todo: todo, day: tomorrow, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let block = try #require(try store.fetch(FetchDescriptor<Block>()).first)

        let failed = try #require(throws: BacklogUndo.SaveFailed.self) {
            try todo.deleteUndoably(includingPlanned: true, today: CalendarDay(.now), now: .now, in: store.context)
        }

        #expect(todo.isDeleted)
        #expect(block.isDeleted)
        guard case .delete(let snapshot, _) = failed.undo else {
            Issue.record("Expected a delete undo")
            return
        }
        #expect(snapshot.blocks.map(\.day) == [tomorrow])
    }
}
