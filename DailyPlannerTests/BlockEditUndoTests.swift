import Foundation
import SwiftData
import Testing

/// Undoing a tick, a move, a resize and the like (#133): each puts back what
/// it changed, and does nothing once something newer changed the block.
@Suite("Block edit undo")
struct BlockEditUndoTests {
    let store: Store
    var context: ModelContext { store.context }
    var today: CalendarDay { store.today }

    init() throws { store = try Store() }

    /// The edit as `BlockEditing` makes it: noted, then saved.
    func edit(_ block: Block, _ action: BlockEdit.Action, _ change: () -> Bool) throws -> BlockEdit {
        let step = block.undoably(action, in: context, change)
        try context.save()
        return try #require(step)
    }

    func tick(_ block: Block) throws -> BlockEdit {
        try edit(block, .markDone) { block.markDone(at: store.now); return true }
    }

    func untick(_ block: Block) throws -> BlockEdit {
        try edit(block, .markNotDone) { block.reopen(); return true }
    }

    func move(_ block: Block, to start: Int) throws -> BlockEdit {
        try edit(block, .move) { block.move(toStartMinute: start) }
    }

    func moveDay(_ block: Block, to offset: Int, at start: Int? = nil) throws -> BlockEdit {
        try edit(block, .moveToAnotherDay) {
            block.moveAnytime(to: store.day(offset), startMinute: start, today: today, now: store.now)
        }
    }

    /// Another device's change, as an import from iCloud brings it.
    func elsewhere(_ body: (ModelContext) throws -> Void) throws {
        try context.save()
        let other = ModelContext(store.container)
        try body(other)
        try other.save()
    }

    // MARK: Each edit

    @Test func undoingATickOpensTheBlockAndItsTask() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0)
        let step = try tick(block)
        #expect(step.actionName == "Mark Done")

        try step.perform(in: context)

        #expect(block.isOpen)
        #expect(block.completedAt == nil)
        #expect(todo.isOpen)
        #expect(!context.hasChanges)
    }

    /// With the time the review confirmed, which an untick clears.
    @Test func undoingAnUntickBringsBackTheTickAndItsTime() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0)
        let ticked = store.instant(-1)
        block.markDone(at: ticked)
        block.actualMinutes = 45
        let step = try untick(block)
        #expect(step.actionName == "Mark Not Done")

        try step.perform(in: context)

        #expect(block.outcome == .done)
        #expect(block.completedAt == ticked)
        #expect(block.actualMinutes == 45)
        #expect(todo.completedAt == ticked)
        #expect(!context.hasChanges)
    }

    enum Reschedule: String, CaseIterable {
        case move = "Move", resize = "Change Length", toAnytime = "Move to Anytime", toTimeline = "Move to Timeline"
    }

    @Test(arguments: Reschedule.allCases)
    func undoingAMoveOrResizePutsTheBlockBack(_ kind: Reschedule) throws {
        let block = store.block(store.todo(), day: 0, startMinute: kind == .toTimeline ? nil : 600, plannedMinutes: 30)
        try context.save()
        let before = [block.startMinute, block.plannedMinutes]
        let step = switch kind {
        case .move: try move(block, to: 720)
        case .resize: try edit(block, .resize) { block.resize(toMinutes: 90) }
        case .toAnytime: try edit(block, .moveToAnytime) { block.makeAnytime() }
        case .toTimeline: try edit(block, .moveToTimeline) { block.makeTimed(atStartMinute: 720) }
        }
        let after = [block.startMinute, block.plannedMinutes]
        #expect(before != after)
        #expect(step.actionName == kind.rawValue)

        let redo = try #require(try step.perform(in: context))
        #expect([block.startMinute, block.plannedMinutes] == before)
        #expect(redo.actionName == kind.rawValue)

        try redo.perform(in: context)
        #expect([block.startMinute, block.plannedMinutes] == after)
        #expect(!context.hasChanges)
    }

    /// The task's mark for a day, which the move answered, comes back too.
    @Test func undoingAMoveToAnotherDayBringsTheRowAndTheMarkBack() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0, startMinute: nil)
        todo.preferredDay = store.day(1)
        let step = try moveDay(block, to: 1, at: 600)
        #expect(step.actionName == "Move to Another Day")
        #expect(todo.preferredDay == nil)

        try step.perform(in: context)

        #expect(block.day == today)
        #expect(block.isAnytime)
        #expect(todo.preferredDay == store.day(1))
        #expect(!context.hasChanges)
    }

    @Test func anEditThatChangesNothingHasNothingToUndo() throws {
        let block = store.block(store.todo(), day: 0, startMinute: 600)
        let step = block.undoably(.move, in: context) { block.move(toStartMinute: 600) }
        #expect(step == nil)
    }

    @Test func redoingATickCompletesTheTaskAgain() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0)
        let redo = try #require(try tick(block).perform(in: context))

        let undo = try #require(try redo.perform(in: context))

        #expect(block.outcome == .done)
        #expect(todo.completedAt == store.now)
        try undo.perform(in: context)
        #expect(block.isOpen && todo.isOpen)
    }

    // MARK: The task

    /// As an untick does (`Block.reopen`).
    @Test func undoingATickLeavesTheTaskDoneWhileAnotherBlockIs() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0)
        let step = try tick(block)
        store.block(todo, day: -1).markDone(at: store.instant(-1))

        try step.perform(in: context)

        #expect(block.isOpen)
        #expect(todo.completedAt == store.now)
    }

    /// As an untick does, once the other block that kept the task done was
    /// opened too, in another window or on another device.
    @Test func undoingATickOpensTheTaskWhoseOtherBlockWasOpenedSince() throws {
        let todo = store.todo()
        let other = store.block(todo, day: -1)
        other.markDone(at: store.instant(-1))
        let block = store.block(todo, day: 0)
        let step = try tick(block)
        other.reopen()
        #expect(todo.completedAt == store.instant(-1))

        try step.perform(in: context)

        #expect(block.isOpen)
        #expect(todo.isOpen)
    }

    /// Open again that way, the task belongs with what took over from a goal
    /// closed meanwhile, as after an untick.
    @Test func aTaskOpenedByUndoWithItsOtherBlockLeavesAClosedGoal() throws {
        let goal = Goal(title: "Fly the drone", horizon: .week, periodStart: today)
        context.insert(goal)
        let todo = store.todo()
        todo.goal = goal
        let other = store.block(todo, day: -1)
        other.markDone(at: store.instant(-1))
        let step = try tick(store.block(todo, day: 0))
        try goal.close(.achieved, now: store.now, in: context)
        other.reopen()
        #expect(todo.goal === goal)

        try step.perform(in: context)

        #expect(todo.isOpen)
        #expect(todo.goal == nil)
    }

    /// The task was completed before the tick, which didn't change it.
    @Test func undoingALeftoversTickLeavesItsTaskDone() throws {
        let todo = store.todo()
        todo.completedAt = store.instant(-1)
        let block = store.block(todo, day: 0)

        try tick(block).perform(in: context)

        #expect(block.isLeftover)
        #expect(todo.completedAt == store.instant(-1))
    }

    /// iCloud can leave a second copy of a block. Ticked too, it's the same
    /// block, not another one that keeps the task done.
    @Test func undoingATickedLeftoverWithACopyLeavesItsTaskDone() throws {
        let todo = store.todo()
        todo.completedAt = store.instant(-1)
        let block = store.block(todo, day: 0)
        let copy = store.block(todo, day: 0)
        copy.id = block.id
        copy.copyID = try #require(UUID(uuidString: "FFFFFFFF-FFFF-4FFF-BFFF-FFFFFFFFFFFF"))
        copy.markDone(at: store.now)
        let step = try tick(block)
        _ = try SyncRepair.run(in: context)
        #expect(copy.isGone)

        try step.perform(in: context)

        #expect(block.isOpen)
        #expect(todo.completedAt == store.instant(-1))
    }

    /// Unticked, the task left its closed goal; ticked again, it's part of
    /// what that goal achieved.
    @Test func undoingAnUntickPutsTheTaskBackOnItsClosedGoal() throws {
        let goal = Goal(title: "Fly the drone", horizon: .week, periodStart: today)
        context.insert(goal)
        let todo = store.todo()
        todo.goal = goal
        let block = store.block(todo, day: 0)
        block.markDone(at: store.now)
        try context.save()
        try goal.close(.achieved, now: store.now, in: context)
        let step = try untick(block)
        #expect(todo.goal == nil)

        try step.perform(in: context)

        #expect(todo.goal === goal)
        #expect(todo.completedAt == store.now)
    }

    /// Ticked, and its goal continued since: open again, it belongs with the
    /// goal that took over.
    @Test func undoingATickMovesTheTaskOffAGoalClosedSince() throws {
        let goal = Goal(title: "Fly the drone", horizon: .week, periodStart: today)
        context.insert(goal)
        let todo = store.todo()
        todo.goal = goal
        let step = try tick(store.block(todo, day: 0))
        guard case .continued(let next) = try goal.close(
            .continued, continuingAt: store.day(7), now: store.now, in: context
        ) else {
            Issue.record("Expected the goal to continue")
            return
        }

        try step.perform(in: context)

        #expect(todo.isOpen)
        #expect(todo.goal === next)
    }

    /// Only the block and what the edit changed on the task.
    @Test func undoKeepsALaterEditOfTheTask() throws {
        let todo = store.todo("Call the bank")
        let block = store.block(todo, day: 0, startMinute: 600)
        let step = try move(block, to: 720)
        todo.rename(to: "Call the bank today")

        try step.perform(in: context)

        #expect(block.startMinute == 600)
        #expect(todo.title == "Call the bank today")
    }

    // MARK: Changed since

    @Test func undoLeavesABlockDeletedSinceGone() throws {
        let block = store.block(store.todo(), day: 0, startMinute: 600)
        let step = try move(block, to: 720)
        try elsewhere { other in
            for todo in try other.fetch(FetchDescriptor<Todo>()) { other.delete(todo) }
        }

        #expect(try step.perform(in: context) == nil)

        #expect(try ModelContext(store.container).fetchCount(FetchDescriptor<Block>()) == 0)
        #expect(!context.hasChanges)
    }

    /// A move, and then another device moves the block again.
    @Test func undoLeavesANewerMoveAlone() throws {
        let block = store.block(store.todo(), day: 0, startMinute: 600)
        let step = try move(block, to: 720)
        try elsewhere { other in
            try #require(try other.fetch(FetchDescriptor<Block>()).first).startMinute = 900
        }

        #expect(try step.perform(in: context) == nil)

        let stored = try #require(try ModelContext(store.container).fetch(FetchDescriptor<Block>()).first)
        #expect(stored.startMinute == 900)
    }

    /// A done block keeps its slot, since it records what happened.
    @Test func undoingAMoveLeavesABlockTickedSinceWhereItIs() throws {
        let block = store.block(store.todo(), day: 0, startMinute: 600)
        let step = try move(block, to: 720)
        block.markDone(at: store.now)
        try context.save()

        #expect(try step.perform(in: context) == nil)
        #expect(block.startMinute == 720)
    }

    /// The review confirmed the tick, or only counted it (a logged block
    /// already has its time): either way its day is settled.
    @Test(arguments: [nil, 45])
    func undoingATickLeavesADayReviewedSinceAlone(loggedMinutes: Int?) throws {
        let block = store.block(store.todo(), day: 0, startMinute: 600)
        let step = try edit(block, .markDone) {
            block.markDone(at: store.now)
            block.actualMinutes = loggedMinutes
            return true
        }
        var draft = ReviewDraft()
        if loggedMinutes == nil { draft.setChoice(.done(actualMinutes: 30), for: block) }
        try DayReview.finish(
            day: today, blocks: [block], draft: draft, targetDay: store.day(1), now: store.now, in: context
        )

        #expect(try step.perform(in: context) == nil)

        #expect(block.outcome == .done)
        #expect(block.actualMinutes == loggedMinutes ?? 30)
        #expect(DayReview.unreviewedDays(
            blocks: [block], reviews: try store.fetch(), today: today, includingToday: true
        ).isEmpty)
    }

    /// Moved to tomorrow, then today was reviewed without it.
    @Test func undoBringsNoBlockBackIntoADayReviewedSince() throws {
        let block = store.block(store.todo(), day: 0, startMinute: nil)
        let step = try moveDay(block, to: 1)
        try DayReview.finish(
            day: today, blocks: [], draft: ReviewDraft(), targetDay: store.day(1), now: store.now, in: context
        )

        #expect(try step.perform(in: context) == nil)
        #expect(block.day == store.day(1))
    }

    /// Reviewed before the edit: the block was on that day all the same, so
    /// undo only takes the edit back.
    @Test func undoWorksOnADayReviewedBeforeTheEdit() throws {
        store.review(day: 0)
        let block = store.block(store.todo(), day: 0, startMinute: 600)

        try move(block, to: 720).perform(in: context)

        #expect(block.startMinute == 600)
    }

    // MARK: One open plan per task and day

    /// Moved to tomorrow, then the task was planned today elsewhere.
    @Test func undoingAMoveToAnotherDayAddsNoSecondPlanThere() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0, startMinute: nil)
        let step = try moveDay(block, to: 1)
        store.block(todo, day: 0, startMinute: 900)
        try context.save()

        #expect(try step.perform(in: context) == nil)
        #expect(block.day == store.day(1))
    }

    /// Ticked here while another device planned the same day.
    @Test func undoingATickAddsNoSecondOpenPlanOnItsDay() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0, startMinute: 600)
        let step = try tick(block)
        store.block(todo, day: 0, startMinute: 900)
        try context.save()

        #expect(try step.perform(in: context) == nil)
        #expect(block.outcome == .done)
    }

    /// Reopen Task, which can't be undone itself, is the newer change: ticked
    /// again, the block would be done in an open task.
    @Test func undoTicksNoBlockOfATaskReopenedSince() throws {
        let todo = store.todo()
        store.block(todo, day: -1).markDone(at: store.instant(-1))
        let block = store.block(todo, day: 0)
        block.markDone(at: store.now)
        let step = try untick(block)
        try todo.reopen(today: today, in: context)

        #expect(try step.perform(in: context) == nil)

        #expect(block.isOpen)
        #expect(todo.isOpen)
    }

    /// A dropped task never keeps an open block.
    @Test func undoingATickOpensNoBlockOfATaskDroppedSince() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0)
        let step = try tick(block)
        todo.cancelledAt = store.now
        try context.save()

        #expect(try step.perform(in: context) == nil)
        #expect(block.outcome == .done)
    }
}
