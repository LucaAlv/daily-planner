import Foundation
import SwiftData

/// Marks a day as reviewed. Days with blocks but no review, or with blocks
/// still undecided, are offered in the evening session and again on the next
/// morning's first launch.
@Model
final class DayReview {
    var day: Date = Date.distantPast
    var reviewedAt: Date = Date.now

    init(day: Date) {
        self.day = Calendar.current.startOfDay(for: day)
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
    static func unreviewedDays(blocks: [Block], reviews: [DayReview], today: Date, includingToday: Bool) -> [Date] {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: today)
        // A Set, because CloudKit sync can duplicate reviews (no unique constraint).
        let reviewed = Set(reviews.map { calendar.startOfDay(for: $0.day) })
        var due: Set<Date> = []
        var undecided: Set<Date> = []
        for block in blocks where block.todo != nil {
            let day = calendar.startOfDay(for: block.day)
            guard includingToday ? day <= startOfToday : day < startOfToday else { continue }
            due.insert(day)
            if block.isUndecided { undecided.insert(day) }
        }
        return due.subtracting(reviewed).union(undecided).sorted()
    }
}
