import Foundation
import SwiftData

// Bounded block fetches. History only grows, so no screen fetches every block
// ever stored: each fetches what it reads through one of these predicates.
// The Swift helpers (`timeline`, `review`, `unreviewedDays`, …) still run on
// the result, so a predicate has to match everything they would keep from all
// blocks, and may match more; `BlockScopeTests` pins that.

extension Block {
    /// Blocks on the calendar day containing `day`. A stored day in
    /// `start..<next start` is exactly what `startOfDay(for: $0.day) == start`
    /// keeps, so this matches what the day helpers filter, a day stored in
    /// another time zone included.
    static func onDay(_ day: Date, calendar: Calendar = .current) -> Predicate<Block> {
        onDays(from: day, through: day, calendar: calendar)
    }

    /// Blocks on the calendar days from `first` through `last`, both included.
    static func onDays(from first: Date, through last: Date, calendar: Calendar = .current) -> Predicate<Block> {
        let start = calendar.startOfDay(for: first)
        // By calendar day, never `+ 86400`, which is wrong across a DST change.
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: last)) ?? .distantFuture
        return #Predicate { $0.day >= start && $0.day < end }
    }

    /// What a review of `day` reads: the day's own blocks, and the earlier
    /// days `EstimateAccuracy.earlierSample` samples (`days` in all, the
    /// reviewed day included).
    static func reviewWindow(
        endingOn day: Date, days: Int = EstimateAccuracy.windowDays, calendar: Calendar = .current
    ) -> Predicate<Block> {
        let last = calendar.startOfDay(for: day)
        let first = calendar.date(byAdding: .day, value: -(days - 1), to: last) ?? last
        return onDays(from: first, through: last, calendar: calendar)
    }

    /// The blocks before `end` that `DayReview.unreviewedDays` needs to find
    /// every unreviewed day before it, given `reviews` (all of them, one row
    /// per reviewed day). So the fetch grows with what waits for review, not
    /// with history.
    ///
    /// Two kinds: undecided blocks, which make their day unreviewed whatever
    /// its reviews, and blocks whose stored day matches no review's stored
    /// day. A day with blocks and no review always has one of the second kind:
    /// a block on a reviewed day shares its stored day with the review unless
    /// a time zone change moved one of them, and then it's fetched anyway and
    /// `unreviewedDays` decides by calendar day. The rest, decided blocks on
    /// reviewed days, are the bulk of history and change nothing.
    static func reviewCandidates(before end: Date, reviews: [DayReview]) -> Predicate<Block> {
        let reviewed = reviews.map(\.day)
        let done: String? = Outcome.done.rawValue
        return #Predicate { block in
            block.day < end
                && (block.outcomeRaw == nil
                    || (block.outcomeRaw == done && block.actualMinutes == nil)
                    || !reviewed.contains(block.day))
        }
    }
}
