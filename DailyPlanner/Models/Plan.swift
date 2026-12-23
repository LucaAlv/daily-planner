import Foundation
import SwiftData

// Planning a todo onto a day: how a task gets its first block. `Review.swift`
// also creates blocks, but only by carrying one forward for the Tomorrow outcome.

extension Todo {
    /// Open with no open block today or later: exactly the backlog's
    /// membership test, so a task can be planned iff the backlog lists it.
    func isPlannable(today: CalendarDay) -> Bool {
        isOpen && !hasOpenBlock(onOrAfter: today)
    }

    /// Plans this todo on `day` as a block of `minutes`: the length the caller
    /// resolved and placed `startMinute` with. A nil start plans an anytime
    /// block: committed to the day, with no time. Sets the estimate to `minutes`
    /// only when the todo has none, so one estimated elsewhere meanwhile is
    /// kept and the block still matches the slot that was shown.
    ///
    /// Returns nil and changes nothing when the todo isn't plannable on
    /// `today` (it already has an open block, e.g. from Review's Tomorrow, or
    /// it's closed), it was deleted meanwhile, `day` is before `today` (a drop decoded after midnight
    /// that targets what is now yesterday), `minutes` isn't positive, or the
    /// block wouldn't fit `0..<TimelineHours.latestMinute` (an anytime
    /// block: `minutes` is over a day). A timed block may run past midnight into the night after, up to
    /// `TimelineHours.latestMinute`. The start isn't checked against now: a drop may put a block on
    /// today in the past, to record something already done, and Add to Today
    /// places after now itself (`BlockDrag.placementBounds`). This re-check is the duplicate guard for
    /// a stale drop, a second window or a sync that landed meanwhile.
    ///
    /// Clears `preferredDay` when `day` is on or after it.
    ///
    /// Saves. On failure the block is removed and the estimate and preferred
    /// day restored, so the todo stays in the backlog, and the error is rethrown.
    @discardableResult
    func plan(
        on day: CalendarDay, startMinute: Int?, minutes: Int, today: CalendarDay, in context: ModelContext
    ) throws -> Block? {
        guard !isGone, isPlannable(today: today), day >= today, minutes > 0 else { return nil }
        if let startMinute {
            // Subtracted, not added: a corrupt synced estimate can be huge.
            guard startMinute >= 0, minutes <= TimelineHours.latestMinute - startMinute else { return nil }
        } else {
            guard minutes <= 24 * 60 else { return nil }
        }

        let previousEstimate = estimateMinutes
        let previousPreferred = preferredDay
        let block = Block(todo: self, day: day, startMinute: startMinute, plannedMinutes: minutes)
        context.insert(block)
        if estimateMinutes == nil { estimateMinutes = minutes }
        // Planned on or after the day it was marked for: the mark is answered.
        if let preferred = preferredDay, day >= preferred { preferredDay = nil }
        do {
            try context.save()
        } catch {
            // Out of the relationship too: an unsaved insert deleted from the
            // context can otherwise stay in `blocks`, and the todo would keep
            // looking planned.
            blocks?.removeAll { $0 === block }
            context.delete(block)
            estimateMinutes = previousEstimate
            preferredDay = previousPreferred
            throw error
        }
        return block
    }
}

extension Todo {
    /// A new task planned straight onto `day` at `startMinute` for `minutes`:
    /// a hold or a drag on empty timeline space, which skips the backlog. Its
    /// estimate is `estimateMinutes`, `minutes` when nil: a block cut short at
    /// midnight keeps the length that was picked as the estimate. The task
    /// and its block are saved together, so a failed save leaves neither
    /// behind.
    ///
    /// With `done`, it logs work already done instead (`logDefault`): the
    /// block is done, its actual time is `minutes`, and it was completed at
    /// its end, or at `now` for one still running. That decides it, so it
    /// isn't missed and needs no review.
    ///
    /// Returns nil and writes nothing for an empty title, a day before
    /// `today` (`plan` refuses those too), a length that isn't positive, or a
    /// block ending past `TimelineHours.latestMinute`. A log also needs `day`
    /// to be `today` and `startMinute` before now's minute on it: a sheet
    /// left open past midnight, or a clock moved back meanwhile, can't log
    /// work that hasn't started.
    @discardableResult
    static func createPlanned(
        title rawTitle: String, on day: CalendarDay, startMinute: Int, minutes: Int, estimateMinutes: Int? = nil,
        today: CalendarDay, done: Bool = false, now: Date, calendar: Calendar = .current, in context: ModelContext
    ) throws -> Block? {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, day >= today, minutes > 0,
              startMinute >= 0, minutes <= TimelineHours.latestMinute - startMinute
        else { return nil }
        if done {
            guard day == today, let nowMinute = TimelineGeometry.minute(of: now, on: day, calendar: calendar),
                  startMinute < nowMinute
            else { return nil }
        }

        // Ordered as a capture is, so the task sits last if it ever returns
        // to the backlog (Review's Backlog, Remove from the plan).
        var highestOpen = openDescriptor
        highestOpen.sortBy = [SortDescriptor(\.backlogSortIndex, order: .reverse)]
        highestOpen.fetchLimit = 1
        let sortIndex = try context.fetch(highestOpen).first.map { $0.backlogSortIndex + 1 } ?? 0

        let todo = Todo(title: title, estimateMinutes: max(estimateMinutes ?? minutes, minutes), backlogSortIndex: sortIndex)
        context.insert(todo)
        let block = Block(todo: todo, day: day, startMinute: startMinute, plannedMinutes: minutes)
        context.insert(block)
        if done {
            let end = TimelineGeometry.instant(minute: startMinute + minutes, on: day, calendar: calendar)
            block.markDone(at: min(end, now))
            block.actualMinutes = minutes
        }
        do {
            try context.save()
        } catch {
            context.delete(block)
            context.delete(todo)
            throw error
        }
        return block
    }

    /// Whether a new task at `startMinute` for `minutes` on `day` offers a
    /// Done toggle that logs it as work already done, and what the toggle
    /// starts at: nil offers none, for a day other than `today`, a clock
    /// behind the day, or a slot starting at or after now's minute. Else
    /// true when the slot ends at or before the first grid line at or after
    /// now (9:30 – 10:00 dragged at 9:58 is done), false for one still
    /// running past it. Decided once, when the slot is made: the sheet's
    /// chips and the clock don't change it afterwards.
    ///
    /// `today` is the caller's: the Timeline's `DayClock.timelineToday`, so
    /// the night after midnight still logs on the evening's day. Plan's
    /// planning page offers no toggle at all.
    static func logDefault(
        day: CalendarDay, startMinute: Int, minutes: Int, today: CalendarDay, now: Date,
        calendar: Calendar = .current
    ) -> Bool? {
        guard day == today, let nowMinute = TimelineGeometry.minute(of: now, on: day, calendar: calendar),
              startMinute < nowMinute
        else { return nil }
        return startMinute + minutes <= BlockDrag.firstLine(atOrAfter: nowMinute)
    }
}

nonisolated extension DayBlock {
    /// The blocks that count as committed work on `day`: those with a todo that
    /// are open or done, timed and anytime alike. Moved, backlog and dropped
    /// blocks (the task lives elsewhere now), unknown outcomes and blocks
    /// without a todo (CloudKit can deliver a block before its todo) don't.
    /// An open block of a completed todo counts: Review's Tomorrow plans one
    /// on purpose for a task done once that needs more work.
    static func committed(on day: CalendarDay, from blocks: [Self]) -> [Self] {
        blocks
            .filter { $0.todo != nil && ($0.isOpen || $0.outcome == .done) && $0.day == day }
            .sorted { ($0.startMinute ?? 0, $0.id.uuidString) < ($1.startMinute ?? 0, $1.id.uuidString) }
    }
}

extension Block {
    /// Takes an open block off the plan by deleting it: it never happened, so
    /// there's no outcome to record, and an open todo returns to the backlog
    /// by derivation. A completed todo stays completed and so in no list: the
    /// block was a leftover session of a finished task (review-lifecycle D2).
    /// For a block on a later day, a timed block on today that starts at or
    /// after `now`'s minute, or an anytime block on today, which isn't missed until
    /// the day ends. One that has started, or was missed, goes through the
    /// review instead, so the miss counts.
    ///
    /// Returns false and changes nothing for a block that is closed, on an
    /// earlier day, on today and started before `now`'s minute, or on today while `now`
    /// isn't (a clock not yet refreshed after midnight). Saves. On
    /// failure the error is rethrown with the removal still pending in
    /// memory, as Today and Backlog leave a failed save: the block is out of
    /// the plan either way, and the next save retries it. Never `rollback()`, which would also discard every other
    /// pending edit in the shared context (see `plan`).
    @discardableResult
    func removeFromPlan(today: CalendarDay, now: Date, in context: ModelContext) throws -> Bool {
        guard isRemovableFromPlan(today: today, now: now) else { return false }
        // Out of the relationship first: `Todo.hasOpenBlock` reads it, and an
        // unsaved delete can otherwise stay in `blocks`.
        todo?.blocks?.removeAll { $0 === self }
        context.delete(self)
        try context.save()
        return true
    }

    /// Whether `removeFromPlan` would take this block off: open, and on a day
    /// after `today`, or on today while `now` is too, and anytime or starting
    /// at or after `now`'s minute: a block that starts this minute hasn't
    /// started yet. With `today` stale after midnight, yesterday's
    /// anytime block stays put, so it still reaches the review.
    func isRemovableFromPlan(today: CalendarDay, now: Date, calendar: Calendar = .current) -> Bool {
        guard isOpen else { return false }
        if day > today { return true }
        // Now on today itself: Plan and Review turn at midnight, not at the
        // timeline's day start.
        guard day == today, CalendarDay(now, calendar: calendar) == today,
              let nowMinute = TimelineGeometry.minute(of: now, on: today, calendar: calendar)
        else { return false }
        guard let startMinute else { return true }
        return startMinute >= nowMinute
    }

    /// Whether nothing of this block has happened yet: open, and anytime on
    /// `today` or later, or starting at or after `now`'s minute. Unlike
    /// `isRemovableFromPlan`, for the Timeline's today
    /// (`DayClock.timelineToday`): the night after midnight still belongs to
    /// it, so at 00:30 its 1:00 block and its anytime ones are still ahead.
    func isAhead(today: CalendarDay, now: Date, calendar: Calendar = .current) -> Bool {
        guard isOpen, day >= today else { return false }
        // Nil: `now` is before this day, or the clock is behind.
        guard let nowMinute = TimelineGeometry.minute(of: now, on: day, calendar: calendar) else { return day > today }
        guard let startMinute else { return true }
        return startMinute >= nowMinute
    }
}

nonisolated extension DayBlock {
    /// The capacity of `day`'s plan, as Plan's bar and the "Your plan"
    /// summary show it, so the two agree. Free time is the working hours
    /// within `timeline` (the Settings range, unwidened) minus `busy`.
    ///
    /// On today it counts from now: only open blocks count, and of a timed
    /// one only what's still ahead, since done blocks are work already
    /// behind. On another day every committed block counts, done ones too.
    /// Moved, backlog and dropped blocks live elsewhere
    /// (`committed(on:from:)`). With `today` stale after midnight, today is
    /// counted as another day.
    static func capacity(
        on day: CalendarDay, from blocks: [Self], today: CalendarDay, now: Date, timeline: TimelineHours,
        working: WorkingHours, busy: [Range<Int>], calendar: Calendar = .current
    ) -> DayCapacity {
        let nowMinute = day == today && CalendarDay(now, calendar: calendar) == today
            ? TimelineGeometry.minute(of: now, calendar: calendar) : nil
        let planned = committed(on: day, from: blocks)
            .filter { nowMinute == nil || $0.isOpen }
            .map { block in block.minuteSpan.map(DayCapacity.Planned.timed) ?? .anytime(block.plannedMinutes) }
        return DayCapacity(planned: planned, counting: working.counted(within: timeline), busy: busy, from: nowMinute)
    }
}

extension Block {
    /// Moves an open anytime block to `target`: at `startMinute`, or still
    /// anytime when nil. The block, its id and its length stay, so it's the
    /// same plan on another day, as Review's Tomorrow moves a later one.
    /// Clears the task's `preferredDay` when `target` is on or after it, as
    /// `Todo.plan` does.
    ///
    /// `today` is the later of the page's and the clock's own, so a row from
    /// last night goes through the review even while the page's date lags
    /// just after midnight.
    ///
    /// Returns false and changes nothing when the block isn't open, anytime
    /// and ahead (`isAhead`), `target` is its own day or before `today`, the
    /// task has another open block on `target` (`SyncRepair.mergeSameDayPlans`
    /// would delete one of the two), or it wouldn't fit between `startMinute`
    /// and `TimelineHours.latestMinute`. The start isn't checked against now:
    /// the caller places it (`PlanDrop.start`).
    @discardableResult
    func moveAnytime(
        to target: CalendarDay, startMinute: Int?, today: CalendarDay, now: Date, calendar: Calendar = .current
    ) -> Bool {
        guard isAnytime, isAhead(today: today, now: now, calendar: calendar), target != day, target >= today,
              !(todo?.blocks ?? []).contains(where: { $0 !== self && $0.isOpen && $0.day == target })
        else { return false }
        if let startMinute {
            guard startMinute >= 0,
                  BlockLength.end(start: startMinute, minutes: plannedMinutes) <= TimelineHours.latestMinute
            else { return false }
        }
        day = target
        self.startMinute = startMinute
        if let preferred = todo?.preferredDay, target >= preferred { todo?.preferredDay = nil }
        return true
    }
}
