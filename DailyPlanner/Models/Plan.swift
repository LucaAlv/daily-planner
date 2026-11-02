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
    /// it's closed), `day` is before `today`, `minutes` isn't positive, or the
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
        guard isPlannable(today: today), target >= calendar.startOfDay(for: today),
              minutes > 0, startMinute >= 0, startMinute + minutes <= 24 * 60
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
    /// are open or done, timed and anytime alike. Moved, backlog and dropped
    /// blocks (the task lives elsewhere now), unknown outcomes and blocks
    /// without a todo (CloudKit can deliver a block before its todo) don't.
    static func committed(on day: Date, from blocks: [Block]) -> [Block] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        return blocks
            .filter {
                $0.todo != nil && ($0.isOpen || $0.outcome == .done)
                    && calendar.startOfDay(for: $0.day) == start
            }
            .sorted { ($0.startMinute ?? 0, $0.id.uuidString) < ($1.startMinute ?? 0, $1.id.uuidString) }
    }

    /// Takes an open block off a future day by deleting it: it never happened,
    /// so there's no outcome to record, and its todo returns to the backlog by
    /// derivation. Review can't do this, since it excludes future days.
    ///
    /// Returns false and changes nothing for a block that is closed or on
    /// `today` or earlier. Saves. On failure the context is rolled back and the
    /// error rethrown, so the block is still there.
    @discardableResult
    func removeFromPlan(today: Date, in context: ModelContext) throws -> Bool {
        let calendar = Calendar.current
        guard isOpen, calendar.startOfDay(for: day) > calendar.startOfDay(for: today) else { return false }
        context.delete(self)
        do {
            try context.save()
        } catch {
            context.rollback()
            // The first fetch after a rollback misses the restored block;
            // taking it here keeps the next one (a view's `@Query`) accurate.
            _ = try? context.fetch(FetchDescriptor<Block>())
            throw error
        }
        return true
    }
}
