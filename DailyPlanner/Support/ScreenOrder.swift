import Foundation
import Observation

/// Which of a navigation stack's screens is in front, for one that has to
/// close once it is (`WhileStored`). Told by each screen as it appears and
/// disappears: iOS says that of a screen covered by another too, the Mac only
/// of one that's popped, and both come out the same here.
@Observable
final class ScreenOrder {
    private var shown: [UUID] = []

    /// The screen appeared, or came back from under another.
    func appeared(_ screen: UUID) {
        shown.removeAll { $0 == screen }
        shown.append(screen)
    }

    func disappeared(_ screen: UUID) {
        shown.removeAll { $0 == screen }
    }

    func isInFront(_ screen: UUID) -> Bool { shown.last == screen }
}
