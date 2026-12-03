import Foundation
import Observation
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

/// What Review's Tomorrow does at Finish (`DayReview.finish`).
nonisolated enum CarryStyle: Equatable, Sendable {
    /// Plans the task on the target day (the old evening review, D7).
    case block
    /// Sends the task back to the backlog marked for the target day (the
    /// evening questionnaire).
    case preferredDay
}

/// What Tomorrow does with a block at Finish (`ReviewDraft.carryOutcome`).
/// `nonisolated` because the target's default isolation is the main actor
/// and `ReviewDraft` isn't.
nonisolated enum CarryOutcome: Equatable, Sendable {
    /// Planned on the target day: a block with the reviewed one's start and
    /// length, unless the task already has an open block there.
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
/// Mark as Not Done lives here too, tied the same way to the tick it was made
/// against (`toggleNotDoneMark(for:minutes:)`), and so does the effort on a
/// block that wasn't finished (`setWorked(_:for:)`), which Finish keeps on a
/// Tomorrow or Backlog block.
/// `nonisolated` like the models, which apply it in `DayReview.finish`.
nonisolated struct ReviewDraft: Sendable {
    /// What `toggleNotDoneMark(for:minutes:)` did.
    nonisolated enum NotDoneToggle: Equatable, Sendable {
        case marked
        /// A mark that applied was removed: `minutes` is the time its row
        /// showed when it was marked.
        case unmarked(minutes: Int)
        /// An open or locked block: nothing changed.
        case refused
    }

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
    /// Done blocks moved into Not done with Mark as Not Done, each with the
    /// tick it was made against and the minutes its row showed.
    private var markedNotDone: [UUID: (basis: Basis, minutes: Int)] = [:]
    /// Effort on blocks that weren't finished (Worked on It), each with the
    /// state it was recorded against.
    private var worked: [UUID: (minutes: Int, basis: Basis)] = [:]

    init() {}

    /// The choice that applies to `block` now, or nil if it needs one: one
    /// made here against its current state, else the stored actual time of a
    /// done block, clamped.
    func choice(for block: Block) -> ReviewChoice? {
        if let entry = entries[block.id], entry.basis == Basis(block) { return entry.choice }
        guard block.outcome == .done, !isMarkedNotDone(block), let stored = block.actualMinutes else { return nil }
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

    /// Clears `id`'s choice if it's a done choice made while its block was
    /// open: Mark as Done, then a time. `ReviewSession` calls it once that
    /// block is ticked on Today; otherwise an untick there would bring the
    /// choice back, since the block would be open again. Any other choice
    /// stays, so a rebuilt draft's choice for a block Finish just ticked
    /// survives.
    mutating func clearMarkedDoneChoice(for id: UUID) {
        guard let entry = entries[id], entry.basis == .open, case .done? = entry.choice else { return }
        entries[id] = nil
    }

    /// Mark as Not Done on a done block, or the mark's removal when one still
    /// applies. A mark holds while the block is done with the tick it was made
    /// against: an untick on Today puts the block in Not done anyway, and a
    /// re-tick is a new tick, so the row is back in Done. Unlike Mark as Done
    /// (`ReviewSession.markedDone`) it needs no watch: a done block has a tick
    /// time to compare against. `minutes` is the time the row showed, given
    /// back on removal; a stale mark is replaced.
    @discardableResult
    mutating func toggleNotDoneMark(for block: Block, minutes: Int) -> NotDoneToggle {
        guard block.outcome == .done, let basis = Basis(block) else { return .refused }
        if let mark = markedNotDone[block.id], mark.basis == basis {
            markedNotDone[block.id] = nil
            return .unmarked(minutes: mark.minutes)
        }
        markedNotDone[block.id] = (basis, minutes)
        return .marked
    }

    /// Whether Mark as Not Done holds `block`: it's still done with the tick
    /// the mark was made against.
    func isMarkedNotDone(_ block: Block) -> Bool {
        guard block.outcome == .done, let mark = markedNotDone[block.id] else { return false }
        return mark.basis == Basis(block)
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
    func finishes(_ todo: Todo, on day: CalendarDay, from blocks: [Block], markedDone: Set<UUID>) -> Bool {
        let ticksOne = blocks.contains {
            $0.todo === todo && $0.day == day && $0.isOpen && countsAsDone($0, markedDone: markedDone)
        }
        return ticksOne && stillDoneDay(of: todo, excluding: nil, on: day, from: blocks, markedDone: markedDone) == nil
    }

    /// The day of another block of `block`'s task that will still be done
    /// after Finish, for "Still done <day>" on a row marked not done: on the
    /// reviewed day by `countsAsDone` (so a second marked block doesn't
    /// count), on other days by the stored outcome. The earliest such day, or
    /// nil. `blocks` are the reviewed day's; any superset gives the same
    /// answer, and other days come from `todo.blocks`.
    func stillDoneDay(for block: Block, from blocks: [Block], markedDone: Set<UUID>) -> CalendarDay? {
        guard let todo = block.todo else { return nil }
        return stillDoneDay(of: todo, excluding: block, on: block.day, from: blocks, markedDone: markedDone)
    }

    /// What Tomorrow on `block` does at Finish (D7, D8), for the row's hint
    /// and for `DayReview.finish`, which decides each Tomorrow row's category
    /// here before changing anything. In order of precedence:
    /// - `wontCarry`: this review finishes the task (`finishes`).
    /// - `stays(on:)`: the task has an open block on a later day than the
    ///   reviewed one, from `today` on, and before `target`.
    /// - `moves(from:)`: such a block after `target` (the morning gate), and
    ///   none on it.
    /// - `carry(to:)` otherwise; Finish adds nothing when the task already
    ///   has an open block on `target`.
    ///
    /// Blocks on the reviewed day never count as planned: Finish closes or
    /// ticks each of them. `blocks` are the reviewed day's; any superset gives
    /// the same answer, and other days come from `todo.blocks`. The row passes
    /// the session's `markedDone`; `finish` passes none, which is safe because
    /// `isComplete` has given every block a choice by then.
    func carryOutcome(
        for block: Block, from blocks: [Block], markedDone: Set<UUID>, target: CalendarDay, today: CalendarDay
    ) -> CarryOutcome {
        guard let todo = block.todo else { return .carry(to: target) }
        let reviewed = block.day
        if finishes(todo, on: reviewed, from: blocks, markedDone: markedDone) { return .wontCarry }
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
        of todo: Todo, excluding excluded: Block?, on day: CalendarDay, from blocks: [Block], markedDone: Set<UUID>
    ) -> CalendarDay? {
        let onDay = blocks.filter {
            $0.todo === todo && $0 !== excluded && $0.day == day
                && $0.outcome == .done && countsAsDone($0, markedDone: markedDone)
        }
        let elsewhere = (todo.blocks ?? []).filter {
            $0 !== excluded && $0.day != day && $0.outcome == .done
        }
        return (onDay + elsewhere).map(\.day).min()
    }

    /// Whether `block` counts as done in this review: the one rule behind the
    /// Done section and the summary's Done count. A done choice counts, a
    /// not-done choice doesn't; without one that applies, a done block counts
    /// unless Mark as Not Done holds it (`isMarkedNotDone`), and an open block
    /// counts while Mark as Done (`markedDone`) holds it. Locked blocks never
    /// count: they take no choice, and both marks apply only to an open or a
    /// done block.
    func countsAsDone(_ block: Block, markedDone: Set<UUID>) -> Bool {
        switch choice(for: block) {
        case .done: true
        case .tomorrow, .backlog, .drop: false
        case nil:
            (block.outcome == .done && !isMarkedNotDone(block)) || (block.isOpen && markedDone.contains(block.id))
        }
    }
}

/// A day's review choices: the draft, the open blocks moved into Done with
/// Mark as Done, and what an un-confirmed done row shows, so tapping again
/// confirms the same time. The evening session owns it, so it outlives the
/// review view while planning shows instead.
///
/// The two marks live in different places. Mark as Not Done, on a done block,
/// is on the draft, tied to the tick it was made against, as a choice is.
/// Mark as Done, on an open block, is a set here: an open block has no tick
/// time to tie it to. It only counts while its block is open
/// (`ReviewDraft.countsAsDone`), so a tick on Today takes over. The tick also
/// ends the mark, with any time confirmed for it: unticking on Today
/// afterwards says the block isn't done, so the review mustn't bring the mark
/// back (issue #11). The block reads the same after the untick as before the
/// tick, so the session watches each marked block's outcome, whether or not
/// the review is on screen.
@Observable
final class ReviewSession {
    var draft: ReviewDraft
    /// Open blocks in Done through Mark as Done; changed by `toggleMark(_:)`
    /// and ended by a tick on Today.
    private(set) var markedDone: Set<UUID> = []
    var unconfirmedMinutes: [UUID: Int] = [:]

    /// The marked blocks being watched, each with its live watch's token. A
    /// watch fires once, on the first change; a token no longer here makes
    /// its watch a no-op.
    @ObservationIgnored private var watches: [UUID: (block: Block, token: UUID)] = [:]

    init() {
        draft = ReviewDraft()
    }

    /// The minutes a done row shows: its confirmed time, else the time it
    /// showed before it was unconfirmed or marked (`unconfirmedMinutes`),
    /// else the stored actual time, else the planned length, clamped.
    func shownMinutes(for block: Block) -> Int {
        if case .done(let minutes) = draft.choice(for: block) { return ReviewChoice.clamped(minutes) }
        return ReviewChoice.clamped(unconfirmedMinutes[block.id] ?? block.actualMinutes ?? block.plannedMinutes)
    }

    /// Mark as Done or Mark as Not Done, by the row's section
    /// (`ReviewDraft.countsAsDone`) rather than the block's state. Either way
    /// the block's choice goes, so the row asks again:
    /// - an open block in Done leaves Mark as Done, with its minutes;
    /// - an open block in Not done gets Mark as Done;
    /// - a done block in Done is marked not done, keeping the minutes it
    ///   showed;
    /// - a done block in Not done loses its mark and shows those minutes
    ///   again, unconfirmed. One with a not-done choice and no mark (which
    ///   `setChoice` allows) just loses the choice.
    func toggleMark(_ block: Block) {
        let isInDone = draft.countsAsDone(block, markedDone: markedDone)
        if block.isOpen {
            if isInDone {
                markedDone.remove(block.id)
                watches[block.id] = nil
            } else {
                markedDone.insert(block.id)
                watch(block)
            }
            draft.setChoice(nil, for: block)
            unconfirmedMinutes[block.id] = nil
        } else if isInDone {
            let minutes = shownMinutes(for: block)
            draft.setChoice(nil, for: block)
            if !draft.isMarkedNotDone(block) { draft.toggleNotDoneMark(for: block, minutes: minutes) }
            unconfirmedMinutes[block.id] = nil
        } else {
            draft.setChoice(nil, for: block)
            if draft.isMarkedNotDone(block),
               case .unmarked(let minutes) = draft.toggleNotDoneMark(for: block, minutes: shownMinutes(for: block)) {
                unconfirmedMinutes[block.id] = minutes
            }
        }
    }

    /// Runs Finish with the marks unwatched: it ticks marked blocks itself,
    /// and after a failed save they're open again (`DayReview.finish`
    /// refreshes the rolled-back models) with the marks the retry needs, so
    /// they're watched afresh.
    func finishing(_ apply: () throws -> Void) rethrows {
        // By the stored id: a block deleted meanwhile mustn't be read.
        let paused = watches.map { (id: $0.key, block: $0.value.block) }
        watches = [:]
        do {
            try apply()
        } catch {
            for (id, block) in paused where markedDone.contains(id) { watch(block, id: id) }
            throw error
        }
    }

    private func watch(_ block: Block, id: UUID? = nil) {
        let id = id ?? block.id
        guard !block.isGone else { return forget(id) }
        let token = UUID()
        watches[id] = (block, token)
        withObservationTracking {
            _ = block.outcomeRaw
        } onChange: { [weak self] in
            // `onChange` runs before the change lands, so look afterwards.
            Task { @MainActor in self?.outcomeChanged(id, token: token) }
        }
    }

    private func outcomeChanged(_ id: UUID, token: UUID) {
        guard let watched = watches[id], watched.token == token, markedDone.contains(id) else { return }
        // Deleted meanwhile: Remove can take a block off its day while the
        // session lives on. Checked before any other read, which would trap.
        guard !watched.block.isGone else { return forget(id) }
        if watched.block.isOpen {
            // Changed back already, e.g. refetched after a failed Finish.
            watch(watched.block, id: id)
            return
        }
        forget(id)
    }

    /// Ends a mark: the block was ticked elsewhere, or is gone.
    private func forget(_ id: UUID) {
        watches[id] = nil
        markedDone.remove(id)
        draft.clearMarkedDoneChoice(for: id)
        unconfirmedMinutes[id] = nil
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
    /// `carry` picks what Tomorrow does: `.block` plans the task on the
    /// target day as described above; `.preferredDay` (the evening
    /// questionnaire) sends it back to the backlog marked for that day
    /// (`Todo.preferredDay`), where planning lists it first, unless the task
    /// is already planned on another day (`stays(on:)`, `moves(from:)`),
    /// which goes as with `.block`. Either way the block is closed as moved,
    /// with `movedTo` where the task now is.
    ///
    /// A leftover (an open block of a completed task, `Block.isLeftover`)
    /// isn't the task: Drop on it, and Backlog too (Skip fills it, and the
    /// task is in no list to go back to), closes only that block as dropped,
    /// with no actual time and no Worked on It effort. The task stays done
    /// and keeps its other blocks, as Remove does on Plan (review-lifecycle
    /// D2). Tomorrow on a leftover plans it on the target day as `.block`
    /// does, even with `.preferredDay`, since marking a completed task for a
    /// day plans nothing. Which rows are leftovers comes from `leftovers`
    /// (`finishQuick` reads every day's before changing any), or when nil
    /// from the rows before any change: a Backlog or untick on another row
    /// of the task can reopen it meanwhile.
    static func finish(
        day: CalendarDay, blocks: [Block], draft: ReviewDraft, targetDay: CalendarDay, now: Date,
        carry style: CarryStyle = .block, leftovers: Set<UUID>? = nil, calendar: Calendar = .current,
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
                ? draft.carryOutcome(for: block, from: reviewed, markedDone: [], target: target, today: today)
                : nil
            let isLeftover = leftovers.map { $0.contains(block.id) } ?? block.isLeftover
            return (block, todo, choice, category, draft.isChosenHere(block), isLeftover)
        }
        var finished: [Todo] = []
        for row in decided where !finished.contains(where: { $0 === row.todo })
            && draft.finishes(row.todo, on: start, from: reviewed, markedDone: []) {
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
                switch style {
                case .block:
                    carry(
                        block, todo: todo, outcome: category ?? .carry(to: target), target: target,
                        carried: &carried, in: context
                    )
                case .preferredDay:
                    switch category {
                    // Already planned on another day: Tomorrow does what it
                    // does on the old review, staying on the earlier day or
                    // moving the later block to the target. A mark there
                    // would be answered at once and do nothing.
                    case .stays(let day):
                        carry(block, todo: todo, outcome: .stays(on: day), target: target, carried: &carried, in: context)
                    case .moves(let day):
                        carry(block, todo: todo, outcome: .moves(from: day), target: target, carried: &carried, in: context)
                    // A task this review finishes has nothing left to plan.
                    case .wontCarry:
                        close(block, as: .moved)
                        block.movedTo = target
                    // Marking a completed task plans nothing: plan the session.
                    case .carry where isLeftover, nil where isLeftover:
                        carry(block, todo: todo, outcome: .carry(to: target), target: target, carried: &carried, in: context)
                    case .carry, nil:
                        close(block, as: .moved)
                        block.movedTo = target
                        todo.preferredDay = target
                    }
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
