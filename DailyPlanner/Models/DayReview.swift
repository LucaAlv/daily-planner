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
