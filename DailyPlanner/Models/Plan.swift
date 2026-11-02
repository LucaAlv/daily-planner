import Foundation
import SwiftData

// Planning a todo onto a day. Lives apart from `Review.swift` (which also
// creates blocks, for the Tomorrow outcome) and `DebugSeed.swift`: the
// remove-debug-seed gate greps for a bare block initialiser call outside those
// two files and expects to find this one.

extension Todo {
    /// Open with no open block today or later: exactly the backlog's
    /// membership test, so a task can be planned iff the backlog lists it.
    func isPlannable(today: Date) -> Bool {
        isOpen && !hasOpenBlock(onOrAfter: today)
    }

    /// Plans this todo on `day` as a block of `minutes`: the length the caller
    /// resolved and placed `startMinute` with. Sets the estimate to `minutes`
    /// only when the todo has none, so one estimated elsewhere meanwhile is
    /// kept and the block still matches the slot that was shown.
    ///
    /// Returns nil and changes nothing when the todo isn't plannable on
    /// `today` (it already has an open block, e.g. from Review's Tomorrow, or
    /// it's closed), `day` isn't after `today` (a drop decoded just after
    /// midnight targets what is now today), `minutes` isn't positive, or the
    /// block wouldn't fit `0..<1440`. This re-check is the duplicate guard for
    /// a stale drop, a second window or a sync that landed meanwhile.
    ///
    /// Saves. On failure the block is removed and the estimate restored, so
    /// the todo stays in the backlog, and the error is rethrown.
    @discardableResult
    func plan(
        on day: Date, startMinute: Int, minutes: Int, today: Date, in context: ModelContext
    ) throws -> Block? {
        let calendar = Calendar.current
        let target = calendar.startOfDay(for: day)
        guard isPlannable(today: today), target > calendar.startOfDay(for: today),
              // Subtracted, not added: a corrupt synced estimate can be huge.
              minutes > 0, startMinute >= 0, minutes <= 24 * 60 - startMinute
        else { return nil }

        let previousEstimate = estimateMinutes
        let block = Block(todo: self, day: target, startMinute: startMinute, plannedMinutes: minutes)
        context.insert(block)
        if estimateMinutes == nil { estimateMinutes = minutes }
        do {
            try context.save()
        } catch {
            // Out of the relationship too: an unsaved insert deleted from the
            // context can otherwise stay in `blocks`, and the todo would keep
            // looking planned.
            blocks?.removeAll { $0 === block }
            context.delete(block)
            estimateMinutes = previousEstimate
            throw error
        }
        return block
    }
}

extension Block {
    /// The blocks that count as committed work on `day`: those with a todo that
    /// are done, or open with the todo still open, timed and anytime alike.
    /// Moved, backlog and dropped blocks (the task lives elsewhere now),
    /// unknown outcomes, blocks without a todo (CloudKit can deliver a block
    /// before its todo) and open blocks of a todo finished or dropped some
    /// other way (a tick on Today, another device) don't.
    static func committed(on day: Date, from blocks: [Block]) -> [Block] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        return blocks
            .filter { $0.isCommittedWork && calendar.startOfDay(for: $0.day) == start }
            .sorted { ($0.startMinute ?? 0, $0.id.uuidString) < ($1.startMinute ?? 0, $1.id.uuidString) }
    }

    /// Done, or open on a todo that is still open: what a day's plan shows.
    /// Derived rather than cleaned up, so it holds however the todo closed.
    var isCommittedWork: Bool {
        guard let todo else { return false }
        return outcome == .done || (isOpen && todo.isOpen)
    }

    /// Takes an open block off a future day by deleting it: it never happened,
    /// so there's no outcome to record, and its todo returns to the backlog by
    /// derivation. Review can't do this, since it excludes future days.
    ///
    /// Returns false and changes nothing for a block that is closed or on
    /// `today` or earlier. Saves. On failure the error is rethrown with the
    /// removal still pending in memory, as Today and Backlog leave a failed
    /// save: the block is out of the plan either way, and the next save
    /// retries it. Never `rollback()`, which would also discard every other
    /// pending edit in the shared context (see `plan`).
    @discardableResult
    func removeFromPlan(today: Date, in context: ModelContext) throws -> Bool {
        let calendar = Calendar.current
        guard isOpen, calendar.startOfDay(for: day) > calendar.startOfDay(for: today) else { return false }
        // Out of the relationship first: `Todo.hasOpenBlock` reads it, and an
        // unsaved delete can otherwise stay in `blocks`.
        todo?.blocks?.removeAll { $0 === self }
        context.delete(self)
        try context.save()
        return true
    }
}
