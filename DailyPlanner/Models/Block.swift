import Foundation
import SwiftData

/// One placement of a todo on a specific day. Rescheduling to another day
/// creates a new block instead of editing the old one, so past days stay
/// intact for review stats. Within its day, an open block is moved and
/// resized in place. The one exception: Review's carry moves an open block
/// on a later day to an earlier one (the morning gate's "Today" on a task
/// already planned tomorrow), since it has no history yet.
@Model
final class Block {
    enum Outcome: String {
        case done
        /// Rescheduled to another day during review.
        case moved
        /// Sent back to the backlog during review.
        case backlog
        case dropped
    }

    var id: UUID = UUID()
    /// The calendar day this block belongs to, as a `CalendarDay` number.
    /// Read and set it through `day`; predicates compare the number.
    var dayNumber: Int = 0
    /// Minutes after the day's midnight; nil means "anytime" on that day.
    /// 1440 and more are the night after, which still belongs to the day
    /// (`TimelineHours`): 1470 is 00:30 the next morning.
    var startMinute: Int?
    var plannedMinutes: Int = 30
    /// Raw `Outcome`; nil while the block is still open.
    var outcomeRaw: String?
    /// Entered during review, since overlapping blocks make timestamps unreliable.
    /// A done block's confirmed time, or the effort on a moved or backlog
    /// block marked Worked on It (its planned length). Other blocks have none.
    var actualMinutes: Int?
    var completedAt: Date?
    /// Where Review's Tomorrow outcome carried a moved block, as a
    /// `CalendarDay` number: the planned day it went to (today or tomorrow,
    /// from the morning gate or the evening session), or today when the task
    /// was already planned there. Nil for every other block, and for blocks
    /// moved by builds before it existed (`movedDay(finishedAt:)` infers
    /// those). Read and set it through `movedTo`.
    var movedToNumber: Int?
    /// Tells apart copies of one block that sync made: Review's Tomorrow on
    /// two devices inserts the same block (the same `id`, `carryID(from:)`)
    /// on each. `SyncRepair` keeps the copy with the smallest one. Set once
    /// at insert and never changed, so every device picks the same copy. A
    /// block Undo puts back has the deleted one's (`Todo.PlannedBlock`).
    var copyID: UUID = UUID()
    var todo: Todo?

    init(todo: Todo, day: CalendarDay, startMinute: Int?, plannedMinutes: Int) {
        self.todo = todo
        dayNumber = day.number
        self.startMinute = startMinute
        self.plannedMinutes = plannedMinutes
    }

    /// The calendar day this block belongs to.
    var day: CalendarDay {
        get { CalendarDay(number: dayNumber) }
        set { dayNumber = newValue.number }
    }

    /// See `movedToNumber`.
    var movedTo: CalendarDay? {
        get { movedToNumber.map(CalendarDay.init(number:)) }
        set { movedToNumber = newValue?.number }
    }

    /// The id of the block Review's Tomorrow adds for `source`: derived from
    /// the source's id, so two devices carrying the same block add the same
    /// block, which `SyncRepair` then merges, instead of planning the task
    /// twice. A block is carried at most once (it's closed as moved).
    nonisolated static func carryID(from source: UUID) -> UUID {
        UUID(derivedFrom: "carry:\(source.uuidString)")
    }

    var outcome: Outcome? {
        get { outcomeRaw.flatMap(Outcome.init(rawValue:)) }
        set { outcomeRaw = newValue?.rawValue }
    }

    var isAnytime: Bool { startMinute == nil }

    /// What the review summary accepts as a block's planned length: at least
    /// a minute, at most a day.
    nonisolated static let plannedMinutesRange = BlockLength.range

    /// `plannedMinutes` kept within `plannedMinutesRange`, so a corrupt or
    /// synced value can't skew or overflow a sum.
    var clampedPlannedMinutes: Int { BlockLength.clamped(plannedMinutes) }

    /// No outcome yet. Checks the raw value so an outcome this build doesn't
    /// know (e.g. synced from a newer version) still counts as closed.
    var isOpen: Bool { outcomeRaw == nil }
}

// MARK: - Today timeline

extension Block {
    /// Minutes after midnight when the block ends; nil for anytime blocks.
    /// `BlockLength.end`, so a corrupt duration below one minute still draws
    /// and a huge synced length or start can't overflow and crash every
    /// screen that lays out the day.
    var endMinute: Int? {
        startMinute.map { BlockLength.end(start: $0, minutes: plannedMinutes) }
    }

    /// `startMinute..<endMinute`; nil for anytime blocks.
    var minuteSpan: Range<Int>? {
        guard let startMinute, let endMinute else { return nil }
        return startMinute..<endMinute
    }

    /// Open and ended at or before `nowMinute`. Never past when `nowMinute` is
    /// nil (the timeline isn't showing today).
    func isPast(nowMinute: Int?) -> Bool {
        guard isOpen, let nowMinute, let endMinute else { return false }
        return endMinute <= nowMinute
    }

    /// Open and running at `nowMinute`.
    func isCurrent(nowMinute: Int?) -> Bool {
        guard isOpen, let nowMinute, let startMinute, let endMinute else { return false }
        return startMinute <= nowMinute && nowMinute < endMinute
    }

    /// The missed block Today's move-and-resize tip points at: the first in
    /// `blocks`, which come in the timeline's order (`timeline(on:from:)`).
    /// Nil when none is missed, which keeps the tip away (`BlockMoveTip`).
    static func firstMissed(in blocks: [Block], nowMinute: Int?) -> Block? {
        blocks.first { $0.isPast(nowMinute: nowMinute) }
    }

    /// An open block of a task already completed: Review's Tomorrow on a
    /// done task plans one on purpose (`Plan.swift`, "a task done once that
    /// needs more work"), and a review Done that keeps today's block leaves
    /// one behind. It keeps its time state (`BlockState`) and draws a dashed
    /// bar beside it; removing it deletes the block and the task stays
    /// completed, in no list (review-lifecycle D2).
    ///
    /// Its own check, not `Todo.isReopenable` (the Reopen action's
    /// predicate), though they agree today: either may change on its own.
    /// Read live, so a tick or untick of another block restyles this one.
    var isLeftover: Bool {
        guard isOpen, let todo else { return false }
        return todo.completedAt != nil && todo.cancelledAt == nil
    }

    /// A leftover the evening review dropped: the review's Drop ends only
    /// that session, so the block is dropped and its task stays done. The
    /// closed row reads "Dropped · Task done". A task's own Drop cancels it,
    /// which this excludes.
    var isDroppedLeftover: Bool {
        guard outcome == .dropped, let todo else { return false }
        return todo.completedAt != nil && todo.cancelledAt == nil
    }

    /// Marks the block done. The todo counts as completed once any of its
    /// blocks is done, so an earlier completion date is kept.
    func markDone(at date: Date) {
        outcome = .done
        completedAt = date
        if let todo, todo.completedAt == nil { todo.completedAt = date }
    }

    /// Undo of `markDone`, which also drops a confirmed actual time: a done
    /// block's time belongs to its tick, so a block ticked again is reviewed
    /// again. The todo stays completed while another of its blocks is done.
    /// One that opens again leaves a goal closed meanwhile
    /// (`Todo.leaveClosedGoal`).
    func reopen() {
        outcome = nil
        completedAt = nil
        actualMinutes = nil
        guard let todo else { return }
        if !(todo.blocks ?? []).contains(where: { $0 !== self && $0.outcome == .done }) {
            todo.completedAt = nil
            todo.leaveClosedGoal()
        }
    }

    /// Open, timed blocks can be moved and resized; done blocks keep their
    /// slot, since they record what happened.
    var isReschedulable: Bool { isOpen && !isAnytime }

    /// Sets the start within the day, which runs on past midnight into the
    /// next morning (`TimelineHours`). Returns false and changes nothing when
    /// the start is unchanged, the block isn't reschedulable, or the block
    /// would start before midnight or end after `TimelineHours.latestMinute`.
    /// The day's own end is the caller's (`BlockDrag`'s bounds).
    @discardableResult func move(toStartMinute start: Int) -> Bool {
        guard isReschedulable, start != startMinute,
              start >= 0, BlockLength.end(start: start, minutes: plannedMinutes) <= TimelineHours.latestMinute
        else { return false }
        startMinute = start
        return true
    }

    /// Sets the planned length; the todo's estimate is never touched, so
    /// Review can still compare against the original guess. Returns false and
    /// changes nothing when the length is unchanged, the block isn't
    /// reschedulable, or the length is below one minute or ends past
    /// `TimelineHours.latestMinute`.
    @discardableResult func resize(toMinutes minutes: Int) -> Bool {
        guard isReschedulable, let startMinute, minutes != plannedMinutes,
              minutes >= 1, minutes <= TimelineHours.latestMinute - startMinute
        else { return false }
        plannedMinutes = minutes
        return true
    }

    /// Takes an open timed block off the timeline into the Anytime strip,
    /// keeping its length (a resize included). Missed or under way, it stays
    /// on its day, so the review still sees it. Returns false and changes
    /// nothing unless the block is reschedulable (open and timed).
    @discardableResult func makeAnytime() -> Bool {
        guard isReschedulable else { return false }
        startMinute = nil
        return true
    }

    /// Gives an open anytime block a start, keeping its length. Doesn't
    /// check now: the caller places it (`BlockDrag.appendedStartIfFits`).
    /// Returns false and changes nothing unless the block is open and
    /// anytime and fits between `start` and `TimelineHours.latestMinute`.
    @discardableResult func makeTimed(atStartMinute start: Int) -> Bool {
        guard isOpen, isAnytime, start >= 0,
              BlockLength.end(start: start, minutes: plannedMinutes) <= TimelineHours.latestMinute
        else { return false }
        startMinute = start
        return true
    }
}

nonisolated extension DayBlock {
    /// The blocks the Today timeline draws, by start time: timed blocks on
    /// `day` that are open or done. Reviewed outcomes (moved, backlog,
    /// dropped, or unknown to this build) are hidden because the task lives
    /// elsewhere now; anytime blocks go in the strip (`anytime(on:from:)`).
    /// Blocks without a todo are skipped, since CloudKit can deliver a block
    /// before its todo.
    static func timeline(on day: CalendarDay, from blocks: [Self]) -> [Self] {
        shownToday(on: day, from: blocks, anytime: false)
            .sorted { ($0.startMinute ?? 0, $0.id.uuidString) < ($1.startMinute ?? 0, $1.id.uuidString) }
    }

    /// The blocks the Anytime strip shows, in the todos' backlog order, the
    /// user's own priority. Done rows keep their place, as on the timeline,
    /// so a tick on Today doesn't move a row. With `openFirst` (Plan, which
    /// never ticks and can't act on done rows), open rows come before done
    /// ones, each group in backlog order. Together with `timeline(on:from:)`,
    /// covers each of the day's open or done blocks exactly once.
    static func anytime(on day: CalendarDay, from blocks: [Self], openFirst: Bool = false) -> [Self] {
        let ordered = shownToday(on: day, from: blocks, anytime: true).sorted { lhs, rhs in
            guard let left = lhs.todo, let right = rhs.todo, left !== right else {
                return lhs.id.uuidString < rhs.id.uuidString
            }
            return Todo.isInBacklogOrder(left, right)
        }
        guard openFirst else { return ordered }
        return ordered.filter(\.isOpen) + ordered.filter { !$0.isOpen }
    }

    /// What Today shows of `day`, on the timeline or in the strip.
    private static func shownToday(on day: CalendarDay, from blocks: [Self], anytime: Bool) -> [Self] {
        blocks.filter {
            $0.todo != nil && $0.isAnytime == anytime && ($0.isOpen || $0.outcome == .done) && $0.day == day
        }
    }
}
