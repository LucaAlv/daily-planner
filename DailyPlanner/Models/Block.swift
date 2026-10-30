import Foundation
import SwiftData

/// One placement of a todo on a specific day. Rescheduling creates a new block
/// instead of editing the old one, so past days stay intact for review stats.
@Model
final class Block {
    enum Outcome: String {
        case done
        /// Rescheduled to another day during review.
        case moved
        /// Sent back to the backlog during review.
        case backlog
        case dropped
    }

    var id: UUID = UUID()
    /// Start of the calendar day this block belongs to.
    var day: Date = Date.distantPast
    /// Minutes after midnight; nil means "anytime" on that day.
    var startMinute: Int?
    var plannedMinutes: Int = 30
    /// Raw `Outcome`; nil while the block is still open.
    var outcomeRaw: String?
    /// Entered during review, since overlapping blocks make timestamps unreliable.
    var actualMinutes: Int?
    var completedAt: Date?
    var todo: Todo?

    init(todo: Todo, day: Date, startMinute: Int?, plannedMinutes: Int) {
        self.todo = todo
        self.day = Calendar.current.startOfDay(for: day)
        self.startMinute = startMinute
        self.plannedMinutes = plannedMinutes
    }

    var outcome: Outcome? {
        get { outcomeRaw.flatMap(Outcome.init(rawValue:)) }
        set { outcomeRaw = newValue?.rawValue }
    }

    var isAnytime: Bool { startMinute == nil }

    /// No outcome yet. Checks the raw value so an outcome this build doesn't
    /// know (e.g. synced from a newer version) still counts as closed.
    var isOpen: Bool { outcomeRaw == nil }
}
