import Foundation
import Observation
import SwiftData

/// The evening questionnaire's review of one day (timeline-redesign D2): each
/// of the day's todos is ticked, sent to Tomorrow, sent to the Backlog, or
/// dropped. There's no actual-time step: a done block's planned time counts
/// as its actual time. A row that isn't done can be marked Worked on It,
/// which keeps its planned length as effort if it goes to Tomorrow or the
/// backlog. Held in memory until the page's Next or Skip, then turned into a
/// `ReviewDraft` for `DayReview.finish`.
///
/// A done block counts as ticked until the row says otherwise. Each choice
/// remembers the state its block was in when it was made (open, or done with
/// a given tick, and whether it was a leftover), so a tick or untick on the
/// Timeline meanwhile asks again, as `ReviewDraft` does.
///
/// A leftover row (`Block.isLeftover`, an open block of a completed task)
/// offers Tomorrow and Drop, not Backlog (`outcomes(leftover:)`), and its
/// Drop ends only that session: the task stays done.
nonisolated struct QuickReview: Equatable, Sendable {
    enum Choice: Hashable, Sendable {
        case done, tomorrow, backlog, drop
    }

    private struct Basis: Equatable, Sendable {
        let isOpen: Bool
        let completedAt: Date?
        /// A Backlog chosen on an ordinary row no longer applies once another
        /// block completes the task, nor a Drop on a leftover once the task
        /// reopens (a Drop would then cancel it): the row asks again.
        let isLeftover: Bool

        init?(_ block: Block) {
            guard !block.isReviewLocked else { return nil }
            isOpen = block.isOpen
            completedAt = block.completedAt
            isLeftover = block.isLeftover
        }
    }

    /// Nil `choice`: a done block unticked here, which now needs a choice.
    private var entries: [UUID: (choice: Choice?, basis: Basis)] = [:]
    /// Rows marked Worked on It, each tied to its block's state as a choice
    /// is.
    private var worked: [UUID: Basis] = [:]

    init() {}

    static func == (lhs: QuickReview, rhs: QuickReview) -> Bool {
        lhs.worked == rhs.worked && lhs.entries.count == rhs.entries.count && lhs.entries.allSatisfy { id, entry in
            rhs.entries[id].map { $0.choice == entry.choice && $0.basis == entry.basis } ?? false
        }
    }

    /// The choice that applies to `block`: one made here while the block was
    /// in its current state, else `.done` for a done block, else nil. Nil
    /// for a locked block (moved, sent to the backlog or dropped earlier),
    /// which takes no choice.
    func choice(for block: Block) -> Choice? {
        guard let basis = Basis(block) else { return nil }
        if let entry = entries[block.id], entry.basis == basis { return entry.choice }
        return block.outcome == .done ? .done : nil
    }

    /// Records `choice` against the block's current state; nil clears it,
    /// which for a done block means it now asks for a choice. Drop erases
    /// Worked on It: a cancelled task keeps no effort, and Don't Drop starts
    /// clean. Locked blocks take none.
    mutating func setChoice(_ choice: Choice?, for block: Block) {
        guard let basis = Basis(block) else { return }
        if choice == .drop { worked[block.id] = nil }
        if choice == nil, block.isOpen {
            entries[block.id] = nil
        } else {
            entries[block.id] = (choice, basis)
        }
    }

    /// Whether the row shows the leftover's "· Task done" and speaks "task
    /// already done": an open row of a completed task, until it's ticked
    /// here, when it reads as an ordinary done row (DESIGN.md "Leftover").
    /// Read live, so a tick or untick elsewhere restyles the row.
    func showsLeftoverMarker(for block: Block) -> Bool {
        !block.isReviewLocked && choice(for: block) != .done && block.isLeftover
    }

    /// The outcome chips a row offers, in order: Tomorrow and Backlog, or on
    /// a leftover Tomorrow and Drop, since its task is in no list to go back
    /// to.
    static func outcomes(leftover: Bool) -> [Choice] {
        leftover ? [.tomorrow, .drop] : [.tomorrow, .backlog]
    }

    /// Whether Worked on It holds `block`: marked here while the block was
    /// in its current state.
    func isWorked(_ block: Block) -> Bool {
        guard let basis = Basis(block) else { return false }
        return worked[block.id] == basis
    }

    /// Worked on It, or its removal: the row's planned length is kept as
    /// effort if the block goes to Tomorrow or the backlog. Locked blocks
    /// take no mark.
    mutating func toggleWorked(_ block: Block) {
        guard let basis = Basis(block) else { return }
        worked[block.id] = isWorked(block) ? nil : basis
    }

    /// The circle: ticks a row that isn't done, and unticks a done one, which
    /// then asks for a choice.
    mutating func toggleDone(_ block: Block) {
        setChoice(choice(for: block) == .done ? nil : .done, for: block)
    }

    /// Whether a choice or Worked on It made here is held for the block,
    /// current or not.
    func holdsChoice(for id: UUID) -> Bool { entries[id] != nil || worked[id] != nil }

    /// Ends the choice and Worked on It made here for the block: it was
    /// ticked or unticked elsewhere (`EveningChoices`), or is gone.
    mutating func forget(_ id: UUID) {
        entries[id] = nil
        worked[id] = nil
    }

    /// How a day's review stands, for "5 of 7 done" and "2 left".
    struct Tally: Equatable, Sendable {
        /// Rows ticked, by choice or by an earlier tick.
        var done = 0
        /// Every row, locked ones included: a block moved by an earlier
        /// review was still planned and not done.
        var total = 0
        /// Unlocked rows without a choice.
        var left = 0
    }

    func tally(for blocks: [Block]) -> Tally {
        var tally = Tally()
        for block in blocks {
            tally.total += 1
            let choice = choice(for: block)
            if choice == .done { tally.done += 1 }
            if choice == nil, !block.isReviewLocked { tally.left += 1 }
        }
        return tally
    }

    /// The rows All to Backlog sends (#127): not done, and without a choice.
    /// A leftover isn't one, since its row has no Backlog; it's left to be
    /// decided.
    func undecidedForBacklog(in blocks: [Block]) -> [Block] {
        blocks.filter { choice(for: $0) == nil && !$0.isReviewLocked && !$0.isLeftover }
    }

    /// Whether `day` shows All to Backlog: a past day (never tonight's
    /// review) with two or more rows to decide that can go to the backlog,
    /// when `days`, the days under review, are more than one. With a single
    /// day, Skip already does it. Rows decided here still count, so once
    /// shown it stays until Next and the list doesn't jump as they're
    /// decided.
    func offersAllToBacklog(
        on day: CalendarDay, reviewing days: [CalendarDay], today: CalendarDay, blocks: [Block]
    ) -> Bool {
        guard day < today, days.count > 1 else { return false }
        return undecidedForBacklog(in: blocks).count + blocks.count { isDecidedHere($0) && !$0.isLeftover } >= 2
    }

    /// Whether the choice that applies to `block` was made here, rather than
    /// by a tick on the Timeline.
    private func isDecidedHere(_ block: Block) -> Bool {
        guard let basis = Basis(block), let entry = entries[block.id] else { return false }
        return entry.basis == basis && entry.choice != nil
    }

    /// The `ReviewDraft` that `DayReview.finish` applies: done rows with
    /// their planned length as the actual time (a time confirmed earlier is
    /// kept as stored, not rewritten), the other choices as they are, and a
    /// Tomorrow or Backlog row marked Worked on It with its planned length as
    /// effort. A row without a choice gets
    /// `fill` (Skip passes `.backlog`), or none, which leaves the draft
    /// incomplete. The fill reaches a leftover too: `DayReview.finish`
    /// applies a Backlog on a leftover as its session drop, keeping no
    /// effort.
    func draft(for blocks: [Block], filling fill: Choice? = nil) -> ReviewDraft {
        var draft = ReviewDraft()
        for block in blocks where !block.isReviewLocked {
            guard let choice = choice(for: block) ?? fill else {
                // Cleared, so a done block's stored time mustn't stand in.
                draft.setChoice(nil, for: block)
                continue
            }
            // A confirmed time applies in the draft as stored, so Finish keeps it.
            if choice == .done, block.outcome == .done, block.actualMinutes != nil { continue }
            let reviewChoice: ReviewChoice = switch choice {
            case .done: .done(actualMinutes: ReviewChoice.clamped(block.actualMinutes ?? block.clampedPlannedMinutes))
            case .tomorrow: .tomorrow
            case .backlog: .backlog
            case .drop: .drop
            }
            draft.setChoice(reviewChoice, for: block)
            if isWorked(block), choice == .tomorrow || choice == .backlog {
                draft.setWorked(ReviewChoice.clamped(block.clampedPlannedMinutes), for: block)
            }
        }
        return draft
    }
}

/// The evening questionnaire's choices, a `QuickReview` per unreviewed day,
/// until Next or Skip applies them.
///
/// A choice is tied to the state its block was in, but a tick and an untick
/// on the Timeline put an open block back as it was, and a Done chosen here
/// would come back with it, completing the task despite the untick. So every
/// block with a choice is watched, whether or not the questionnaire is on
/// screen, and its first tick or untick elsewhere ends the choice. The row
/// then asks again.
@MainActor
@Observable
final class EveningChoices {
    private(set) var reviews: [CalendarDay: QuickReview] = [:]

    /// The watched blocks, each with its live watch's token. A watch fires
    /// once, on the first change; a token no longer here makes it a no-op.
    @ObservationIgnored private var watches: [UUID: Watch] = [:]

    private struct Watch {
        let day: CalendarDay
        let block: Block
        let token: UUID
        /// The tick state the watch started from.
        let isOpen: Bool
        let completedAt: Date?
    }

    init() {}

    func review(for day: CalendarDay) -> QuickReview { reviews[day] ?? QuickReview() }

    /// Changes `day`'s review for `block`, watching the block while a choice
    /// is held for it.
    func update(_ day: CalendarDay, for block: Block, _ change: (inout QuickReview) -> Void) {
        var review = review(for: day)
        change(&review)
        reviews[day] = review
        if review.holdsChoice(for: block.id) { watch(block, on: day) } else { watches[block.id] = nil }
    }

    /// All to Backlog (#127): chooses Backlog on each of `day`'s rows that
    /// can go there and has no choice. The choices made stay, and as with a
    /// tap on each row's chip, nothing is saved until Next, so any row can
    /// still change.
    func sendAllToBacklog(_ day: CalendarDay, blocks: [Block]) {
        for block in review(for: day).undecidedForBacklog(in: blocks) {
            update(day, for: block) { $0.setChoice(.backlog, for: block) }
        }
    }

    /// Lets go of a finished day's choices.
    func clear(_ day: CalendarDay) {
        reviews[day] = nil
        watches = watches.filter { $0.value.day != day }
    }

    func removeAll() {
        reviews = [:]
        watches = [:]
    }

    /// Runs Finish with the watches paused: it ticks Done blocks itself, and
    /// a failed save rolls them back, and neither is a tick elsewhere. The
    /// blocks still holding a choice afterwards are watched afresh.
    @discardableResult
    func finishing<T>(_ apply: () throws -> T) rethrows -> T {
        // By the stored id: a block deleted meanwhile mustn't be read.
        let paused = watches.values.map { (id: $0.block.id, day: $0.day, block: $0.block) }
        watches = [:]
        defer {
            for watched in paused where reviews[watched.day]?.holdsChoice(for: watched.id) == true {
                watch(watched.block, on: watched.day)
            }
        }
        return try apply()
    }

    private func watch(_ block: Block, on day: CalendarDay) {
        let id = block.id
        guard !block.isGone else { return forget(id, on: day) }
        let token = UUID()
        watches[id] = Watch(day: day, block: block, token: token, isOpen: block.isOpen, completedAt: block.completedAt)
        withObservationTracking {
            _ = block.outcomeRaw
            _ = block.completedAt
        } onChange: { [weak self] in
            // `onChange` runs before the change lands, so look afterwards.
            Task { @MainActor in self?.blockChanged(id, token: token) }
        }
    }

    private func blockChanged(_ id: UUID, token: UUID) {
        guard let watched = watches[id], watched.token == token else { return }
        // Deleted meanwhile: Remove can take a block off its day while the
        // session lives on. Checked before any other read, which would trap.
        guard !watched.block.isGone else { return forget(id, on: watched.day) }
        if watched.block.isOpen == watched.isOpen, watched.block.completedAt == watched.completedAt {
            // Nothing that a choice depends on changed.
            watch(watched.block, on: watched.day)
            return
        }
        forget(id, on: watched.day)
    }

    private func forget(_ id: UUID, on day: CalendarDay) {
        watches[id] = nil
        reviews[day]?.forget(id)
    }
}

extension DayReview {
    /// Finishes each of `days` in turn, oldest first, from the questionnaire's
    /// choices: Tomorrow marks the task for `targetDay`
    /// (`Todo.preferredDay`). With `fill`, rows without a choice get it (Skip);
    /// without, a day with a row left is skipped and stays unreviewed. Each
    /// day saves on its own, so a failure leaves the days before it reviewed
    /// and rethrows; `onFinish` hears of each day as it's saved, so a caller
    /// knows them even then. Returns the days it finished.
    ///
    /// Every day's rows, drafts and leftover blocks are read before any day
    /// changes, so the choices apply against the screen the user saw: an
    /// older day's Backlog or untick that reopens a task neither turns a
    /// later leftover's session drop into a cancel nor makes its choice stale
    /// (`QuickReview.Basis`), which would skip that day without a word. Each
    /// day's own read just before it saves can only add to those leftovers:
    /// an older day's Done that completes a task makes the later day's open
    /// block of it a leftover too, as if the older day had been reviewed
    /// first on its own, so its Tomorrow plans the session and its Drop or
    /// Backlog ends only that session. A retry after a partly failed Finish
    /// reads the store afresh, so a row may ask again.
    @discardableResult
    static func finishQuick(
        days: [CalendarDay], reviews: [CalendarDay: QuickReview], filling fill: QuickReview.Choice? = nil,
        targetDay: CalendarDay, now: Date, in context: ModelContext, onFinish: (CalendarDay) -> Void = { _ in }
    ) throws -> [CalendarDay] {
        var plans: [(day: CalendarDay, blocks: [Block], draft: ReviewDraft)] = []
        var leftovers: Set<UUID> = []
        for day in days.sorted() {
            let fetched = try context.fetch(FetchDescriptor(predicate: Block.onDay(day)))
            let blocks = Block.review(on: day, from: fetched)
            leftovers.formUnion(blocks.lazy.filter(\.isLeftover).map(\.id))
            plans.append((day, blocks, (reviews[day] ?? QuickReview()).draft(for: blocks, filling: fill)))
        }
        var finished: [CalendarDay] = []
        for (day, fetched, draft) in plans {
            // An earlier day's Finish can delete a block (D16), so look again.
            let blocks = Block.review(on: day, from: fetched.filter { !$0.isGone })
            guard draft.isComplete(for: blocks) else { continue }
            // Read before this day changes anything, so it catches a task an
            // older day's Done completed (or a sync did) but not this day's rows.
            let live = blocks.lazy.filter(\.isLeftover).map(\.id)
            try finish(
                day: day, blocks: blocks, draft: draft, targetDay: targetDay, now: now,
                leftovers: leftovers.union(live), in: context
            )
            finished.append(day)
            onFinish(day)
        }
        return finished
    }
}
