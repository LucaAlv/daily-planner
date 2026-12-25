import Foundation
import SwiftData
import Testing

/// Undoing a task planned onto a day, and a block removed from one (#133).
@Suite("Placement undo")
struct PlacementUndoTests {
    let store: Store
    var context: ModelContext { store.context }
    var today: CalendarDay { store.today }

    init() throws { store = try Store() }

    func plan(_ todo: Todo, on offset: Int = 1, at start: Int? = 600, minutes: Int = 45) throws -> PlacementUndo {
        try #require(try todo.planUndoably(
            on: store.day(offset), startMinute: start, minutes: minutes, today: today, in: context
        ))
    }

    func remove(_ block: Block) throws -> PlacementUndo {
        try context.save()
        let step = try #require(block.removalUndo(in: context))
        try #require(try block.removeFromPlan(today: today, now: store.now, in: context))
        return step
    }

    func finish(day offset: Int, _ blocks: [Block], _ choice: ReviewChoice?) throws {
        var draft = ReviewDraft()
        for block in blocks { draft.setChoice(choice, for: block) }
        try DayReview.finish(
            day: store.day(offset), blocks: blocks, draft: draft, targetDay: store.day(offset + 1),
            now: store.instant(offset), in: context
        )
    }

    func blocks() throws -> [Block] { try store.fetch() }

    // MARK: Plan

    @Test func undoingAPlanPutsTheTaskBackInTheBacklogAsItWas() throws {
        let todo = store.todo()
        todo.preferredDay = store.day(1)
        let step = try plan(todo)
        #expect(step.actionName == "Plan Task")
        #expect(todo.estimateMinutes == 45)
        #expect(todo.preferredDay == nil)

        try step.perform(in: context)

        #expect(try blocks().isEmpty)
        #expect(todo.isPlannable(today: today))
        #expect(todo.estimateMinutes == nil)
        #expect(todo.preferredDay == store.day(1))
        #expect(!context.hasChanges)
    }

    @Test func redoingAPlanPlansTheTaskAgain() throws {
        let todo = store.todo()
        let step = try plan(todo)
        let id = step.blockID
        let redo = try #require(try step.perform(in: context))
        #expect(redo.actionName == "Plan Task")

        let undo = try #require(try redo.perform(in: context))

        let block = try #require(try blocks().first)
        #expect(block.id == id)
        #expect(block.day == store.day(1))
        #expect(block.startMinute == 600)
        #expect(todo.estimateMinutes == 45)
        try undo.perform(in: context)
        #expect(try blocks().isEmpty)
    }

    @Test func aRefusedPlanHasNothingToUndo() throws {
        let todo = store.todo()
        store.block(todo, day: 1)
        #expect(try todo.planUndoably(on: today, startMinute: 600, minutes: 30, today: today, in: context) == nil)
    }

    @Test func undoingAPlanKeepsAnEstimateSetSince() throws {
        let todo = store.todo()
        let step = try plan(todo)
        todo.setEstimate(minutes: 90)

        try step.perform(in: context)

        #expect(try blocks().isEmpty)
        #expect(todo.estimateMinutes == 90)
    }

    enum Since: CaseIterable { case moved, ticked, reviewed }

    @Test(arguments: Since.allCases)
    func undoingAPlanLeavesABlockChangedSince(_ since: Since) throws {
        let todo = store.todo()
        let step = try plan(todo)
        let block = try #require(try blocks().first)
        switch since {
        case .moved: block.move(toStartMinute: 900)
        case .ticked: block.markDone(at: store.instant(1))
        case .reviewed: try finish(day: 1, [block], .backlog)
        }
        try context.save()

        #expect(try step.perform(in: context) == nil)
        #expect(try blocks().count == 1)
        #expect(todo.estimateMinutes == 45)
    }

    // MARK: Remove

    @Test func undoingARemoveBringsTheBlockBack() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 1, startMinute: 600, plannedMinutes: 45)
        let key = BlockKey(block)
        let step = try remove(block)
        #expect(step.actionName == "Remove")

        let redo = try #require(try step.perform(in: context))

        let restored = try #require(try blocks().first)
        #expect(BlockKey(restored) == key)
        #expect(restored.day == store.day(1))
        #expect(restored.startMinute == 600)
        #expect(restored.plannedMinutes == 45)
        #expect(restored.todo === todo)
        #expect(!todo.isPlannable(today: today))
        #expect(!context.hasChanges)
        #expect(redo.actionName == "Remove")

        try redo.perform(in: context)
        #expect(try blocks().isEmpty)
    }

    /// Removing a leftover leaves its task done, and so does undoing that.
    @Test func undoingARemoveBringsALeftoverBack() throws {
        let todo = store.todo()
        todo.completedAt = store.instant(-1)
        let step = try remove(store.block(todo, day: 1))

        try step.perform(in: context)

        #expect(try #require(try blocks().first).isLeftover)
        #expect(todo.completedAt == store.instant(-1))
    }

    /// The block is a new object after the first undo; the step from before
    /// the Remove still finds it.
    @Test func undoGoesOnPastARemove() throws {
        let block = store.block(store.todo(), day: 1, startMinute: 600)
        let moved = block.undoably(.move, in: context) { block.move(toStartMinute: 720) }
        let removed = try remove(block)

        try removed.perform(in: context)
        try #require(moved).perform(in: context)

        #expect(try blocks().map(\.startMinute) == [600])
    }

    enum TaskSince: CaseIterable { case plannedAgain, completed, dropped, deleted, reviewed }

    @Test(arguments: TaskSince.allCases)
    func undoingARemoveLeavesATaskChangedSince(_ since: TaskSince) throws {
        let todo = store.todo()
        let step = try remove(store.block(todo, day: 1))
        switch since {
        case .plannedAgain: store.block(todo, day: 3)
        case .completed: todo.completedAt = store.now
        case .dropped: todo.cancelledAt = store.now
        case .deleted: context.delete(todo)
        case .reviewed: try finish(day: 1, [], nil)
        }
        try context.save()

        #expect(try step.perform(in: context) == nil)
        #expect(try blocks().allSatisfy { $0.day == store.day(3) })
    }

    /// Two plans of one day (two devices) and one is removed: undo doesn't
    /// make them two again, which sync repair would take apart.
    @Test func undoingARemoveAddsNoSecondPlanOnItsDay() throws {
        let todo = store.todo()
        store.block(todo, day: 1, startMinute: 900)
        let step = try remove(store.block(todo, day: 1, startMinute: 600))

        #expect(try step.perform(in: context) == nil)
        #expect(try blocks().map(\.startMinute) == [900])
    }

    /// A failed Remove was rolled back by another screen: the block is there.
    @Test func undoingAFailedRemoveAfterARollbackAddsNoSecondBlock() throws {
        let day = CalendarDay(.now).adding(days: 1)
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Planned", backlogSortIndex: 0)
            $0.insert(todo)
            $0.insert(Block(todo: todo, day: day, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let block = try #require(try store.fetch(FetchDescriptor<Block>()).first)
        let step = try #require(block.removalUndo(in: store.context))
        #expect(throws: (any Error).self) {
            try block.removeFromPlan(today: day.adding(days: -1), now: .now, in: store.context)
        }
        store.context.rollback()

        try? step.perform(in: store.context)

        #expect(!store.context.insertedModelsArray.contains { $0 is Block })
        #expect(!block.isDeleted)
    }
}
