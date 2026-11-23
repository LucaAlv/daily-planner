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
