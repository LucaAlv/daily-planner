import Foundation
import SwiftData

/// The evening questionnaire's review of one day (timeline-redesign D2): each
/// of the day's todos is ticked, sent to Tomorrow, sent to the Backlog, or
/// dropped. There's no actual-time step: a done block's planned time counts
/// as its actual time. Held in memory until the page's Next or Skip, then
/// turned into a `ReviewDraft` for `DayReview.finish`.
///
/// A done block counts as ticked until the row says otherwise. Each choice
/// remembers the state its block was in when it was made (open, or done with
/// a given tick), so a tick or untick on the Timeline meanwhile asks again,
/// as `ReviewDraft` does.
nonisolated struct QuickReview: Equatable, Sendable {
    enum Choice: Equatable, Sendable {
        case done, tomorrow, backlog, drop
    }

    private struct Basis: Equatable, Sendable {
        let isOpen: Bool
        let completedAt: Date?

        init?(_ block: Block) {
            guard !block.isReviewLocked else { return nil }
            isOpen = block.isOpen
            completedAt = block.completedAt
        }
    }

    /// Nil `choice`: a done block unticked here, which now needs a choice.
    private var entries: [UUID: (choice: Choice?, basis: Basis)] = [:]

    init() {}

    static func == (lhs: QuickReview, rhs: QuickReview) -> Bool {
        lhs.entries.count == rhs.entries.count && lhs.entries.allSatisfy { id, entry in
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
    /// which for a done block means it now asks for a choice. Locked blocks
    /// take none.
    mutating func setChoice(_ choice: Choice?, for block: Block) {
        guard let basis = Basis(block) else { return }
        if choice == nil, block.isOpen {
            entries[block.id] = nil
        } else {
            entries[block.id] = (choice, basis)
        }
    }

    /// The circle: ticks a row that isn't done, and unticks a done one, which
    /// then asks for a choice.
    mutating func toggleDone(_ block: Block) {
        setChoice(choice(for: block) == .done ? nil : .done, for: block)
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

    /// The `ReviewDraft` that `DayReview.finish` applies: done rows with
    /// their planned length as the actual time (a time confirmed earlier is
    /// kept), the other choices as they are. A row without a choice gets
    /// `fill` (Skip passes `.backlog`), or none, which leaves the draft
    /// incomplete.
    func draft(for blocks: [Block], filling fill: Choice? = nil) -> ReviewDraft {
        var draft = ReviewDraft(blocks: [])
        for block in blocks where !block.isReviewLocked {
            guard let choice = choice(for: block) ?? fill else { continue }
            let reviewChoice: ReviewChoice = switch choice {
            case .done: .done(actualMinutes: ReviewChoice.clamped(block.actualMinutes ?? block.clampedPlannedMinutes))
            case .tomorrow: .tomorrow
            case .backlog: .backlog
            case .drop: .drop
            }
            draft.setChoice(reviewChoice, for: block)
        }
        return draft
    }
}

extension DayReview {
    /// Finishes each of `days` in turn, oldest first, from the questionnaire's
    /// choices: Tomorrow marks the task for `targetDay` (`CarryStyle
    /// .preferredDay`). With `fill`, rows without a choice get it (Skip);
    /// without, a day with a row left is skipped and stays unreviewed. Each
    /// day saves on its own, so a failure leaves the days before it reviewed
    /// and rethrows. Returns the days it finished.
    @discardableResult
    static func finishQuick(
        days: [Date], reviews: [Date: QuickReview], filling fill: QuickReview.Choice? = nil, targetDay: Date,
        now: Date, in context: ModelContext
    ) throws -> [Date] {
        var finished: [Date] = []
        for day in days.sorted() {
            let start = Calendar.current.startOfDay(for: day)
            let fetched = try context.fetch(FetchDescriptor(predicate: Block.onDay(start)))
            let blocks = Block.review(on: start, from: fetched)
            let draft = (reviews[start] ?? QuickReview()).draft(for: blocks, filling: fill)
            guard draft.isComplete(for: blocks) else { continue }
            try finish(day: start, blocks: blocks, draft: draft, targetDay: targetDay, now: now, carry: .preferredDay, in: context)
            finished.append(start)
        }
        return finished
    }
}
