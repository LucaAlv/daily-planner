import Foundation
import os
import SwiftData

/// `SyncRepair`'s rule for goals: a closed goal holds no open work. One
/// device closes a goal while another adds a task or a sub-goal to it, or
/// opens one of its tasks again, and after sync the open one sits on the
/// closed goal. It goes where closing sends open work (`Goal.markClosed`),
/// followed until an open goal is reached.
///
/// The trail, and where it waits, is `Goal.openWorkEnd`, which a reopened task
/// follows too (`Todo.leaveClosedGoal`). It's decided from synced fields alone,
/// with no clock and no memory, so every device comes to the same answer once
/// it has the same records.
nonisolated extension SyncRepair {
    private static let goalsLogger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "SyncRepair")

    /// Moves and saves; the last step of `run`. Returns how many tasks and
    /// goals it moved. From the open side, since open tasks and goals are few
    /// and closed ones grow with the years.
    ///
    /// On failure each move is taken back before the error is rethrown:
    /// `rollback()` alone leaves the new goal on the task in memory, and the
    /// task's next edit would save it.
    static func moveOpenWorkOffClosedGoals(in context: ModelContext) throws -> Int {
        var takeBack: [() -> Void] = []
        do {
            for todo in try context.fetch(Todo.openDescriptor) {
                guard let goal = todo.goal, !goal.isOpen, let end = try goal.openWorkEnd(in: context) else { continue }
                todo.goal = end.goal
                takeBack.append { todo.goal = goal }
            }
            for child in try context.fetch(FetchDescriptor<Goal>(predicate: #Predicate { $0.outcomeRaw == nil })) {
                guard let goal = child.parent, !goal.isOpen, let end = try goal.openWorkEnd(in: context) else { continue }
                // One that can't be its parent (a loop in synced data) is none.
                child.parent = end.goal.flatMap { child.accepts(parent: $0) ? $0 : nil }
                takeBack.append { child.parent = goal }
            }
            guard !takeBack.isEmpty else { return 0 }
            try context.save()
        } catch {
            for undo in takeBack.reversed() { undo() }
            throw error
        }
        goalsLogger.info("Moved \(takeBack.count, privacy: .public) open tasks and goals off closed goals")
        return takeBack.count
    }
}

nonisolated extension Goal {
    /// Where a goal's open work goes: an open goal, or none.
    struct OpenWorkEnd {
        var goal: Goal?
    }

    /// Where the goal's open work goes: itself while it's open, else where
    /// closing sent it (`markClosed`), followed until an open goal is reached.
    ///
    /// Nil to wait, leaving the work where it is, when a step of the trail
    /// isn't in the store but may still be on its way: sync delivers records
    /// in any order, and work sent to the wrong goal looks like any other work
    /// of that goal, so nothing could correct it later. Once the step arrives,
    /// `SyncRepair` moves what waited.
    /// - **A goal continues it:** that goal, whatever the outcome says
    ///   (`effectiveOutcome`).
    /// - **Continued, and no goal continues it:** waits. Deleting a
    ///   continuation drops the goal before it (`delete`), so a goal that
    ///   still reads as continued has one.
    /// - **Sent back, and no parent:** waits. Only a goal with one can be.
    /// - **Achieved, and no parent:** no goal. Most such goals never had one,
    ///   and one that isn't here yet can't be told from none.
    /// - **An outcome from a newer build:** waits, so nothing moves.
    func openWorkEnd(in context: ModelContext) throws -> OpenWorkEnd? {
        var seen: Set<PersistentIdentifier> = []
        var current = self
        while !current.isOpen {
            // A loop in synced data leads nowhere.
            guard seen.insert(current.persistentModelID).inserted else { return OpenWorkEnd(goal: nil) }
            guard let outcome = current.outcome else { return nil }
            // Whatever the outcome: one that synced over the Continue doesn't
            // take the work back from the goal that has it (`effectiveOutcome`).
            if let next = try current.openWorkContinuation(in: context) {
                current = next
                continue
            }
            switch outcome {
            case .continued:
                return nil
            case .returned:
                guard let parent = current.parent else { return nil }
                current = parent
            case .achieved:
                guard let parent = current.parent else { return OpenWorkEnd(goal: nil) }
                current = parent
            case .dropped:
                return OpenWorkEnd(goal: nil)
            }
        }
        return OpenWorkEnd(goal: current)
    }

    /// The goal that continues this one. Two can (each device continued it),
    /// so in an order every device agrees on: an open one first, which holds
    /// the work now, then the first made, then by id. Never a copy a merge
    /// earlier in the run deleted, not saved yet.
    private func openWorkContinuation(in context: ModelContext) throws -> Goal? {
        let own: UUID? = id
        return try context.fetch(FetchDescriptor<Goal>(predicate: #Predicate { $0.continuesID == own }))
            .filter { !$0.isDeleted }
            .min { lhs, rhs in
                if lhs.isOpen != rhs.isOpen { return lhs.isOpen }
                return (lhs.createdAt, lhs.id) < (rhs.createdAt, rhs.id)
            }
    }
}
