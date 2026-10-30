import Foundation
import SwiftData

/// Marks a day as reviewed. Days with blocks but no review are offered in the
/// evening session and again on the next morning's first launch.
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
    /// Days that have blocks but no review, oldest first: every past day, plus
    /// today when `includingToday` (the evening session). Blocks without a todo
    /// are ignored, since CloudKit can deliver a block before its todo.
    static func unreviewedDays(blocks: [Block], reviews: [DayReview], today: Date, includingToday: Bool) -> [Date] {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: today)
        // A Set, because CloudKit sync can duplicate reviews (no unique constraint).
        let reviewed = Set(reviews.map { calendar.startOfDay(for: $0.day) })
        let days = blocks.compactMap { block -> Date? in
            guard block.todo != nil else { return nil }
            let day = calendar.startOfDay(for: block.day)
            let isDue = includingToday ? day <= startOfToday : day < startOfToday
            return isDue ? day : nil
        }
        return Set(days).subtracting(reviewed).sorted()
    }
}
