import Foundation

/// Where Plan is in front, and what that means for a pending snooze,
/// decided purely. `EveningReminder` holds one and runs its answers.
nonisolated struct EveningReminderPlanPresence: Equatable, Sendable {
    /// What a snooze's add does once it's in.
    enum AfterAdd: Equatable, Sendable {
        case keep
        /// Plan came to the front while the add was in flight.
        case cancelPlanUp
        /// The reminder went off while the add was in flight.
        case cancelOff
    }

    /// Taken when the snooze is chosen, handed back to `afterAdd`.
    struct Mark: Equatable, Sendable {
        fileprivate let entries: Int
    }

    /// How long after a launch the window it opens may come up. Generous: the
    /// store and CloudKit load first.
    static let launchGrace: TimeInterval = 15

    /// The `RootView`s where Plan is selected and the window is frontmost.
    private var windows: Set<ObjectIdentifier> = []
    /// Goes up each time Plan comes to the front (no window to some).
    private var entries = 0
    private let launchOpensWindow: Bool
    private let launchedAt: TimeInterval
    /// The snooze was chosen during the launch grace of a launch that opens
    /// a window.
    private var launchedForSnooze = false

    /// `launchOpensWindow`: the Mac, which has no background-only launch, so
    /// a quit app launched for the Snooze action opens a window. iOS
    /// launches in the background and opens nothing. Times are uptimes
    /// (`ProcessInfo.systemUptime`).
    init(launchOpensWindow: Bool, launchedAt: TimeInterval) {
        self.launchOpensWindow = launchOpensWindow
        self.launchedAt = launchedAt
    }

    /// Plan is in front in some window: a reminder isn't shown.
    var isUp: Bool { !windows.isEmpty }

    /// Plan is selected in a frontmost window of `host`, or isn't any more.
    /// Returns whether a pending snooze is cancelled: only when Plan comes
    /// to the front, not on every update while it's there, and not in the
    /// window a launch for the snooze opened (it neither cancels nor counts
    /// as an entry for an add in flight).
    mutating func update(frontmost: Bool, host: ObjectIdentifier, at now: TimeInterval) -> Bool {
        guard frontmost else {
            windows.remove(host)
            return false
        }
        let entering = windows.isEmpty
        windows.insert(host)
        guard entering, !(launchedForSnooze && inLaunchGrace(now)) else { return false }
        entries += 1
        return true
    }

    /// The app resigns active: an app switch with Plan still selected must
    /// put its window back when the app returns, which is an entry.
    mutating func appResigned() {
        windows.removeAll()
    }

    /// The snooze was chosen and its add starts.
    mutating func snoozeChosen(at now: TimeInterval) -> Mark {
        if launchOpensWindow, inLaunchGrace(now) { launchedForSnooze = true }
        return Mark(entries: entries)
    }

    private func inLaunchGrace(_ now: TimeInterval) -> Bool {
        now - launchedAt < Self.launchGrace
    }

    /// The add is in: whether the cancel rule caught up with it meanwhile.
    /// Plan coming up wins over the reminder going off, for the log.
    func afterAdd(_ mark: Mark, isOn: Bool) -> AfterAdd {
        if entries != mark.entries { return .cancelPlanUp }
        return isOn ? .keep : .cancelOff
    }
}
