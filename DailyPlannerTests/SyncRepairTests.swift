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
        #expect(Calendar.current.isDate(keeper.day, inSameDayAs: store.day(1)))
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
            $0.insert(Block(todo: todo, day: .now, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let block = try #require(try store.fetch(FetchDescriptor<Block>()).first)
        #expect(block.isOpen)
        #expect(throws: (any Error).self) { try SyncRepair.run(in: store.context) }
        #expect(!store.context.hasChanges)
        // As `failedFinishKeepsMarksForTheRetry`: read the block as the app's
        // `@Query` refetch sees it.
        _ = try store.fetch(FetchDescriptor<Block>())
        store.context.processPendingChanges()
        _ = try store.fetch(FetchDescriptor<Block>())
        #expect(block.isOpen)
    }

    /// Finish's Tomorrow uses the derived id, so the copies are mergeable.
    @Test func finishCarriesWithTheDerivedID() throws {
        let source = store.block(store.todo(), day: -1)
        var draft = ReviewDraft()
        draft.setChoice(.tomorrow, for: source)
        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(), draft: draft, targetDay: store.day(1),
            now: store.now, in: store.context
        )
        let added = (source.todo?.blocks ?? []).filter { $0 !== source }
        #expect(added.map(\.id) == [Block.carryID(from: source.id)])
    }
}
