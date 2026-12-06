/// A request to open the evening session, decided purely. `EveningReminder`
/// holds one; three entry points open it: a tap on the evening reminder, the
/// Open Evening Session intent (Shortcuts, Siri, the Action button) and the
/// Evening Session control (Control Center, the Lock Screen, the Action
/// button), which reaches it through `ScreenRequest` and `RootView`.
nonisolated struct EveningSessionRequest: Equatable, Sendable {
    /// Where an open came from, for the log. The request treats all alike.
    enum Source: String, Sendable {
        case reminder, intent, control
    }

    /// The app-level moments that drop an open nobody took. The raw value is
    /// the log's reason.
    enum Departure: String, Sendable {
        /// Covers an app switch, Control Center and the Mac's app switch.
        case resignActive = "resign-active"
        /// For an open that arrived while the app was already inactive
        /// (Siri over the app on iOS): no resign-active follows it.
        case enterBackground = "background"
    }

    /// Goes up on every open; the Backlog's Recently Completed sheet closes
    /// when it changes.
    private(set) var opens = 0
    /// An open nobody has taken yet; the `RootView` the rules pick takes it once.
    private(set) var isPending = false

    mutating func open(from source: Source) {
        opens += 1
        isPending = true
    }

    /// Whether an open was waiting, clearing it: the `RootView` that takes it
    /// opens the session.
    mutating func take() -> Bool {
        let was = isPending
        isPending = false
        return was
    }

    /// Clears an open nobody took, so it never pulls you to Plan hours later
    /// (the app resigned active, or the Mac found no window). Returns whether
    /// one was waiting, for the log.
    mutating func drop() -> Bool {
        take()
    }

    /// The app left the front: drops an open nobody took, returning whether
    /// one was waiting, for the log.
    mutating func appLeft(_ departure: Departure) -> Bool {
        drop()
    }
}
