import Foundation
import SwiftData
import Testing

/// What sync between devices can leave behind (issue #11's "Before switching
/// to CloudKit"), and `SyncRepair` putting it back.
@Suite("Sync repair")
struct SyncRepairTests {
    let store: Store

    init() throws { store = try Store() }

    /// One device's Tomorrow on `source`, as `DayReview.finish` adds it.
    @discardableResult
    func carried(from source: Block, day offset: Int, copyID: UUID = UUID()) -> Block {
        let block = store.block(source.todo!, day: offset)
        block.id = Block.carryID(from: source.id)
        block.copyID = copyID
        return block
    }

    func copyIDs(ordered count: Int) -> [UUID] {
        (0..<count).map { _ in UUID() }.sorted { $0.uuidString < $1.uuidString }
    }

    // MARK: Dropped tasks

    /// A block planned on one device arrives after another dropped the task.
    @Test func closesABlockDeliveredAfterADrop() throws {
        let todo = store.todo()
        let reviewed = store.block(todo, day: -1, outcome: .dropped)
        todo.cancelledAt = store.now
        let late = store.block(todo, day: 1, actualMinutes: 20)
        try store.context.save()
        let result = try SyncRepair.run(in: store.context)
        #expect(result == SyncRepair.Result(closed: 1, merged: 0))
        #expect(late.outcome == .dropped && late.actualMinutes == nil)
        #expect(reviewed.outcome == .dropped)
        #expect(!store.context.hasChanges)
    }

    @Test func leavesOpenTasksAndClosedBlocksAlone() throws {
        let open = store.block(store.todo(), day: 0)
        let dropped = store.todo()
        dropped.cancelledAt = store.now
        let done = store.block(dropped, day: -1, outcome: .done, actualMinutes: 30)
        try store.context.save()
        #expect(try SyncRepair.run(in: store.context) == SyncRepair.Result())
        #expect(open.isOpen)
        #expect(done.outcome == .done && done.actualMinutes == 30)
    }

    // MARK: Duplicate blocks

    @Test func carryIDIsStableAndDiffersFromTheSource() {
        let source = UUID()
        #expect(Block.carryID(from: source) == Block.carryID(from: source))
        #expect(Block.carryID(from: source) != source)
        #expect(Block.carryID(from: source) != Block.carryID(from: UUID()))
    }

    /// Before CloudKit: Tomorrow on two devices adds the same block, so the
    /// task ends up planned once, whichever device's copy wins.
    @Test(arguments: [false, true])
    func twoDevicesCarryingOneBlockPlanItOnce(reversed: Bool) throws {
        let source = store.block(store.todo(), day: -1, outcome: .moved)
        var ids = copyIDs(ordered: 2)
        if reversed { ids.reverse() }
        let first = carried(from: source, day: 0, copyID: ids[0])
        let second = carried(from: source, day: 0, copyID: ids[1])
        try store.context.save()
        #expect(try SyncRepair.run(in: store.context).merged == 1)
        let left = try store.fetch(FetchDescriptor<Block>()).filter { $0.id == Block.carryID(from: source.id) }
        #expect(left.count == 1)
        #expect(left.first === (reversed ? second : first))
        #expect(source.todo?.blocks?.count == 2)
    }

    /// The copy that stays takes a closed copy's decision, so a tick made on
    /// the other device's copy isn't lost.
    @Test func theKeptCopyTakesAClosedCopysOutcome() throws {
        let source = store.block(store.todo(), day: -1, outcome: .moved)
        let ids = copyIDs(ordered: 2)
        let keeper = carried(from: source, day: 0, copyID: ids[0])
        let ticked = carried(from: source, day: 0, copyID: ids[1])
        ticked.startMinute = 14 * 60
        ticked.markDone(at: store.now)
        ticked.actualMinutes = 40
        try store.context.save()
        try SyncRepair.run(in: store.context)
        #expect(keeper.outcome == .done && keeper.actualMinutes == 40 && keeper.startMinute == 14 * 60)
        #expect(keeper.completedAt == store.now)
    }

    /// An open copy never undoes a decision on the kept one.
    @Test func aClosedKeeperStaysClosed() throws {
        let source = store.block(store.todo(), day: -1, outcome: .moved)
        let ids = copyIDs(ordered: 2)
        let keeper = carried(from: source, day: 0, copyID: ids[0])
        keeper.markDone(at: store.now)
        carried(from: source, day: 0, copyID: ids[1])
        try store.context.save()
        try SyncRepair.run(in: store.context)
        #expect(keeper.outcome == .done)
    }

    /// A tick on one device beats a Drop or a carry on another, whichever
    /// copy sorts first, and on either side.
    // Value: protects=a done copy and its confirmed time survive a merge with a dropped or moved copy; fails_when=the kept copy's own decision wins because its copyID sorts first; why_new=every closed-keeper test has an open other copy; seam=none; no_claim=the later carry a moved copy made stays planned
    @Test(arguments: [Block.Outcome.dropped, .moved], [false, true])
    func aDoneCopyWinsTheMerge(over closed: Block.Outcome, doneIsKeeper: Bool) throws {
        let source = store.block(store.todo(), day: -1, outcome: .moved)
        let ids = copyIDs(ordered: 2)
        let keeper = carried(from: source, day: 0, copyID: ids[0])
        let other = carried(from: source, day: 0, copyID: ids[1])
        let (done, undone) = doneIsKeeper ? (keeper, other) : (other, keeper)
        undone.outcome = closed
        done.markDone(at: store.now)
        done.actualMinutes = 40
        try store.context.save()
        try SyncRepair.run(in: store.context)
        #expect(keeper.outcome == .done && keeper.actualMinutes == 40 && keeper.completedAt == store.now)
    }

    /// An outcome from a newer build is kept, on either copy: this build
    /// can't judge it against its own.
    // Value: protects=a decision written by a newer build survives a merge with an open or dropped copy; fails_when=the rank reads the decoded outcome, which is nil for an unknown raw, so the copy counts as open; why_new=every merge test uses outcomes this build knows; seam=none; no_claim=how the newer build itself merges
    @Test(arguments: [false, true])
    func aNewerBuildsOutcomeWinsTheMerge(onKeeper: Bool) throws {
        let source = store.block(store.todo(), day: -1, outcome: .moved)
        let ids = copyIDs(ordered: 2)
        let keeper = carried(from: source, day: 0, copyID: ids[0])
        let other = carried(from: source, day: 0, copyID: ids[1])
        (onKeeper ? keeper : other).outcomeRaw = "future"
        (onKeeper ? other : keeper).outcome = onKeeper ? .dropped : nil
        try store.context.save()
        try SyncRepair.run(in: store.context)
        #expect(keeper.outcomeRaw == "future")
    }

    /// Two ticks, one confirmed: the confirmed time stays.
    // Value: protects=a confirmed actual time on the deleted copy survives when the kept copy is done without one; fails_when=a done keeper takes nothing from the other copies; why_new=no test merges two done copies; seam=none; no_claim=which time wins when both copies confirmed different times
    @Test func aDoneKeeperTakesAnotherCopysConfirmedTime() throws {
        let source = store.block(store.todo(), day: -1, outcome: .moved)
        let ids = copyIDs(ordered: 2)
        let keeper = carried(from: source, day: 0, copyID: ids[0])
        let other = carried(from: source, day: 0, copyID: ids[1])
        keeper.markDone(at: store.now)
        other.markDone(at: store.now)
        other.actualMinutes = 40
        try store.context.save()
        try SyncRepair.run(in: store.context)
        #expect(keeper.outcome == .done && keeper.actualMinutes == 40)
    }

    /// Two devices each closed their carried copy the same way, and only one
    /// said Worked on It: the effort stays.
    // Value: protects=effort on the deleted copy survives when both copies are moved or both sent to the backlog; fails_when=the time rescue covers done copies only; why_new=no test merges two closed not-done copies; seam=none; no_claim=a moved copy and a backlog copy rescuing each other
    @Test(arguments: [Block.Outcome.moved, .backlog])
    func aClosedKeeperTakesAnotherCopysEffort(outcome: Block.Outcome) throws {
        let source = store.block(store.todo(), day: -1, outcome: .moved)
        let ids = copyIDs(ordered: 2)
        let keeper = carried(from: source, day: 0, copyID: ids[0])
        let other = carried(from: source, day: 0, copyID: ids[1])
        keeper.outcome = outcome
        other.outcome = outcome
        other.actualMinutes = 60
        try store.context.save()
        try SyncRepair.run(in: store.context)
        #expect(keeper.outcome == outcome && keeper.actualMinutes == 60)
    }

    /// Copies with one `copyID` give no order every device agrees on, so
    /// neither is deleted.
    @Test func copiesWithOneCopyIDStay() throws {
        let source = store.block(store.todo(), day: -1, outcome: .moved)
        let copyID = UUID()
        carried(from: source, day: 0, copyID: copyID)
        carried(from: source, day: 0, copyID: copyID)
        try store.context.save()
        #expect(try SyncRepair.run(in: store.context).merged == 0)
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 3)
    }

    /// With the user's unsaved changes in the context, the repair waits:
    /// its save would take them along, and a failed save's rollback would
    /// throw them away.
    @Test func waitsForUnsavedChanges() throws {
        let todo = store.todo()
        todo.cancelledAt = store.now
        let late = store.block(todo, day: 1)
        try store.context.save()
        let edited = store.block(store.todo(), day: 0)
        edited.startMinute = 9 * 60
        let result = try SyncRepair.run(in: store.context)
        #expect(result.skipped && !result.changed)
        #expect(late.isOpen && store.context.hasChanges)
        try store.context.save()
        #expect(try SyncRepair.run(in: store.context).closed == 1)
    }

    /// Open copies: a reschedule made on the copy that goes is kept.
    @Test(arguments: [false, true])
    func aRescheduleOnTheDeletedCopyIsKept(onKeeper: Bool) throws {
        let source = store.block(store.todo(), day: -1, outcome: .moved)
        source.startMinute = 9 * 60
        source.plannedMinutes = 30
        source.movedTo = store.day(0)
        let ids = copyIDs(ordered: 2)
        let keeper = carried(from: source, day: 0, copyID: ids[0])
        let other = carried(from: source, day: 0, copyID: ids[1])
        for copy in [keeper, other] {
            copy.startMinute = 9 * 60
            copy.plannedMinutes = 30
        }
        (onKeeper ? keeper : other).startMinute = 15 * 60
        other.plannedMinutes = 45
        try store.context.save()
        try SyncRepair.run(in: store.context)
        #expect(keeper.startMinute == 15 * 60 && keeper.plannedMinutes == 45)
    }

    /// Copies carried to different days end on the day the source's row
    /// names, whichever copy is on it.
    // Value (keeperOnLabel row): protects=a kept copy already on the labelled day stays there; fails_when=the merge takes the other copy's day whenever the days differ; why_new=the existing row only had the keeper off the label; seam=none; no_claim=which day the label names after a third device's carry
    @Test(arguments: [false, true])
    func copiesOnDifferentDaysFollowTheSourcesLabel(keeperOnLabel: Bool) throws {
        let source = store.block(store.todo(), day: -1, outcome: .moved)
        source.movedTo = store.day(1)
        let ids = copyIDs(ordered: 2)
        let keeper = carried(from: source, day: keeperOnLabel ? 1 : 0, copyID: ids[0])
        carried(from: source, day: keeperOnLabel ? 0 : 1, copyID: ids[1])
        try store.context.save()
        try SyncRepair.run(in: store.context)
        #expect(keeper.day == store.day(1))
    }

    // Value: protects=with three devices' copies, a tick on any one of them survives the merge and only one copy stays; fails_when=the merge looks only at the next copy for a decision, or deletes only one duplicate; why_new=every merge test has two copies; seam=none; no_claim=which closed copy wins when two disagree
    @Test func threeCopiesKeepTheDecisionOfAnyOfThem() throws {
        let source = store.block(store.todo(), day: -1, outcome: .moved)
        let ids = copyIDs(ordered: 3)
        let keeper = carried(from: source, day: 0, copyID: ids[0])
        carried(from: source, day: 0, copyID: ids[1])
        let ticked = carried(from: source, day: 0, copyID: ids[2])
        ticked.markDone(at: store.now)
        ticked.actualMinutes = 25
        try store.context.save()
        #expect(try SyncRepair.run(in: store.context).merged == 2)
        let left = try store.fetch(FetchDescriptor<Block>()).filter { $0.id == Block.carryID(from: source.id) }
        #expect(left.count == 1 && left.first === keeper)
        #expect(keeper.outcome == .done && keeper.actualMinutes == 25)
    }

    // Value: protects=duplicate open copies merge even when the block they were carried from isn't on the task (not synced yet, or gone); fails_when=the merge is made conditional on finding the source, leaving the task planned twice; why_new=every merge test has the source on the task; seam=none; no_claim=that a reschedule on the deleted copy survives without its source
    @Test func openCopiesMergeWithoutTheirSource() throws {
        let todo = store.todo()
        let id = Block.carryID(from: UUID())
        let ids = copyIDs(ordered: 2)
        let copies = ids.map { copyID in
            let block = store.block(todo, day: 0)
            block.id = id
            block.copyID = copyID
            return block
        }
        try store.context.save()
        #expect(try SyncRepair.run(in: store.context).merged == 1)
        let left = try store.fetch(FetchDescriptor<Block>())
        #expect(left.count == 1 && left.first === copies[0])
        #expect(copies[0].isOpen && todo.blocks?.count == 1)
    }

    // Value: protects=a repair whose save fails leaves the context clean, so the user's later save doesn't carry half a repair and the next run isn't skipped as unsaved changes; fails_when=the rollback after a failed save is dropped; why_new=no test makes the repair's save fail; seam=none (read-only store); no_claim=that the runner retries at the next store change
    @Test func aFailedSaveRollsTheRepairBack() throws {
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Seed", backlogSortIndex: 0)
            todo.cancelledAt = .now
            $0.insert(todo)
            $0.insert(Block(todo: todo, day: .today(), startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let block = try #require(try store.fetch(FetchDescriptor<Block>()).first)
        #expect(block.isOpen)
        #expect(throws: (any Error).self) { try SyncRepair.run(in: store.context) }
        #expect(!store.context.hasChanges)
        // Read the block as the app's `@Query` refetch sees it.
        _ = try store.fetch(FetchDescriptor<Block>())
        store.context.processPendingChanges()
        _ = try store.fetch(FetchDescriptor<Block>())
        #expect(block.isOpen)
    }

    /// Finish's Tomorrow uses the derived id, so the copies are mergeable.
    /// Only a leftover's Tomorrow adds a block (a completed task's session),
    /// so the source is one.
    @Test func finishCarriesWithTheDerivedID() throws {
        let todo = store.todo()
        store.block(todo, day: -2).markDone(at: store.instant(-2))
        let source = store.block(todo, day: -1)
        #expect(source.isLeftover)
        var draft = ReviewDraft()
        draft.setChoice(.tomorrow, for: source)
        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(), draft: draft, targetDay: store.day(1),
            now: store.now, in: store.context
        )
        let added = (todo.blocks ?? []).filter { $0 !== source && $0.day == store.day(1) }
        #expect(added.map(\.id) == [Block.carryID(from: source.id)])
    }

    // MARK: Duplicate goals

    /// A goal continued on this device and, `copies - 1` times, on others:
    /// `source` closed as continued and every copy under the derived id, made
    /// a minute apart, the first one first. `store.context` is one store, as
    /// after the import.
    func continuedCopies(
        of source: Goal, copies: Int = 2, start: CalendarDay? = nil
    ) -> [Goal] {
        source.outcome = .continued
        source.closedAt = store.now
        return (0..<copies).map { index in
            let copy = Goal(
                title: source.title, horizon: source.horizon, periodStart: start ?? store.day(7),
                sortIndex: source.sortIndex
            )
            store.context.insert(copy)
            copy.notes = source.notes
            copy.parent = source.parent
            copy.id = Goal.continuationID(from: source.id)
            copy.continuesID = source.id
            copy.createdAt = store.now.addingTimeInterval(Double(index) * 60)
            return copy
        }
    }

    func goal(_ title: String = "Goal", _ horizon: Horizon = .week, parent: Goal? = nil) -> Goal {
        let goal = Goal(title: title, horizon: horizon, periodStart: store.day(0))
        store.context.insert(goal)
        goal.parent = parent
        return goal
    }

    func todo(_ title: String, in goal: Goal, done: Bool = false) -> Todo {
        let todo = store.todo(title)
        todo.goal = goal
        if done { todo.completedAt = store.now }
        return todo
    }

    func mergeGoals() throws -> Int {
        try store.context.save()
        let merged = try SyncRepair.run(in: store.context).mergedGoals
        #expect(!store.context.hasChanges)
        return merged
    }

    /// Continue uses the derived id, so two devices' goals are mergeable, and
    /// a goal's id differs from a carried block's of the same source.
    @Test func continueUsesTheDerivedID() throws {
        let source = goal()
        let closing = try source.close(.continued, continuingAt: store.day(7), now: store.now, in: store.context)
        guard case let .continued(next) = closing else {
            Issue.record("Expected a continued goal, got \(closing)")
            return
        }
        #expect(next.id == Goal.continuationID(from: source.id))
        #expect(Goal.continuationID(from: source.id) == Goal.continuationID(from: source.id))
        #expect(Goal.continuationID(from: source.id) != source.id)
        #expect(Goal.continuationID(from: source.id) != Block.carryID(from: source.id))
    }

    /// The derived ids are part of what devices agree on, so they're pinned.
    @Test func derivedIDsNeverChange() throws {
        let source = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        #expect(Block.carryID(from: source).uuidString == "2BFEC192-1EB3-58C7-80D4-9A8968C52231")
        #expect(Goal.continuationID(from: source).uuidString == "4CA262B1-D862-5601-9ABC-9D147F0E5267")
    }

    /// A goal continued on another device and reopened here, where the reopen
    /// synced last and the continuation has closed since: continued again,
    /// the new goal keeps its own id, so the merge can't close it.
    @Test func continuingAgainKeepsApartFromAClosedContinuation() throws {
        let source = goal()
        let first = try #require(continuedCopies(of: source, copies: 1).first)
        first.outcome = .achieved
        source.outcome = nil
        let open = todo("Open", in: source)
        try source.close(.continued, continuingAt: store.day(7), now: store.now, in: store.context)
        let next = try #require(open.goal)
        #expect(next.isOpen && next.id != first.id)
        #expect(try mergeGoals() == 0)
    }

    /// The goal is listed once, with every copy's tasks and goals under it.
    @Test(arguments: [false, true])
    func twoDevicesContinuingOneGoalListItOnce(reversed: Bool) throws {
        let source = goal("Month", .month)
        var copies = continuedCopies(of: source)
        if reversed {
            swap(&copies[0].createdAt, &copies[1].createdAt)
            copies.reverse()
        }
        let mine = todo("Mine", in: copies[0])
        let theirs = todo("Theirs", in: copies[1])
        let theirsDone = todo("Theirs, done", in: copies[1], done: true)
        let child = goal("Week", parent: copies[1])
        #expect(try mergeGoals() == 1)
        let left = try store.fetch(FetchDescriptor<Goal>()).filter { $0.continuesID == source.id }
        #expect(left.count == 1 && left.first === copies[0])
        #expect([mine, theirs, theirsDone].allSatisfy { $0.goal === copies[0] })
        #expect(child.parent === copies[0])
        #expect(copies[0].todos?.count == 3 && copies[0].isOpen)
        #expect(source.continuation === copies[0])
    }

    /// A month and its week, both continued on two devices: one month with
    /// one week under it, whichever copies the weeks sat under.
    @Test func aContinuedMonthAndItsWeekBothMerge() throws {
        let month = goal("Month", .month)
        let week = goal("Week", parent: month)
        let weeks = continuedCopies(of: week)
        let months = continuedCopies(of: month)
        for (week, month) in zip(weeks, months) { week.parent = month }
        // Crossed over, as the last device to sync may leave it.
        weeks[0].parent = months[1]
        let open = todo("Open", in: weeks[1])
        #expect(try mergeGoals() == 2)
        #expect(weeks[0].parent === months[0])
        #expect(months[0].children?.count == 1)
        #expect(open.goal === weeks[0])
    }

    /// A close on either copy beats the open one, and the open tasks go where
    /// that close sends them.
    @Test(arguments: [Goal.Outcome.achieved, .returned, .dropped], [false, true])
    func aClosedCopyWinsTheMerge(outcome: Goal.Outcome, closedIsKeeper: Bool) throws {
        let project = goal("Project", .project)
        let copies = continuedCopies(of: goal("Week", parent: project))
        let (closed, open) = closedIsKeeper ? (copies[0], copies[1]) : (copies[1], copies[0])
        closed.outcome = outcome
        closed.closedAt = store.now
        let left = todo("Left", in: open)
        let done = todo("Done", in: open, done: true)
        #expect(try mergeGoals() == 1)
        #expect(copies[0].outcome == outcome && copies[0].closedAt == store.now)
        #expect(left.goal === (outcome == .dropped ? nil : project))
        #expect(left.isOpen)
        #expect(done.goal === copies[0])
    }

    /// A copy closed as continued: the open work follows into the goal that
    /// continues it, itself merged in the same run. Several at once, since a
    /// lookup that finds a copy already merged away is right now and then.
    @Test func openWorkFollowsACopysOwnContinuation() throws {
        var moved: [(todo: Todo, next: Goal)] = []
        for index in 0..<12 {
            let copies = continuedCopies(of: goal("Week \(index)"))
            let next = continuedCopies(of: copies[1], start: store.day(14))
            moved.append((todo("Left \(index)", in: copies[0]), next[0]))
            moved.append((todo("Next's \(index)", in: next[1]), next[0]))
        }
        #expect(try mergeGoals() == 24)
        #expect(moved.allSatisfy { $0.todo.goal === $0.next })
    }

    /// The copies merge at once, but until the goal that continues the kept
    /// one has arrived, its open tasks wait on it, not on the parent.
    @Test func openWorkWaitsOnAMergedGoalForItsContinuation() throws {
        let copies = continuedCopies(of: goal("Week", parent: goal("Project", .project)))
        copies[1].outcome = .continued
        let left = todo("Left", in: copies[0])
        #expect(try mergeGoals() == 1)
        #expect(left.goal === copies[0] && copies[0].outcome == .continued)
        let next = try #require(continuedCopies(of: copies[0], copies: 1, start: store.day(14)).first)
        #expect(try mergeGoals() == 0)
        #expect(left.goal === next)
    }

    /// The same one step on: the continuation is here, closed as continued,
    /// and the goal after it isn't.
    @Test func openWorkWaitsForALaterStepOfTheChain() throws {
        let copies = continuedCopies(of: goal("Week", parent: goal("Project", .project)))
        let next = try #require(continuedCopies(of: copies[1], copies: 1, start: store.day(14)).first)
        next.outcome = .continued
        let left = todo("Left", in: copies[0])
        #expect(try mergeGoals() == 1)
        #expect(left.goal === copies[0])
        let last = try #require(continuedCopies(of: next, copies: 1, start: store.day(21)).first)
        #expect(try mergeGoals() == 0)
        #expect(left.goal === last)
    }

    /// A copy sent back to a parent that isn't here yet: its open tasks wait
    /// on it instead of losing their goal.
    @Test func openWorkWaitsForTheParentOfASentBackCopy() throws {
        let copies = continuedCopies(of: goal())
        copies[1].outcome = .returned
        let left = todo("Left", in: copies[0])
        #expect(try mergeGoals() == 1)
        #expect(left.goal === copies[0] && copies[0].outcome == .returned)
        let project = goal("Project", .project)
        copies[0].parent = project
        #expect(try mergeGoals() == 0)
        #expect(left.goal === project)
    }

    /// Achieved beats sent back and dropped.
    @Test(arguments: [false, true])
    func theStrongestCloseWins(onKeeper: Bool) throws {
        let copies = continuedCopies(of: goal())
        let (strong, weak) = onKeeper ? (copies[0], copies[1]) : (copies[1], copies[0])
        strong.outcome = .achieved
        weak.outcome = .dropped
        #expect(try mergeGoals() == 1)
        #expect(copies[0].outcome == .achieved)
    }

    /// Continued beats achieved and sent back, so the goal that took over
    /// isn't left open behind a finished one.
    @Test(arguments: [Goal.Outcome.achieved, .returned], [false, true])
    func continuedWinsTheMerge(over other: Goal.Outcome, onKeeper: Bool) throws {
        let copies = continuedCopies(of: goal("Week", parent: goal("Project", .project)))
        let (continued, closed) = onKeeper ? (copies[0], copies[1]) : (copies[1], copies[0])
        let next = try #require(continuedCopies(of: continued, copies: 1, start: store.day(14)).first)
        closed.outcome = other
        let left = todo("Left", in: closed)
        #expect(try mergeGoals() == 1)
        #expect(copies[0].outcome == .continued)
        #expect(copies[0].continuation === next && next.isOpen)
        #expect(left.goal === next)
    }

    /// A goal and the one that continues it, both doubled: the second is
    /// compared with the first as merged, so its rename isn't undone.
    /// Several chains, since an arbitrary order is right now and then.
    @Test func aChainMergesFromItsStart() throws {
        var seconds: [Goal] = []
        for index in 0..<12 {
            let first = continuedCopies(of: goal("Week \(index)"))
            first[1].title = "Renamed \(index)"
            let second = continuedCopies(of: first[0], start: store.day(14))
            first[1].outcome = .continued
            second[1].title = "Renamed \(index)"
            seconds.append(second[0])
        }
        #expect(try mergeGoals() == 24)
        #expect(seconds.map(\.title) == (0..<12).map { "Renamed \($0)" })
    }

    /// The same when the first goal's kept copy only takes its title in the
    /// merge: three devices, one of which left it open.
    @Test func aChainComparesWithTheMergedGoal() throws {
        var seconds: [Goal] = []
        for index in 0..<12 {
            let first = continuedCopies(of: goal("Week \(index)"), copies: 3)
            for copy in first[1...] { copy.title = "Renamed \(index)" }
            let second = continuedCopies(of: first[1], start: store.day(14))
            first[2].outcome = .continued
            second[1].title = "Final \(index)"
            seconds.append(second[0])
        }
        #expect(try mergeGoals() == 36)
        #expect(seconds.map(\.title) == (0..<12).map { "Final \($0)" })
    }

    @Test(arguments: [false, true])
    func aNewerBuildsGoalOutcomeWins(onKeeper: Bool) throws {
        let copies = continuedCopies(of: goal())
        let (future, known) = onKeeper ? (copies[0], copies[1]) : (copies[1], copies[0])
        future.outcomeRaw = "future"
        known.outcome = .achieved
        let left = todo("Left", in: known)
        #expect(try mergeGoals() == 1)
        #expect(copies[0].outcomeRaw == "future")
        #expect(left.goal === copies[0])
    }

    /// Open copies: what was changed on the copy that goes is kept, and one
    /// changed on the copy that stays isn't overwritten.
    @Test func editsOnTheDeletedCopyAreKept() throws {
        let project = goal("Project", .project)
        let copies = continuedCopies(of: goal("Week"))
        copies[0].title = "Renamed here"
        copies[1].title = "Renamed there"
        copies[1].notes = "Notes"
        copies[1].sortIndex = 5
        copies[1].parent = project
        #expect(try mergeGoals() == 1)
        #expect(copies[0].title == "Renamed here")
        #expect(copies[0].notes == "Notes" && copies[0].sortIndex == 5)
        #expect(copies[0].parent === project)
    }

    /// A copy whose parent hasn't arrived yet doesn't take the kept one's
    /// away.
    @Test func aMissingParentIsntTaken() throws {
        let project = goal("Project", .project)
        let copies = continuedCopies(of: goal("Week", parent: project))
        copies[1].parent = nil
        #expect(try mergeGoals() == 1)
        #expect(copies[0].parent === project)
    }

    /// Continued into different weeks: the later one, on either copy.
    @Test(arguments: [false, true])
    func copiesInDifferentWeeksEndInTheLaterOne(laterIsKeeper: Bool) throws {
        let copies = continuedCopies(of: goal())
        copies[laterIsKeeper ? 0 : 1].periodStart = store.day(14)
        #expect(try mergeGoals() == 1)
        #expect(copies[0].periodStart == store.day(14))
    }

    /// The goal they continue may be missing (deleted, or not synced yet).
    @Test func goalsMergeWithoutTheirSource() throws {
        let source = goal()
        let copies = continuedCopies(of: source, copies: 3)
        let last = todo("Last", in: copies[2])
        store.context.delete(source)
        #expect(try mergeGoals() == 2)
        #expect(last.goal === copies[0])
        #expect(try store.fetch(FetchDescriptor<Goal>()).count == 1)
    }

    /// Copies made too close together give no order every device agrees on,
    /// so neither is deleted.
    @Test func copiesMadeAtOnceStay() throws {
        let copies = continuedCopies(of: goal())
        copies[1].createdAt = copies[0].createdAt.addingTimeInterval(SyncRepair.minimumCopyGap / 2)
        #expect(try mergeGoals() == 0)
        #expect(try store.fetch(FetchDescriptor<Goal>()).count == 3)
    }
}
