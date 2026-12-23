import Foundation
import SwiftData

/// Marks a day as reviewed. Days with blocks but no review, or with blocks
/// still undecided, are offered in the evening session and again on the next
/// morning's first launch.
@Model
final class DayReview {
    /// The reviewed calendar day, as a `CalendarDay` number; see `day`.
    var dayNumber: Int = 0
    var reviewedAt: Date = Date.now

    init(day: CalendarDay) {
        dayNumber = day.number
    }

    var day: CalendarDay {
        get { CalendarDay(number: dayNumber) }
        set { dayNumber = newValue.number }
    }
}

// MARK: - Reviewed since

extension DayReview {
    /// When some days were last reviewed, noted as an action is made on them.
    /// A day reviewed since is settled: undoing the action would open it
    /// again. Compared with what was noted then, not with the time of the
    /// action, so a review made on another device before it and synced after
    /// it counts too: it didn't know the action either.
    nonisolated struct Stamp {
        private let days: Set<Int>
        /// Nil when the reviews couldn't be read.
        private let latest: [Int: Date]?

        init(of days: Set<CalendarDay>, in context: ModelContext) {
            self.days = Set(days.map(\.number))
            latest = Self.latest(of: self.days, in: context)
        }

        /// Whether none of the days was reviewed since; false as well when
        /// that can't be read.
        func isCurrent(in context: ModelContext) -> Bool {
            guard let latest else { return false }
            return latest == Self.latest(of: days, in: context)
        }

        /// CloudKit can duplicate reviews, so each day's newest.
        private static func latest(of days: Set<Int>, in context: ModelContext) -> [Int: Date]? {
            var latest: [Int: Date] = [:]
            for day in days {
                let ofDay = FetchDescriptor<DayReview>(predicate: #Predicate { $0.dayNumber == day })
                guard let reviews = try? context.fetch(ofDay) else { return nil }
                latest[day] = reviews.map(\.reviewedAt).max()
            }
            return latest
        }
    }
}

// MARK: - Unreviewed days

extension DayReview {
    /// Days with blocks that need a review, oldest first: every past day, plus
    /// today when `includingToday` (the evening session). A day needs one when
    /// it has no review yet, or when one of its blocks is still undecided (a
    /// block added or unticked after the review), so no block can miss review
    /// for good. Blocks without a todo are ignored, since CloudKit can deliver
    /// a block before its todo.
    static func unreviewedDays(
        blocks: [Block], reviews: [DayReview], today: CalendarDay, includingToday: Bool
    ) -> [CalendarDay] {
        // A Set, because CloudKit sync can duplicate reviews (no unique constraint).
        let reviewed = Set(reviews.map(\.day))
        var due: Set<CalendarDay> = []
        var undecided: Set<CalendarDay> = []
        for block in blocks where block.todo != nil {
            let day = block.day
            guard includingToday ? day <= today : day < today else { continue }
            due.insert(day)
            if block.isUndecided { undecided.insert(day) }
        }
        return due.subtracting(reviewed).union(undecided).sorted()
    }
}
