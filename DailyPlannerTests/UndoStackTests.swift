import Foundation
import os
import SwiftData
import SwiftUI
import Testing

/// Steps on a window's undo manager (`UndoStep.register`, #133): Undo, Redo
/// and the Edit menu's names, as the screens register them.
@Suite("Undo stack")
struct UndoStackTests {
    let store: Store
    let manager = UndoManager()
    let host = SaveFailureHost()
    let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "UndoStackTests")
    var context: ModelContext { store.context }
    var today: CalendarDay { store.today }

    init() throws {
        store = try Store()
        manager.groupsByEvent = false
    }

    func register(_ step: (any UndoStep)?, in context: ModelContext? = nil) throws {
        let step = try #require(step)
        manager.beginUndoGrouping()
        step.register(on: manager, in: context ?? store.context, animation: nil, failures: host.binding, logger: logger)
        manager.endUndoGrouping()
    }

    func move(_ block: Block, to start: Int) throws {
        try register(block.undoably(.move, in: context) { block.move(toStartMinute: start) })
        try context.save()
    }

    @Test func eachUndoneStepCanBeRedoneUnderItsName() throws {
        let block = store.block(store.todo(), day: 0, startMinute: 600)
        try move(block, to: 720)
        try register(block.undoably(.resize, in: context) { block.resize(toMinutes: 90) })
        try context.save()
        #expect(manager.undoActionName == "Change Length")

        manager.undo()
        #expect(manager.redoActionName == "Change Length")
        #expect(manager.undoActionName == "Move")
        manager.undo()
        #expect([block.startMinute, block.plannedMinutes] == [600, 30])
        #expect(!manager.canUndo)
        #expect(!context.hasChanges)

        manager.redo()
        manager.redo()
        #expect([block.startMinute, block.plannedMinutes] == [720, 90])
        #expect(manager.undoActionName == "Change Length")
        #expect(!manager.canRedo)
        #expect(!context.hasChanges)

        manager.undo()
        manager.undo()
        #expect([block.startMinute, block.plannedMinutes] == [600, 30])
    }

    /// Task made, moved, ticked, unticked, deleted: all the way back to
    /// nothing, and forward again, through objects that are new each time.
    @Test func aWholeHistoryUndoesAndRedoes() throws {
        let made = try #require(try Todo.createPlanned(
            title: "Solder the frame", on: today, startMinute: 840, minutes: 30, today: today, now: store.now, in: context
        ))
        try register(made.creationUndo(in: context))
        try move(made, to: 900)
        try register(made.undoably(.markDone, in: context) { made.markDone(at: store.now); return true })
        try register(made.undoably(.markNotDone, in: context) { made.reopen(); return true })
        try context.save()
        try register(try made.todo?.deleteUndoably(
            includingPlanned: true, today: today, now: store.now, in: context
        ))
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)

        for _ in 1...4 { manager.undo() }
        #expect(try store.fetch(FetchDescriptor<Block>()).map(\.startMinute) == [840])
        manager.undo()
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
        #expect(!manager.canUndo)

        for _ in 1...3 { manager.redo() }
        let block = try #require(try store.fetch(FetchDescriptor<Block>()).first)
        #expect(block.startMinute == 900)
        #expect(block.outcome == .done)
        for _ in 1...2 { manager.redo() }
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
        #expect(!manager.canRedo)
    }

    /// What the review, sync repair and Siri or an agent do isn't on the
    /// stack: ⌘Z after them is about the user's last own change, and leaves
    /// it when they changed the same block.
    @Test func othersWritesAreNotUndone() throws {
        let ticked = store.block(store.todo("Mine"), day: 0, startMinute: 600)
        try register(ticked.undoably(.markDone, in: context) { ticked.markDone(at: store.now); return true })
        let dropped = store.todo("Dropped elsewhere")
        store.block(dropped, day: 0, startMinute: 660)
        dropped.cancelledAt = store.now
        let planned = store.todo("Planned by Siri")
        try context.save()

        try SyncRepair.run(in: context)
        try planned.plan(on: store.day(1), startMinute: 600, minutes: 30, today: today, in: context)
        let blocks = try store.fetch(FetchDescriptor<Block>())
        var draft = ReviewDraft()
        draft.setChoice(.done(actualMinutes: 45), for: ticked)
        try DayReview.finish(
            day: today, blocks: blocks, draft: draft, targetDay: store.day(1), now: store.now, in: context
        )
        let states = blocks.map(\.state)
        #expect(manager.undoActionName == "Mark Done")

        manager.undo()

        #expect(blocks.map(\.state) == states)
        #expect(try store.fetch(FetchDescriptor<DayReview>()).count == 1)
        #expect(!manager.canUndo && !manager.canRedo)
        #expect(!context.hasChanges)
    }

    /// Nothing was saved, so nothing says a failing store works again.
    @Test func anUndoThatDoesNothingLeavesTheAlertQuiet() throws {
        let block = store.block(store.todo(), day: 0, startMinute: 600)
        try move(block, to: 720)
        block.move(toStartMinute: 900)
        try context.save()
        host.report()
        host.isPresented = false

        manager.undo()
        host.report()

        #expect(block.startMinute == 900)
        #expect(!host.isPresented)
    }

    /// The undo is made and stays pending, so Redo is offered all the same.
    @Test func anUndoThatFailsToSaveShowsTheAlertAndCanBeRedone() throws {
        let failing = try ReadOnlyStore {
            let todo = Todo(title: "Planned", backlogSortIndex: 0)
            $0.insert(todo)
            $0.insert(Block(todo: todo, day: CalendarDay(.now), startMinute: 600, plannedMinutes: 30))
        }
        defer { failing.remove() }
        let block = try #require(try failing.fetch(FetchDescriptor<Block>()).first)
        try register(
            block.undoably(.move, in: failing.context) { block.move(toStartMinute: 720) }, in: failing.context
        )

        manager.undo()
        #expect(block.startMinute == 600)
        #expect(host.isPresented)

        manager.redo()
        #expect(block.startMinute == 720)
        #expect(failing.context.hasChanges)
    }

    // MARK: A task's detail

    /// `TodoDetailView`'s Mark as Complete and Delete Task, on a manager that
    /// groups by event, as a window's does.
    func closing(_ manager: UndoManager) -> ClosingSave {
        ClosingSave(failures: host, logger: logger, undoManager: manager)
    }

    @Test(arguments: [false, true])
    func completeAndDeleteInATasksDetailCanBeUndone(deletes: Bool) throws {
        let manager = UndoManager()
        let id = store.todo("Call the bank").id
        try context.save()
        let todo = try #require(Todo.find(id, in: context))

        let acted = deletes
            ? closing(manager).delete(todo, includingPlanned: false, today: today, now: store.now, in: context)
            : closing(manager).complete(todo, today: today, now: store.now, in: context)
        #expect(acted)
        #expect(manager.undoActionName == (deletes ? "Delete" : "Complete"))

        manager.undo()
        #expect(try #require(Todo.find(id, in: context)).isPlannable(today: today))
        #expect(!context.hasChanges)
    }

    // Value: protects=a title still being typed as the task is deleted comes back with Undo; fails_when=Delete notes the task before its drafts are written; why_new=completeAndDeleteInATasksDetailCanBeUndone types nothing; seam=ClosingSave's commitDrafts stands in for the view's; no_claim=whether the confirmation takes the field's focus
    @Test(arguments: [false, true])
    func whatWasBeingTypedIsKeptByUndo(deletes: Bool) throws {
        let manager = UndoManager()
        let todo = store.todo("Call the bank")
        let id = todo.id
        try context.save()
        var closing = closing(manager)
        closing.commitDrafts = { todo.rename(to: "Call the bank about the card") }

        let acted = deletes
            ? closing.delete(todo, includingPlanned: false, today: today, now: store.now, in: context)
            : closing.complete(todo, today: today, now: store.now, in: context)
        #expect(acted)

        manager.undo()
        #expect(try #require(Todo.find(id, in: context)).title == "Call the bank about the card")
    }

    @Test func aRefusedCompleteInATasksDetailHasNothingToUndo() throws {
        let manager = UndoManager()
        let todo = store.todo()
        store.block(todo, day: 1)

        #expect(!closing(manager).complete(todo, today: today, now: store.now, in: context))
        #expect(!manager.canUndo)
    }

    /// The step outlives the sheet it was made in (Recently Completed), whose
    /// alert nobody would see.
    @Test func anUndoFailingAfterItsSheetClosedShowsOnTheWindow() throws {
        let failing = try ReadOnlyStore { $0.insert(Todo(title: "Backlog", backlogSortIndex: 0)) }
        defer { failing.remove() }
        let todo = try #require(try failing.fetch(FetchDescriptor<Todo>()).first)
        let failed = try #require(throws: BacklogUndo.SaveFailed.self) {
            try todo.completeUndoably(today: today, now: store.now, in: failing.context)
        }
        try register(failed.undo, in: failing.context)
        let window = SaveFailureHost()
        host.close(handingOverTo: window)

        manager.undo()

        #expect(todo.completedAt == nil)
        #expect(window.isPresented)
        #expect(!host.isPresented)
    }
}
