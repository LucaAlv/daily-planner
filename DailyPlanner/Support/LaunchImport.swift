import Foundation

/// Whether the store has had its chance to hear from iCloud since launch, or
/// on iPhone and iPad since the last return from the background, so the
/// weekly session can be offered (`WeeklySession.dueWeek`).
///
/// The launch reads the store before its first import lands: on 28 November
/// the iPhone offered Goals for the Month and for the Week that the Mac had
/// planned two minutes earlier, 2 s before the import brought the plans.
/// Coming back from the background imports within about 2 s too
/// (`StoreSyncRefresh`), and a late or offline device takes longer.
///
/// It holds from arming, when the store has opened at launch, until the first
/// import after it ends, a failed one included (offline fails fast), or until
/// `cap` has passed (an import that never comes, or an event the watcher
/// missed). Without an iCloud account, read since arming, it doesn't hold
/// at all (`account(from:)`). Not armed,
/// and in a build that doesn't sync (`StoreSync.syncs`), it never holds. Run
/// by `LaunchImportWatch`.
nonisolated struct LaunchImport: Equatable, Sendable {
    /// How long it holds without an import.
    static let cap: Duration = .seconds(10)

    /// A point in time on both clocks: the wall clock, which CloudKit's
    /// import events are dated on, and the continuous clock, which the cap
    /// is measured on, so setting the clock back doesn't stretch the hold.
    struct Moment: Equatable, Sendable {
        var date: Date
        var instant: ContinuousClock.Instant

        static var now: Moment { Moment(date: .now, instant: .now) }
    }

    /// An iCloud account answer, and when it came on the continuous clock
    /// (`SyncState.accountReadAt`); nil before any.
    struct AccountAnswer: Equatable, Sendable {
        var account: SyncAccount
        var readAt: ContinuousClock.Instant?
    }

    let syncs: Bool
    /// Launch, or the last return from the background; nil until armed,
    /// when nothing holds.
    private(set) var armedAt: Moment?
    private(set) var settledByImport = false
    /// Every import end since launch, never reset.
    private(set) var importsEnded = 0
    /// After a return from the background, only an import that started since
    /// settles the hold: one already running may have fetched before the
    /// other device's change. At launch the store opens with the process, so
    /// any import ending after it counts.
    private(set) var needsNewImport = false

    /// Not armed yet: it doesn't hold until `arm(at:)`.
    init(syncs: Bool) {
        self.syncs = syncs
    }

    /// Armed at launch.
    init(syncs: Bool, launchedAt: Moment) {
        self.init(syncs: syncs)
        arm(at: launchedAt)
    }

    /// The store has opened: holds until an import ends after `moment`, or
    /// `cap` passes. One that ended before doesn't settle it.
    mutating func arm(at moment: Moment) {
        armedAt = moment
        settledByImport = false
        needsNewImport = false
    }

    /// An import ended, successful or not: settles the current hold if it
    /// ended after arming and, after a return, started after it too. Event
    /// dates are wall-clock, so after the clock is set back during a hold an
    /// import's end can read earlier than `armedAt`: it doesn't settle the
    /// hold then, and the cap ends it.
    mutating func importEnded(startedAt start: Date, endedAt end: Date) {
        importsEnded += 1
        guard let armed = armedAt?.date else { return }
        if end >= armed, !needsNewImport || start >= armed { settledByImport = true }
    }

    /// Back from the background (iPhone and iPad): holds again until an
    /// import that starts from now ends, or `cap` passes.
    mutating func rearm(at moment: Moment) {
        armedAt = moment
        settledByImport = false
        needsNewImport = true
    }

    /// When the hold ends without an import.
    var capEnds: ContinuousClock.Instant? { armedAt.map { $0.instant + Self.cap } }

    /// Whether the store is still waiting to hear from iCloud: no import has
    /// ended since arming and `cap` hasn't passed on the continuous clock.
    /// Plan's Start waits while it holds. Without an iCloud account
    /// (`account(from:)`) no import comes, so it doesn't; asked each time,
    /// so a sign-in later (the account checked again) holds again within the
    /// cap.
    func isHolding(now: Moment, account: SyncAccount) -> Bool {
        guard syncs, account != .noAccount, !settledByImport, let capEnds else { return false }
        return now.instant < capEnds
    }

    /// The account the hold goes by. A "no account" answer read before the
    /// current arming may be stale: back from the background, the person
    /// may have signed in meanwhile, and the return's own check hasn't
    /// answered yet. It counts as still being checked until one read since
    /// comes; every other answer counts as it is.
    func account(from answer: AccountAnswer) -> SyncAccount {
        guard answer.account == .noAccount, let armed = armedAt?.instant else { return answer.account }
        guard let readAt = answer.readAt, readAt >= armed else { return .checking }
        return .noAccount
    }

    /// Whether the weekly session may be offered. `fetchedThrough` is the
    /// `importsEnded` the caller's fresh `PeriodPlan` fetch was made at: the
    /// gate stays shut until that fetch has caught up, so the pages never
    /// show for a frame between an import and the fetch after it.
    func isReady(now: Moment, account: SyncAccount, fetchedThrough: Int) -> Bool {
        fetchedThrough == importsEnded && !isHolding(now: now, account: account)
    }
}
