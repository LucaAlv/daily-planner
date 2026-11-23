import Foundation
import SwiftData

// Bounded block fetches. History only grows, so no screen fetches every block
// ever stored: each fetches what it reads through one of these predicates.
// The Swift helpers (`timeline`, `review`, `unreviewedDays`, …) still run on
// the result, so a predicate has to match everything they would keep from all
// blocks, and may match more; `BlockScopeTests` pins that.

extension Block {
    /// Blocks on `day`.
    static func onDay(_ day: CalendarDay) -> Predicate<Block> {
        onDays(from: day, through: day)
    }

    /// Blocks on the calendar days from `first` through `last`, both included.
    static func onDays(from first: CalendarDay, through last: CalendarDay) -> Predicate<Block> {
        let start = first.number, end = last.number
        return #Predicate { $0.dayNumber >= start && $0.dayNumber <= end }
    }

    /// What a review of `day` reads: the day's own blocks, and the earlier
    /// days `EstimateAccuracy.earlierSample` samples (`days` in all, the
    /// reviewed day included).
    static func reviewWindow(endingOn day: CalendarDay, days: Int = EstimateAccuracy.windowDays) -> Predicate<Block> {
        onDays(from: day.adding(days: -(days - 1)), through: day)
    }

    /// The blocks before `end` that `DayReview.unreviewedDays` needs to find
    /// every unreviewed day before it, given `reviews` (all of them, one row
    /// per reviewed day): the union of what these predicates fetch. So the
    /// fetch grows with what waits for review, not with history.
    ///
    /// Two kinds: undecided blocks, which make their day unreviewed whatever
    /// its reviews, and blocks on a day no review covers. The rest, decided
    /// blocks on reviewed days, are the bulk of history and change nothing.
    ///
    /// One predicate per `ReviewWindow`, so none binds more than
    /// `ReviewWindow.daysPerPredicate` review days, however long the history: one
    /// more predicate per that many reviewed days instead.
    static func reviewCandidates(
        before end: CalendarDay, reviews: [DayReview], perPredicate: Int = ReviewWindow.daysPerPredicate
    ) -> [Predicate<Block>] {
        let done: String? = Outcome.done.rawValue
        return ReviewWindow.windows(before: end, reviewedDays: reviews.map(\.day), perPredicate: perPredicate)
            .map { window in
                let start = window.start?.number ?? Int.min, end = window.end.number
                let reviewed = window.reviewedDays.map(\.number)
                return #Predicate<Block> { block in
                    block.dayNumber >= start && block.dayNumber < end
                        && (block.outcomeRaw == nil
                            || (block.outcomeRaw == done && block.actualMinutes == nil)
                            || !reviewed.contains(block.dayNumber))
                }
            }
    }
}

/// A stretch of days before some end and the review days in it, for
/// `Block.reviewCandidates`. The windows run back to back from the distant
/// past to the end, each starting on its first review day (the first with no
/// start), so a block's day can only match a review day of its own window.
nonisolated struct ReviewWindow: Equatable, Sendable {
    /// Review days per window: well under the 999 values an older SQLite
    /// binds in one statement, with room for the predicate's own.
    static let daysPerPredicate = 500

    /// Nil for the first window, which reaches back to the distant past.
    let start: CalendarDay?
    let end: CalendarDay
    /// Sorted, without duplicates, all in `start..<end`.
    let reviewedDays: [CalendarDay]

    /// At least one window, even without reviews. Review days from `end` on
    /// are dropped: no block there is fetched. Precondition: `perPredicate > 0`.
    static func windows(
        before end: CalendarDay, reviewedDays: [CalendarDay], perPredicate: Int = daysPerPredicate
    ) -> [ReviewWindow] {
        precondition(perPredicate > 0, "A window holds at least one review day")
        // A Set, because CloudKit sync can duplicate reviews.
        let days = Set(reviewedDays).filter { $0 < end }.sorted()
        let chunks = stride(from: 0, to: days.count, by: perPredicate).map {
            Array(days[$0 ..< min($0 + perPredicate, days.count)])
        }
        guard !chunks.isEmpty else { return [ReviewWindow(start: nil, end: end, reviewedDays: [])] }
        return chunks.indices.map { index in
            ReviewWindow(
                start: index == 0 ? nil : chunks[index][0],
                end: index + 1 < chunks.count ? chunks[index + 1][0] : end,
                reviewedDays: chunks[index]
            )
        }
    }
}
