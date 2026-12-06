import Observation

/// A screen something outside the app asked to open: the Backlog and Evening
/// Session controls (`OpenBacklogIntent`, `OpenEveningSessionControlIntent`),
/// whose intents run in the app's process. `RootView` takes it when it comes
/// in or at the next activation, and hands `.eveningSession` to
/// `EveningReminder.openSession(from: .control)`.
@Observable
final class ScreenRequest {
    enum Screen: Equatable {
        case backlog
        case eveningSession
    }

    static let shared = ScreenRequest()

    private(set) var pending: Screen?

    func open(_ screen: Screen) {
        pending = screen
    }

    /// The pending screen, once: it's cleared as it's read.
    func take() -> Screen? {
        defer { pending = nil }
        return pending
    }
}
