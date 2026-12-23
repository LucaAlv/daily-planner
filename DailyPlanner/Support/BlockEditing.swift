import os
import SwiftData
import SwiftUI

/// The block edits Today and tomorrow's timeline share: each is animated, then
/// saved explicitly so it survives the app being killed right after. A failed
/// save keeps the change in memory, where the next save retries it, and shows
/// the window's alert.
///
/// Each goes on the window's undo stack (`UndoStep`), also when its save
/// failed, since the change was made. The actions Siri, Shortcuts and agents
/// run don't come through here (`PlannerActions`), so they never do.
///
/// Kept out of the views so tests can drive it; the views make one with the
/// timeline's animations (`init(context:undoManager:failures:reduceMotion:logger:)`).
struct BlockEditing {
    let context: ModelContext
    /// The window's; nil offers no undo.
    let undoManager: UndoManager?
    /// The window's alert, for an edit or an undo that fails to save: Plan's
    /// Remove from … closes its screen, and ⌘Z also works from another tab.
    let failures: SaveFailureHost
    let logger: Logger
    /// A tick's.
    let tickAnimation: Animation
    /// Every other edit's, and an undo's.
    let dropAnimation: Animation
    /// Runs after a move or resize that changed the block.
    var onReschedule: () -> Void = {}

    /// Ticks a block done, or reopens it.
    func toggle(_ block: Block, at date: Date) {
        // Before the first read: a deleted block's values can trap.
        guard !block.isGone else { return }
        let action: BlockEdit.Action = block.outcome == .done ? .markNotDone : .markDone
        commit("tick", action, block, animation: tickAnimation) {
            if block.outcome == .done {
                block.reopen()
            } else {
                block.markDone(at: date)
            }
            return true
        }
    }

    /// Every move and resize, by drag, key or VoiceOver, on either tab, comes
    /// through here, so the move-and-resize tip can retire with `onReschedule`.
    func move(_ block: Block, to start: Int) -> Bool {
        rescheduled(commit("move", .move, block, animation: dropAnimation) { block.move(toStartMinute: start) })
    }

    func resize(_ block: Block, to minutes: Int) -> Bool {
        rescheduled(commit("resize", .resize, block, animation: dropAnimation) { block.resize(toMinutes: minutes) })
    }

    /// Whether a move or resize changed the block. An unsaved change counts:
    /// the user still did it.
    private func rescheduled(_ result: EditResult) -> Bool {
        if result.changed { onReschedule() }
        return result.changed
    }

    /// Takes an open timed block off the timeline into the Anytime strip
    /// (see `Block.makeAnytime`).
    func makeAnytime(_ block: Block) -> EditResult {
        commit("move to anytime", .moveToAnytime, block, animation: dropAnimation) { block.makeAnytime() }
    }

    /// Gives an open anytime block a start (see `Block.makeTimed`).
    func makeTimed(_ block: Block, at start: Int) -> EditResult {
        commit("move to timeline", .moveToTimeline, block, animation: dropAnimation) {
            block.makeTimed(atStartMinute: start)
        }
    }

    /// Moves an open anytime block to another day, at `start` or still
    /// anytime when nil (see `Block.moveAnytime`).
    func moveAnytime(_ block: Block, to day: CalendarDay, at start: Int?, today: CalendarDay, now: Date) -> EditResult {
        commit("move to another day", .moveToAnotherDay, block, animation: dropAnimation) {
            block.moveAnytime(to: day, startMinute: start, today: today, now: now)
        }
    }

    /// Plans a todo on a day (see `Todo.plan`), which saves itself; a nil
    /// start plans an anytime block. Returns the new block's id, or nil when
    /// none was created: a failed save is logged and leaves nothing behind,
    /// so the todo stays in the backlog. No alert: it says the app keeps
    /// trying, and there's no change left to save.
    @discardableResult
    func plan(_ todo: Todo, on day: CalendarDay, startMinute: Int?, minutes: Int, today: CalendarDay) -> UUID? {
        do {
            let undo = try withAnimation(dropAnimation) {
                try todo.planUndoably(on: day, startMinute: startMinute, minutes: minutes, today: today, in: context)
            }
            register(undo)
            return undo?.blockID
        } catch {
            logFailure("plan", Self.describe(todo: todo, day: day, start: startMinute, minutes: minutes), error)
            return nil
        }
    }

    /// Takes an open block off the plan (see `Block.removeFromPlan`), which
    /// saves itself. `.unchanged` when it couldn't be removed; after a failed
    /// save the removal stays pending (`.unsaved`), like the other edits here.
    @discardableResult
    func remove(_ block: Block, today: CalendarDay, now: Date) -> EditResult {
        guard !block.isGone else { return .unchanged }
        // Read first: a deleted block can't be asked afterwards.
        let description = Self.describe(block)
        let undo = block.removalUndo(in: context)
        do {
            let removed = try withAnimation(dropAnimation) {
                try block.removeFromPlan(today: today, now: now, in: context)
            }
            guard removed else { return .unchanged }
            register(undo)
            failures.succeeded()
            return .saved
        } catch {
            // Removed all the same, only not saved yet.
            register(undo)
            logFailure("removal", description, error)
            failures.report()
            return .unsaved
        }
    }

    /// Puts a task just made on the timeline (`Todo.createPlanned`) on the
    /// undo stack.
    func registerCreation(of block: Block) {
        register(block.creationUndo(in: context))
    }

    /// Applies `change` animated and saves it, unless it reports no change or
    /// the block was deleted meanwhile (by another window or device, under a
    /// drag or a menu).
    @discardableResult
    private func commit(
        _ name: String, _ action: BlockEdit.Action, _ block: Block, animation: Animation, _ change: () -> Bool
    ) -> EditResult {
        guard !block.isGone,
              let undo = block.undoably(action, in: context, { withAnimation(animation, change) })
        else { return .unchanged }
        register(undo)
        do {
            try context.save()
            failures.succeeded()
            return .saved
        } catch {
            logFailure(name, Self.describe(block), error)
            failures.report()
            return .unsaved
        }
    }

    private func register(_ undo: (any UndoStep)?) {
        guard let undo, let undoManager else { return }
        undo.register(
            on: undoManager, in: context, animation: dropAnimation, failures: failures.binding, logger: logger
        )
    }

    /// The operation, which block, and the error's domain and code, all
    /// public so a sysdiagnose can say what failed; never a title.
    private func logFailure(_ operation: String, _ description: String, _ error: any Error) {
        let error = error as NSError
        logger.error("""
            Saving a block \(operation, privacy: .public) failed: \(description, privacy: .public), \
            \(error.domain, privacy: .public) \(error.code, privacy: .public)
            """)
    }

    private static func describe(_ block: Block) -> String {
        "block \(block.id.uuidString) on \(dayLabel(block.day)), "
            + "start \(block.startMinute.map(String.init) ?? "anytime"), \(block.plannedMinutes) min"
    }

    private static func describe(todo: Todo, day: CalendarDay, start: Int?, minutes: Int) -> String {
        "new block of todo \(todo.id.uuidString) on \(dayLabel(day)), "
            + "start \(start.map(String.init) ?? "anytime"), \(minutes) min"
    }

    private static func dayLabel(_ day: CalendarDay) -> String {
        day.description
    }
}
