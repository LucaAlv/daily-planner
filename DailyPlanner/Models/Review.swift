import Foundation
import os
import SwiftData

// The evening review: which blocks a day's review shows, the choices made for
// them, and applying those choices when the day is finished.

// MARK: - Blocks in a review

extension Block {
    /// Every block on `day` with a todo, whatever its outcome: timed blocks by
    /// start, then anytime blocks. Unlike `timeline`, anytime blocks count
    /// (they make a day unreviewed too) and closed blocks stay, so a re-review
    /// shows the whole day. Blocks without a todo are skipped, since CloudKit
    /// can deliver a block before its todo.
    static func review(on day: CalendarDay, from blocks: [Block]) -> [Block] {
        blocks
            .filter { $0.todo != nil && $0.day == day }
            .sorted {
                ($0.isAnytime ? 1 : 0, $0.startMinute ?? 0, $0.id.uuidString)
                    < ($1.isAnytime ? 1 : 0, $1.startMinute ?? 0, $1.id.uuidString)
            }
    }

    /// Still needs a review: open, or done without a confirmed actual time.
    var isUndecided: Bool {
        isOpen || (outcome == .done && actualMinutes == nil)
    }

    /// Moved, sent to the backlog, dropped, or an outcome this build doesn't
    /// know. A review shows it but can't change it: undoing Tomorrow would mean
    /// deleting a block that may have been rearranged since.
    var isReviewLocked: Bool {
        !isOpen && outcome != .done
    }

    /// Where a moved block went, for "Moved to …", given when its day's
    /// review was finished. Tomorrow records in `movedTo` the day the task is
    /// planned on afterwards: the session's planned day (`DayReview.finish`'s
    /// `targetDay`), where it adds or moves a block unless one is already
    /// there, or an earlier day the task was already planned on (D7). So this
    /// is that day when the task still has a block on it, whatever its
    /// outcome since, else nil: also after a Tomorrow that carried nothing
    /// because the review finished the task. A block moved before `movedTo`
    /// existed falls back to the day after the finish, where the evening
    /// session always sent it. A block of the task on a day in between (a
    /// late review) isn't where Tomorrow sent it (issue #11).
    func movedDay(finishedAt: Date, calendar: Calendar = .current) -> CalendarDay? {
        guard outcome == .moved else { return nil }
        let target = movedTo ?? CalendarDay(finishedAt, calendar: calendar).next
        let isPlanned = (todo?.blocks ?? []).contains { $0 !== self && $0.day == target }
        return isPlanned ? target : nil
    }
}

// MARK: - Choices

/// What Tomorrow does with a block at Finish (`ReviewDraft.carryOutcome`).
/// `nonisolated` because the target's default isolation is the main actor
/// and `ReviewDraft` isn't.
nonisolated enum CarryOutcome: Equatable, Sendable {
    /// For the target day: the task goes back to the backlog marked for it
    /// (`Todo.preferredDay`), a mark already answered if it has an open
    /// block there (`Todo.activePreferredDay`). A leftover
    /// (`Block.isLeftover`) is planned there instead, as a block with the
    /// reviewed one's start and length, unless the task already has an open
    /// block there.
    case carry(to: CalendarDay)
    /// The task's open block on this later day moves to the target, keeping
    /// its own start and length (the morning gate).
    case moves(from: CalendarDay)
    /// The task is already planned on this day, before the target, so it
    /// stays there and nothing is added.
    case stays(on: CalendarDay)
    /// This review finishes the task, so nothing is carried.
    case wontCarry
}

nonisolated enum ReviewChoice: Equatable, Sendable {
    case done(actualMinutes: Int)
    case tomorrow
    case backlog
    case drop

    /// Wider than an estimate's range: "took 5 minutes" is a real answer.
    static let actualMinutesRange = 5...(24 * 60)

    /// `minutes` kept within `actualMinutesRange`.
    static func clamped(_ minutes: Int) -> Int {
        min(max(minutes, actualMinutesRange.lowerBound), actualMinutesRange.upperBound)
    }

    /// `minutes` changed by `delta`, kept within `actualMinutesRange`.
    static func adjusted(_ minutes: Int, by delta: Int) -> Int {
        clamped(minutes + delta)
    }
}

/// The choices made while reviewing one day, held in memory until Finish.
///
/// Each choice remembers whether its block was open or done when it was made,
/// and for a done block, when it was ticked. Blocks can change underneath the
/// review (ticked or unticked on Today, closed by another day's Drop), so a
/// choice only counts while its block is unlocked and still in that state;
/// otherwise the block needs a fresh choice. An untick and a re-tick on Today
/// make a new tick, so a time confirmed for the old one no longer applies, as
/// `Block.reopen` drops a stored one (issue #11).
///
/// A done block's stored actual time applies without a choice, read from
/// the block each time rather than copied in, so a time confirmed on another
/// device while the review is open isn't overwritten at Finish. Finish writes
/// only times chosen here, so a stored time outside
/// `ReviewChoice.actualMinutesRange` (from a newer build, say) shows clamped
/// but is kept.
///
/// The effort on a block that wasn't finished lives here too, tied the same
/// way to the state it was recorded against (`setWorked(_:for:)`), and Finish
/// keeps it on a Tomorrow or Backlog block.
/// `nonisolated` like the models, which apply it in `DayReview.finish`.
nonisolated struct ReviewDraft: Sendable {
    private enum Basis: Equatable {
        case open
        case done(completedAt: Date?)

        init?(_ block: Block) {
            if block.isOpen {
                self = .open
            } else if block.outcome == .done {
                self = .done(completedAt: block.completedAt)
            } else {
                return nil
            }
        }
    }

    /// Nil `choice`: cleared here, so a stored actual time no longer applies
    /// and the row asks again.
    private var entries: [UUID: (choice: ReviewChoice?, basis: Basis)] = [:]
    /// Effort on blocks that weren't finished (Worked on It), each with the
    /// state it was recorded against.
    private var worked: [UUID: (minutes: Int, basis: Basis)] = [:]

    init() {}

    /// The choice that applies to `block` now, or nil if it needs one: one
    /// made here against its current state, else the stored actual time of a
    /// done block, clamped.
    func choice(for block: Block) -> ReviewChoice? {
        if let entry = entries[block.id], entry.basis == Basis(block) { return entry.choice }
        guard block.outcome == .done, let stored = block.actualMinutes else { return nil }
        return .done(actualMinutes: ReviewChoice.clamped(stored))
    }

    /// Whether `choice(for:)` comes from a choice made here, which Finish
    /// writes, rather than from the block's stored time, which it keeps.
    func isChosenHere(_ block: Block) -> Bool {
        guard let entry = entries[block.id], entry.basis == Basis(block) else { return false }
        return entry.choice != nil
    }

    /// Records `choice` against the block's current state; nil clears it, so
    /// a done block asks again even with a stored time. Locked blocks take
    /// no choice.
    mutating func setChoice(_ choice: ReviewChoice?, for block: Block) {
        guard let basis = Basis(block) else {
            entries[block.id] = nil
            return
        }
        entries[block.id] = (choice, basis)
    }

    /// Records `minutes` of effort on `block`, kept at Finish if it goes to
    /// Tomorrow or the backlog; nil clears it. Locked blocks take none.
    mutating func setWorked(_ minutes: Int?, for block: Block) {
        guard let minutes, let basis = Basis(block) else {
            worked[block.id] = nil
            return
        }
        worked[block.id] = (minutes, basis)
    }

    /// The effort Finish keeps on `block`: recorded against its current
    /// state, and only while its choice is Tomorrow or Backlog.
    func workedMinutes(for block: Block) -> Int? {
        guard let entry = worked[block.id], entry.basis == Basis(block) else { return nil }
        switch choice(for: block) {
        case .tomorrow, .backlog: return entry.minutes
        case .done, .drop, nil: return nil
        }
    }

    /// Clears every carry-over choice (`.tomorrow`). The Plan tab calls it
    /// when its planned day changes under an open review (the 18:00 flip, or
    /// a past P moved up to today), so a block chosen for "Today" never lands
    /// on tomorrow: those rows ask again, under the new label.
    mutating func clearCarryChoices() {
        entries = entries.filter { $0.value.choice != .tomorrow }
    }

    /// Every unlocked block in `blocks` has a choice that applies.
    func isComplete(for blocks: [Block]) -> Bool {
        blocks.allSatisfy { $0.isReviewLocked || choice(for: $0) != nil }
    }

    /// Whether this review is what finishes `todo` (D4): one of its open
    /// blocks on `day` counts as done in this draft, and none of its blocks
    /// will still be done once the not-done choices are applied. Judged on
    /// the review's end state, so not on the order of the rows. D16's cleanup
    /// in `DayReview.finish` and the carry's `wontCarry` both read it, so the
    /// row's hint and Finish can't disagree, even on odd data (a cancelled
    /// task with open blocks, or `completedAt` set with no done block).
    /// `blocks` are `day`'s blocks; any superset gives the same answer.
    func finishes(_ todo: Todo, on day: CalendarDay, from blocks: [Block]) -> Bool {
        let ticksOne = blocks.contains {
            $0.todo === todo && $0.day == day && $0.isOpen && countsAsDone($0)
        }
        return ticksOne && stillDoneDay(of: todo, excluding: nil, on: day, from: blocks) == nil
    }

    /// The day of another block of `block`'s task that will still be done
    /// after Finish, for "Still done <day>" on a row with a not-done choice:
    /// on the reviewed day by `countsAsDone` (so a second block with a
    /// not-done choice doesn't count), on other days by the stored outcome.
    /// The earliest such day, or nil. `blocks` are the reviewed day's; any
    /// superset gives the same answer, and other days come from `todo.blocks`.
    func stillDoneDay(for block: Block, from blocks: [Block]) -> CalendarDay? {
        guard let todo = block.todo else { return nil }
        return stillDoneDay(of: todo, excluding: block, on: block.day, from: blocks)
    }

    /// What Tomorrow on `block` does at Finish (D7, D8), for the row's hint
    /// and for `DayReview.finish`, which decides each Tomorrow row's category
    /// here before changing anything. In order of precedence:
    /// - `wontCarry`: this review finishes the task (`finishes`).
    /// - `stays(on:)`: the task has an open block on a later day than the
    ///   reviewed one, from `today` on, and before `target`.
    /// - `moves(from:)`: such a block after `target` (the morning gate), and
    ///   none on it.
    /// - `carry(to:)` otherwise: Finish marks the task for `target`, or plans
    ///   a leftover there unless the task already has an open block on it.
    ///
    /// Blocks on the reviewed day never count as planned: Finish closes or
    /// ticks each of them. `blocks` are the reviewed day's; any superset gives
    /// the same answer, and other days come from `todo.blocks`.
    func carryOutcome(
        for block: Block, from blocks: [Block], target: CalendarDay, today: CalendarDay
    ) -> CarryOutcome {
        guard let todo = block.todo else { return .carry(to: target) }
        let reviewed = block.day
        if finishes(todo, on: reviewed, from: blocks) { return .wontCarry }
        let planned = (todo.blocks ?? [])
            .filter { $0 !== block && $0.isOpen }
            .map(\.day)
            .filter { $0 > reviewed && $0 >= today }
        if let day = planned.filter({ $0 < target }).min() { return .stays(on: day) }
        if !planned.contains(target), let day = planned.filter({ $0 > target }).min() { return .moves(from: day) }
        return .carry(to: target)
    }

    /// The earliest day of a block of `todo`, other than `excluded`, that is
    /// done and stays done after Finish: on `day`, a done block that still
    /// counts as done in this draft; on any other day, a done block.
    private func stillDoneDay(
        of todo: Todo, excluding excluded: Block?, on day: CalendarDay, from blocks: [Block]
    ) -> CalendarDay? {
        let onDay = blocks.filter {
            $0.todo === todo && $0 !== excluded && $0.day == day
                && $0.outcome == .done && countsAsDone($0)
        }
        let elsewhere = (todo.blocks ?? []).filter {
            $0 !== excluded && $0.day != day && $0.outcome == .done
        }
        return (onDay + elsewhere).map(\.day).min()
    }

    /// Whether `block` counts as done in this review: the one rule behind the
    /// Done section and the summary's Done count. A done choice counts, a
    /// not-done choice doesn't; without one that applies, a done block counts
    /// and an open one doesn't. Locked blocks never count: they take no
    /// choice and aren't done.
    func countsAsDone(_ block: Block) -> Bool {
        switch choice(for: block) {
        case .done: true
        case .tomorrow, .backlog, .drop: false
        case nil: block.outcome == .done
        }
    }
}

// MARK: - Morning gate

extension DayReview {
    /// Whether the morning gate opens the Plan tab on this activation: it
    /// hasn't fired on `today` yet (`lastGateDay`, any time on the day it
    /// last fired) and a past day is unreviewed. Today alone doesn't count:
    /// it's still under way.
    static func gateIsDue(blocks: [Block], reviews: [DayReview], today: CalendarDay, lastGateDay: CalendarDay?) -> Bool {
        if lastGateDay == today { return false }
        return !unreviewedDays(blocks: blocks, reviews: reviews, today: today, includingToday: false).isEmpty
    }
}

// MARK: - Finishing a day

extension DayReview {
    /// Applies the draft to `day`'s blocks and marks the day reviewed, with one
    /// save. On failure the context is rolled back and the error rethrown, so
    /// the caller can keep the draft and retry.
    ///
    /// Every choice is read first, then applied in two passes: the not-done
    /// choices (Tomorrow, Backlog; Drops are collected), then the Done
    /// choices. So a ticked block sent elsewhere is unticked before any Done
    /// row runs, and nothing depends on the order of the rows.
    ///
    /// Drops (other than a leftover's, below) run last and cancel their
    /// todo, closing every open block of it, including one
    /// this call just created for Tomorrow, so a dropped task never keeps an
    /// open block. A Done that finishes its task (`ReviewDraft.finishes`,
    /// decided once before anything changes) likewise deletes the task's open
    /// blocks after today (D16), so a task planned for tomorrow and then
    /// finished in review isn't drawn or counted there. Blocks given Tomorrow,
    /// Backlog or Drop lose their actual time, except that a Tomorrow or
    /// Backlog block marked Worked on It keeps the draft's effort
    /// (`ReviewDraft.workedMinutes(for:)`); the copy Tomorrow carries starts
    /// without one.
    /// `targetDay` is where Tomorrow puts blocks: the session's planned day,
    /// today (the morning gate) or tomorrow (the evening session). The moved
    /// block records it in `movedTo`.
    ///
    /// Call it when `draft.isComplete(for:)`; a block left undecided keeps the
    /// day in `unreviewedDays` anyway. On failure the models are fetched again
    /// after the rollback, so they read their stored values at once.
    ///
    /// Tomorrow sends the task back to the backlog marked for the target day
    /// (`Todo.preferredDay`), where planning lists it first, unless the task
    /// is already planned on another day: it stays on an earlier one
    /// (`stays(on:)`), or its later block moves to the target (`moves(from:)`,
    /// D7). A task this review finishes is marked for nothing. Either way the
    /// block is closed as moved, with `movedTo` where the task now is.
    ///
    /// A leftover (an open block of a completed task, `Block.isLeftover`)
    /// isn't the task: Drop on it, and Backlog too (Skip fills it, and the
    /// task is in no list to go back to), closes only that block as dropped,
    /// with no actual time and no Worked on It effort. The task stays done
    /// and keeps its other blocks, as Remove does on Plan (review-lifecycle
    /// D2). Tomorrow on a leftover plans it on the target day as a block with
    /// its start and length (`carry(to:)`), since marking a completed task for
    /// a day plans nothing. Which rows are leftovers comes from `leftovers`
    /// (`finishQuick` reads every day's before changing any), or when nil
    /// from the rows before any change: a Backlog or untick on another row
    /// of the task can reopen it meanwhile.
    static func finish(
        day: CalendarDay, blocks: [Block], draft: ReviewDraft, targetDay: CalendarDay, now: Date,
        leftovers: Set<UUID>? = nil, calendar: Calendar = .current,
        in context: ModelContext
    ) throws {
        let start = day
        let target = targetDay
        // Fetched before any change, so a failing fetch leaves nothing to undo.
        let number = day.number
        let existing = try context.fetch(
            FetchDescriptor<DayReview>(predicate: #Predicate { $0.dayNumber == number })
        )

        let today = CalendarDay(now, calendar: calendar)
        // Read before any change: a close in the first pass changes the
        // state a later row's choice was made against. Each Tomorrow row's
        // category comes from the same snapshot (D8), so it agrees with the
        // hint the row showed and with `finished` below.
        let reviewed = Block.review(on: start, from: blocks)
        let decided = reviewed.compactMap { block -> (
            block: Block, todo: Todo, choice: ReviewChoice, category: CarryOutcome?, isChosen: Bool, isLeftover: Bool
        )? in
            guard let choice = draft.choice(for: block), let todo = block.todo else { return nil }
            let category = choice == .tomorrow
                ? draft.carryOutcome(for: block, from: reviewed, target: target, today: today)
                : nil
            let isLeftover = leftovers.map { $0.contains(block.id) } ?? block.isLeftover
            return (block, todo, choice, category, draft.isChosenHere(block), isLeftover)
        }
        var finished: [Todo] = []
        for row in decided where !finished.contains(where: { $0 === row.todo })
            && draft.finishes(row.todo, on: start, from: reviewed) {
            finished.append(row.todo)
        }

        var drops: [Block] = []
        // Effort to keep on blocks closed below, read before they close.
        // Keyed by id like the draft, so duplicate copies (`SyncRepair`) share one.
        let effort = Dictionary(decided.compactMap { row in
            draft.workedMinutes(for: row.block).map { (row.block.id, $0) }
        }, uniquingKeysWith: { first, _ in first })
        // Blocks this call adds or moves for the carry-over outcome.
        var carried: [Block] = []
        for (block, todo, choice, category, _, isLeftover) in decided {
            switch choice {
            case .done:
                continue
            case .tomorrow:
                // Set for every Tomorrow row above; the fallback only
                // satisfies the optional.
                let outcome = category ?? .carry(to: target)
                switch outcome {
                // Marking a completed task plans nothing: plan the session.
                case .carry where isLeftover:
                    carry(block, todo: todo, outcome: .carry(to: target), target: target, carried: &carried, in: context)
                case .carry:
                    close(block, as: .moved)
                    block.movedTo = target
                    todo.preferredDay = target
                // Already planned on another day, where the task stays on the
                // earlier day or its later block moves to the target (a mark
                // there would be answered at once and do nothing), or
                // finished by this review, with nothing left to plan.
                case .stays, .moves, .wontCarry:
                    carry(block, todo: todo, outcome: outcome, target: target, carried: &carried, in: context)
                }
            // A leftover's session only; the task stays done, with no effort.
            case .backlog where isLeftover, .drop where isLeftover:
                close(block, as: .dropped)
                continue
            case .backlog:
                close(block, as: .backlog)
            case .drop:
                drops.append(block)
            }
            // `close` cleared the actual time; Worked on It puts the effort
            // back. A carried copy starts without one.
            if let minutes = effort[block.id] { block.actualMinutes = ReviewChoice.clamped(minutes) }
        }
        for (block, _, choice, _, isChosen, _) in decided {
            guard case .done(let actualMinutes) = choice else { continue }
            if block.isOpen { block.markDone(at: now) }
            // A stored time the review didn't change stays as it is, even
            // outside the range: another device or a newer build may have
            // written it since the review opened.
            guard isChosen else { continue }
            // Already clamped by every path that makes a choice; a guard.
            block.actualMinutes = ReviewChoice.clamped(actualMinutes)
        }
        for block in drops {
            close(block, as: .dropped)
            guard let todo = block.todo else { continue }
            todo.cancelledAt = now
            for other in todo.blocks ?? [] where other.isOpen {
                other.outcome = .dropped
                other.actualMinutes = nil
            }
        }
        // A task this review finished leaves nothing planned after today, nor
        // the block a carry-over row above created, which can be on today
        // itself (the morning gate). Done on a block that was already done, or
        // on a task another block still finishes, finishes nothing: a later
        // block is then deliberate replanning, as it is after Backlog.
        for todo in finished {
            let later = (todo.blocks ?? []).filter { block in
                block.isOpen && (block.day > today || carried.contains { $0 === block })
            }
            for block in later {
                // Out of the relationship first: `Todo.hasOpenBlock` reads it.
                todo.blocks?.removeAll { $0 === block }
                context.delete(block)
            }
        }

        if existing.isEmpty {
            let review = DayReview(day: start)
            review.reviewedAt = now
            context.insert(review)
        } else {
            // CloudKit can duplicate reviews, so touch every one.
            for review in existing { review.reviewedAt = now }
        }

        do {
            try context.save()
        } catch {
            context.rollback()
            refresh(context)
            throw error
        }
    }

    /// After a rollback, makes blocks and tasks read their stored values at
    /// once (outcome, `completedAt`, `cancelledAt`, a moved block's day)
    /// rather than once the app's `@Query` refetches. Otherwise Try Again
    /// could see a reopened done block as closed, skip it as locked, and save
    /// the day as reviewed while the store still has it done. Each fetch is
    /// `try?`, so a failing one can't replace the save error.
    private static func refresh(_ context: ModelContext) {
        _ = try? context.fetch(FetchDescriptor<Block>())
        context.processPendingChanges()
        _ = try? context.fetch(FetchDescriptor<Block>())
        _ = try? context.fetch(FetchDescriptor<Todo>())
    }

    /// Tomorrow on `block` (D7): closes it as moved and plans its task by
    /// `outcome`, the category decided before Finish changed anything. The
    /// write follows the live `todo.blocks`, so a second Tomorrow row of the
    /// same task finds the block the first one added or moved.
    /// - `carry(to:)`: a block on `target` with `block`'s start and length,
    ///   unless the task already has an open one there.
    /// - `moves(from:)`: the task's open block after `target` moves there,
    ///   keeping its own start and length.
    /// - `stays(on:)`: nothing added; `movedTo` is that day.
    /// - `wontCarry`: nothing added; `movedTo` is `target`, where D16 leaves
    ///   nothing, so the row reads "Moved".
    private static func carry(
        _ block: Block, todo: Todo, outcome: CarryOutcome, target: CalendarDay, carried: inout [Block],
        in context: ModelContext
    ) {
        close(block, as: .moved)
        let open = (todo.blocks ?? []).filter { $0 !== block && $0.isOpen }
        let isPlannedOnTarget = open.contains { $0.day == target }
        switch outcome {
        case .stays(let day):
            block.movedTo = day
            return
        case .wontCarry:
            block.movedTo = target
            return
        case .moves:
            block.movedTo = target
            if !isPlannedOnTarget,
               let later = open.filter({ $0.day > target }).min(by: { $0.day < $1.day }) {
                later.day = target
                carried.append(later)
                return
            }
        case .carry:
            block.movedTo = target
        }
        guard !isPlannedOnTarget else { return }
        let moved = Block(todo: todo, day: target, startMinute: block.startMinute, plannedMinutes: block.plannedMinutes)
        // The same id on every device that carries this block (`SyncRepair`).
        moved.id = Block.carryID(from: block.id)
        context.insert(moved)
        carried.append(moved)
    }

    /// Gives a block a not-done outcome, undoing a done tick first.
    private static func close(_ block: Block, as outcome: Block.Outcome) {
        if block.outcome == .done { block.reopen() }
        block.outcome = outcome
        block.actualMinutes = nil
    }
}
