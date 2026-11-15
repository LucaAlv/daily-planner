import Foundation

/// What a saved edit did. `BlockEditing` saves each change at once, and the
/// store is local, so a failed save leaves the change in memory for the next
/// save to retry: it changed, but isn't saved yet. Haptics and plain
/// announcements wait for `.saved`.
nonisolated enum EditResult: Equatable, Sendable {
    /// Refused or a no-op: nothing was written.
    case unchanged
    case saved
    /// Changed in memory; the save failed and was logged.
    case unsaved

    var changed: Bool { self != .unchanged }

    /// `text` for a saved edit, with ", not saved yet" for an unsaved one, and
    /// nil when nothing changed, so nothing is announced.
    func announcement(_ text: String) -> String? {
        switch self {
        case .unchanged: nil
        case .saved: text
        case .unsaved: "\(text), not saved yet"
        }
    }
}
