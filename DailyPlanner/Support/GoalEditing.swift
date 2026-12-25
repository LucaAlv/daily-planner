import os
import SwiftData
import SwiftUI

/// The edits a goal's page and Plan's goals page make to a goal, each saved at
/// once so it survives the app being killed right after. A failed save keeps
/// the change in memory, where the next save retries it, and shows the
/// window's alert, which stays up when the edit closes its screen (Delete, or
/// a draft saved on the way back). Kept out of the views so tests can drive it.
struct GoalEditing {
    let context: ModelContext
    let failures: SaveFailureHost
    let logger: Logger
    /// Close's, Reopen's and Remove from Goal's.
    var animation: Animation?

    /// See `Goal.rename`: a blank title changes nothing.
    func rename(_ goal: Goal, to title: String) {
        guard !goal.isGone, title != goal.title else { return }
        goal.rename(to: title)
        save("a goal's title")
    }

    /// Untouched notes save nothing: the page commits them as it closes, and
    /// would report another screen's change that already failed to save.
    func setNotes(_ notes: String, of goal: Goal) {
        guard !goal.isGone, notes != goal.notes else { return }
        goal.notes = notes
        save("a goal's notes")
    }

    /// Part of: see `Goal.setParent`.
    func setParent(_ parent: Goal?, of goal: Goal) {
        guard !goal.isGone, parent !== goal.parent else { return }
        goal.setParent(parent)
        save("a goal's parent")
    }

    /// See `Goal.close`.
    func close(_ goal: Goal, _ outcome: Goal.Outcome, continuingAt nextStart: CalendarDay?, now: Date) {
        act("Closing a goal") {
            try withAnimation(animation) {
                try goal.close(outcome, continuingAt: nextStart, now: now, in: context) != .refused
            }
        }
    }

    /// See `Goal.reopen`.
    func reopen(_ goal: Goal) {
        act("Reopening a goal") {
            try withAnimation(animation) { try goal.reopen(in: context) }
        }
    }

    /// See `Goal.delete`. `WhileStored` closes the goal's page once it's gone,
    /// also while the delete is pending after a failed save.
    func delete(_ goal: Goal, now: Date) {
        act("Deleting a goal") { try goal.delete(now: now, in: context) != .refused }
    }

    /// Remove from Goal: the task stays, without a goal.
    func remove(_ todo: Todo) {
        withAnimation(animation) { _ = todo.setGoal(nil) }
        save("a task's removal from its goal")
    }

    /// Add from Backlog's Add, which closes its sheet as it saves: `failures`
    /// is the sheet's then, handed to the window once the sheet has closed.
    func add(_ todos: [Todo], to goal: Goal) {
        for todo in todos { todo.setGoal(goal) }
        save("tasks added to a goal")
    }

    /// Plan's Add Task, for a title still typed as its field leaves the screen.
    /// Quick entry's line by the field would go unseen, so a failed save
    /// keeps the task, as any other edit here, under the window's alert. A
    /// blank title adds nothing.
    func addTask(titled title: String, to goal: Goal) {
        act("Adding a goal's typed task") {
            try Todo.capture(title: title, goal: goal, keepsUnsaved: true, in: context) != nil
        }
    }

    private func save(_ what: String) {
        failures.save(context, logger: logger, what)
    }

    /// Runs a model call that saves; false from it means refused, which saved
    /// nothing and says nothing about whether the store works.
    private func act(_ what: String, _ body: () throws -> Bool) {
        do {
            if try body() { failures.succeeded() }
        } catch {
            logger.error("\(what, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            failures.report()
        }
    }
}
