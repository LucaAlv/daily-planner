import os
import SwiftData
import SwiftUI

/// The block edits Today and tomorrow's timeline share: each is animated, then
/// saved explicitly so it survives the app being killed right after. The store
/// is local, so a failed save is logged and the change stays in memory.
struct BlockEditing {
    let context: ModelContext
    let reduceMotion: Bool
    let logger: Logger

    /// Ticks a block done, or reopens it.
    func toggle(_ block: Block, at date: Date) {
        commit("tick", animation: TimelineStyle.tickAnimation) {
            if block.outcome == .done {
                block.reopen()
            } else {
                block.markDone(at: date)
            }
            return true
        }
    }

    func move(_ block: Block, to start: Int) -> Bool {
        commit("move", animation: TimelineStyle.dropAnimation) { block.move(toStartMinute: start) }
    }

    func resize(_ block: Block, to minutes: Int) -> Bool {
        commit("resize", animation: TimelineStyle.dropAnimation) { block.resize(toMinutes: minutes) }
    }

    /// Plans a todo on a day (see `Todo.plan`), which saves itself. Returns
    /// whether it created a block: a failed save is logged and leaves nothing
    /// behind, so the todo stays in the backlog.
    @discardableResult
    func plan(_ todo: Todo, on day: Date, startMinute: Int, minutes: Int, today: Date) -> Bool {
        do {
            return try withAnimation(animation(TimelineStyle.dropAnimation)) {
                try todo.plan(on: day, startMinute: startMinute, minutes: minutes, today: today, in: context)
            } != nil
        } catch {
            logger.error("Saving a planned block failed: \(error.localizedDescription)")
            return false
        }
    }

    /// Takes an open block off the plan (see `Block.removeFromPlan`), which
    /// saves itself. Returns whether it was removed: a failed save is logged
    /// and the removal stays pending, like the other edits here.
    @discardableResult
    func remove(_ block: Block, today: Date, now: Date) -> Bool {
        do {
            return try withAnimation(animation(TimelineStyle.dropAnimation)) {
                try block.removeFromPlan(today: today, now: now, in: context)
            }
        } catch {
            logger.error("Saving a block removal failed: \(error.localizedDescription)")
            return true
        }
    }

    /// Applies `change` animated and saves it, unless it reports no change.
    /// Returns whether it changed anything.
    @discardableResult
    private func commit(_ name: String, animation: Animation, _ change: () -> Bool) -> Bool {
        guard withAnimation(self.animation(animation), change) else { return false }
        do {
            try context.save()
        } catch {
            logger.error("Saving a block \(name, privacy: .public) failed: \(error.localizedDescription)")
        }
        return true
    }

    private func animation(_ animation: Animation) -> Animation {
        reduceMotion ? TimelineStyle.reducedTickAnimation : animation
    }
}
