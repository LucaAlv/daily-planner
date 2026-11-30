/// A request to open the evening session, decided purely. `EveningReminder`
/// holds one; both entry points open it: a tap on the evening reminder and
/// the Open Evening Session intent (Shortcuts, Siri, the Action button).
nonisolated struct EveningSessionRequest: Equatable, Sendable {
    /// Where an open came from, for the log. The request treats both alike.
    enum Source: String, Sendable {
        case reminder, intent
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
}
