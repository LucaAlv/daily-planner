import Foundation

/// Whether the store heard from iCloud recently enough for Siri, a shortcut or
/// an agent to act on it, and how long a write waits when it didn't (#171).
///
/// `LaunchImport` holds after a launch and a return to the foreground. An
/// intent that wakes a suspended iPhone app is neither, and a hidden Mac app
/// never checks (`StoreSyncRefresh`): its store can be hours behind, and
/// nothing would import. So the action asks for an import itself, and a write
/// waits until one ends or the cap passes. Run by `StoreSyncRefresher`, which
/// asks.
///
/// A hold apart from `LaunchImport`'s, never that one armed again: it also
/// gates the weekly session and Plan's Start, and an agent's write would put
/// "Checking iCloud…" in front of whoever is using the app.
nonisolated struct FreshImport: Equatable, Sendable {
    /// How old the data may be. As old as the app shows it behind another
    /// app's window: CloudKit is known to take a check a minute, and throttles
    /// apps that sync much more (TN3163). So twenty changes in a row ask and
    /// wait once.
    static let limit = StoreSyncRefresh.visibleInterval

    /// When the last import that ran no longer than the limit ended, whatever
    /// started it, failed or not.
    private(set) var lastImport: Date?
    /// When the last one that worked started: what it brought is that old.
    private(set) var lastSuccess: Date?
    /// When the app last asked for one, or launched, which imports by itself.
    private(set) var lastRequest: Date?
    /// The request a write waits on; nil once an import answered it.
    private(set) var heldFrom: LaunchImport.Moment?

    mutating func launched(at date: Date) {
        lastRequest = date
    }

    /// Whether an action should ask for an import. Not again within the limit
    /// when the last request brought none or a failed one, so while iCloud
    /// doesn't answer, at most one write a minute waits for the cap.
    func isDue(at date: Date) -> Bool {
        StoreSyncRefresh.isDue(presence: .visible, lastImport: lastImport, lastRequest: lastRequest, now: date)
    }

    /// The app asks for an import, for an action or by its own timer. It's
    /// waited for only when there was none for longer than the limit: in
    /// front the timer asks every 20 s, also while nothing answers.
    mutating func asked(at moment: LaunchImport.Moment) {
        if isDue(at: moment.date) { heldFrom = moment }
        lastRequest = moment.date
    }

    /// Failed or not, it ends the hold: another try wouldn't come sooner.
    /// Unless it started longer before the hold than the limit, as one that
    /// was running when the iPhone suspended the app: it may have fetched
    /// before the other device's change. For the same reason one that took
    /// longer than the limit doesn't count as heard from iCloud, or a write
    /// just after the app wakes would neither ask nor wait. One that really
    /// ran that long costs an extra request.
    mutating func importEnded(startedAt start: Date, endedAt end: Date, succeeded: Bool) {
        if end.timeIntervalSince(start) < Self.limit { lastImport = end }
        if succeeded { lastSuccess = start }
        if let held = heldFrom?.date, held.timeIntervalSince(start) < Self.limit { heldFrom = nil }
    }

    /// With `LaunchImport`'s cap, on the continuous clock as there.
    func isHolding(at moment: LaunchImport.Moment) -> Bool {
        heldFrom.map { moment.instant < $0.instant + LaunchImport.cap } ?? false
    }

    /// Whether other devices' latest changes may not be here yet: no import
    /// that worked started within the limit, or since launch.
    func isBehind(at date: Date) -> Bool {
        lastSuccess.map { date.timeIntervalSince($0) >= Self.limit } ?? true
    }
}
