import Foundation
import SwiftData
import Testing

/// Undoing a task made on the timeline (`Todo.createPlanned`, #133).
@Suite("Creation undo")
struct CreationUndoTests {
    let store: Store
    var context: ModelContext { store.context }
    var today: CalendarDay { store.today }

    init() throws { store = try Store() }

    /// A task made at 14:00 today, or work logged from 10:00 to 10:30.
    func make(logging: Bool = false) throws -> (block: Block, step: CreationUndo) {
        let block = try #require(try Todo.createPlanned(
            title: "Solder the frame", on: today, startMinute: logging ? 600 : 840, minutes: 30, today: today,
            done: logging, now: store.now, in: context
        ))
        return (block, try #require(block.creationUndo(in: context)))
    }

    func todos() throws -> [Todo] { try store.fetch() }
    func blocks() throws -> [Block] { try store.fetch() }

    @Test(arguments: [false, true])
    func undoTakesTheTaskAwayAndRedoBringsItBack(logging: Bool) throws {
        let (block, step) = try make(logging: logging)
        let (key, state) = (BlockKey(block), block.state)
        let todo = try #require(block.todo)
        let (id, completedAt) = (todo.id, todo.completedAt)
        #expect(step.actionName == (logging ? "Log Work Done" : "New Task"))

        let redo = try #require(try step.perform(in: context))
        #expect(try todos().isEmpty)
        #expect(try blocks().isEmpty)
        #expect(!context.hasChanges)
        #expect(redo.actionName == step.actionName)

        let undo = try #require(try redo.perform(in: context))
        let restored = try #require(try blocks().first)
        #expect(BlockKey(restored) == key)
        #expect(restored.state == state)
        #expect(restored.todo?.id == id)
        #expect(restored.todo?.title == "Solder the frame")
        #expect(restored.todo?.completedAt == completedAt)
        #expect(!context.hasChanges)

        try undo.perform(in: context)
        #expect(try todos().isEmpty)
    }

    enum Since: CaseIterable { case renamed, notes, checklist, estimate, goal, moved, ticked, unticked, reviewed }

    /// Anything added to the task since would go with it.
    @Test(arguments: Since.allCases)
    func undoLeavesATaskChangedSince(_ since: Since) throws {
        let (block, step) = try make(logging: since == .unticked || since == .reviewed)
        let todo = try #require(block.todo)
        switch since {
        case .renamed: todo.rename(to: "Solder the arms")
        case .notes: todo.notes = "Use the thin tip"
        case .checklist: _ = todo.addChecklistItem(title: "Tin the wires", in: context)
        case .estimate: todo.setEstimate(minutes: 60)
        case .goal:
            let goal = Goal(title: "Fly the drone", horizon: .project, periodStart: nil)
            context.insert(goal)
            todo.setGoal(goal)
        case .moved: block.move(toStartMinute: 900)
        case .ticked: block.markDone(at: store.now)
        case .unticked: block.reopen()
        case .reviewed:
            try DayReview.finish(
                day: today, blocks: [block], draft: ReviewDraft(), targetDay: store.day(1), now: store.now, in: context
            )
        }
        try context.save()

        #expect(try step.perform(in: context) == nil)
        #expect(try todos().count == 1)
        #expect(try blocks().count == 1)
    }

    /// Reordering the backlog can renumber a task it doesn't move.
    @Test func aNewPlaceInTheBacklogIsNoChange() throws {
        let (block, step) = try make()
        block.todo?.backlogSortIndex = 7

        try step.perform(in: context)

        #expect(try todos().isEmpty)
    }

    @Test func undoGoesBackPastAMoveAndADelete() throws {
        let (block, made) = try make()
        let moved = block.undoably(.move, in: context) { block.move(toStartMinute: 900) }
        try context.save()
        let deleted = try #require(try block.todo?.deleteUndoably(
            includingPlanned: true, today: today, now: store.now, in: context
        ))
        #expect(try todos().isEmpty)

        try deleted.perform(in: context)
        try #require(moved).perform(in: context)
        #expect(try blocks().map(\.startMinute) == [840])
        try made.perform(in: context)

        #expect(try todos().isEmpty)
        #expect(try blocks().isEmpty)
    }
}
