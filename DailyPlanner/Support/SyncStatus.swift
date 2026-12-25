import CloudKit
import Foundation

/// The iCloud account, as Settings tells it apart. `checking` until the first
/// read.
nonisolated enum SyncAccount: Equatable, Sendable {
    case checking, available, noAccount, restricted, temporarilyUnavailable, couldNotDetermine

    init(_ status: CKAccountStatus) {
        switch status {
        case .available: self = .available
        case .noAccount: self = .noAccount
        case .restricted: self = .restricted
        case .temporarilyUnavailable: self = .temporarilyUnavailable
        case .couldNotDetermine: self = .couldNotDetermine
        @unknown default: self = .couldNotDetermine
        }
    }
}

nonisolated extension SyncAccount {
    /// Whether nothing syncs until the account changes: there's none, or
    /// Screen Time or a profile keeps the app from it.
    var isMissing: Bool { self == .noAccount || self == .restricted }

    /// Whether the last answer was one of those.
    static let noAccountKey = "iCloudNoAccount"

    /// Keeps an answer for the next launch's `orRemembered`, unless it names
    /// no account state.
    func remember(in defaults: UserDefaults) {
        switch self {
        case .available, .noAccount, .restricted: defaults.set(isMissing, forKey: Self.noAccountKey)
        case .checking, .temporarilyUnavailable, .couldNotDetermine: break
        }
    }

    /// While checking, an earlier "no account" still counts: Siri can read
    /// the plan before a launch's first answer, and would speak of other
    /// devices where there are none (`StoreSyncRefresher.isBehind`).
    func orRemembered(in defaults: UserDefaults) -> SyncAccount {
        self == .checking && defaults.bool(forKey: Self.noAccountKey) ? .noAccount : self
    }
}

/// Why a sync event failed, as far as Settings tells it apart.
nonisolated enum SyncProblem: Equatable, Sendable {
    case storageFull
    case notAuthenticated
    case offline
    /// Throttled, or the service is busy: nothing the person can do.
    case busy
    /// Any other error, by its innermost domain and code.
    case other(domain: String, code: Int)
    /// A partial failure that names no item: often iCloud storage being
    /// full, by forum reports, but nothing says so.
    case unexplained

    /// Core Data reports CloudKit's errors wrapped in its own
    /// (`NSUnderlyingErrorKey`), so the first CloudKit error down the chain
    /// counts; with none, the innermost error.
    static func classify(_ error: Error) -> SyncProblem {
        var error = error as NSError
        while error.domain != CKErrorDomain, let inner = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            error = inner
        }
        guard error.domain == CKErrorDomain, let code = CKError.Code(rawValue: error.code) else {
            return .other(domain: error.domain, code: error.code)
        }
        switch code {
        case .quotaExceeded: return .storageFull
        case .notAuthenticated, .accountTemporarilyUnavailable: return .notAuthenticated
        case .networkUnavailable, .networkFailure: return .offline
        case .requestRateLimited, .serviceUnavailable, .zoneBusy: return .busy
        case .partialFailure: return classifyPartial(error)
        default: return .other(domain: error.domain, code: error.code)
        }
    }

    /// The worst of the items' errors. `batchRequestFailed` (22) only marks
    /// the items that failed because another one did.
    private static func classifyPartial(_ error: NSError) -> SyncProblem {
        let items = (error.userInfo[CKPartialErrorsByItemIDKey] as? NSDictionary)?.allValues
            .compactMap { $0 as? NSError } ?? []
        guard !items.isEmpty else { return .unexplained }
        let real = items
            .filter { !($0.domain == CKErrorDomain && $0.code == CKError.Code.batchRequestFailed.rawValue) }
            .sorted { ($0.domain, $0.code) < ($1.domain, $1.code) }
            .map(classify)
        return real.max { $0.rank < $1.rank } ?? .other(domain: CKErrorDomain, code: CKError.Code.partialFailure.rawValue)
    }

    /// A success of any kind proves the network, the service or the sign-in
    /// works again.
    var isClearedByAnySuccess: Bool {
        switch self {
        case .offline, .busy, .notAuthenticated: true
        default: false
        }
    }

    /// Which one Settings names when several kinds of event failed.
    var rank: Int {
        switch self {
        case .storageFull: 3
        case .notAuthenticated: 2
        case .other, .unexplained: 1
        case .offline, .busy: 0
        }
    }
}

/// The three kinds of event `NSPersistentCloudKitContainer` reports.
nonisolated enum SyncEventKind: Equatable, Sendable {
    case setup, `import`, export
}

/// A failure Settings names: what went wrong, and in which kind of event.
nonisolated struct SyncFailure: Equatable, Sendable {
    let problem: SyncProblem
    let kind: SyncEventKind
}

/// The failures recorded since the last reset, by kind of event, from the
/// finished events.
nonisolated struct SyncFailures: Equatable, Sendable {
    private var byKind: [SyncEventKind: SyncProblem] = [:]

    var isEmpty: Bool { byKind.isEmpty }

    /// A failure replaces its kind's, except that `offline`, `busy` or
    /// `notAuthenticated` doesn't replace a worse one: any success clears
    /// them, and the worse one, still unresolved, would go with them. A
    /// success clears its kind's, and
    /// `offline`, `busy` and `notAuthenticated` under every kind, since it
    /// proves the network, the service and the sign-in work (a sign-in
    /// failure can finish after the account changed, from an operation that
    /// started before). Only an export, an upload, proves there's room
    /// in iCloud again, so only it clears `storageFull`, under every kind.
    mutating func record(_ kind: SyncEventKind, error: SyncProblem?) {
        if let error {
            if error.isClearedByAnySuccess, let recorded = byKind[kind], recorded.rank > error.rank { return }
            byKind[kind] = error
            return
        }
        byKind = byKind.filter { recorded, problem in
            if problem.isClearedByAnySuccess { return false }
            return problem == .storageFull ? kind != .export : recorded != kind
        }
    }

    mutating func reset() {
        byKind = [:]
    }

    /// The one Settings names.
    /// The one Settings names: storage full, then signing in, then any
    /// other error, then offline or busy. Within a rank a setup comes first
    /// (sync couldn't start), then an export (its storage hint).
    var worst: SyncFailure? {
        let order: [SyncEventKind] = [.setup, .export, .import]
        let recorded = order.compactMap { kind in byKind[kind].map { SyncFailure(problem: $0, kind: kind) } }
        guard let rank = recorded.map(\.problem.rank).max() else { return nil }
        return recorded.first { $0.problem.rank == rank }
    }
}

/// What the app knows about sync: the account and the events since the last
/// reset. Every change goes through its methods, so the order they come in is
/// tested here rather than in the monitor that feeds them.
nonisolated struct SyncState: Equatable, Sendable {
    private(set) var account: SyncAccount = .checking
    /// When `account` last took an answer, on the continuous clock; nil
    /// while checking after launch or an account change. The import hold
    /// tells a stale "no account" by it (`LaunchImport.account(from:)`).
    private(set) var accountReadAt: ContinuousClock.Instant?
    private(set) var failures = SyncFailures()
    /// A setup, import or export worked since the last reset: until one has,
    /// nothing says sync works.
    private(set) var hasSucceeded = false
    /// Tags each account check, so only the latest one's answer counts.
    private(set) var generation = 0
    /// The last answer that named an account state, which a later answer is
    /// compared with.
    private(set) var lastDefiniteAccount: SyncAccount?
    /// The signed-in user that answer or an earlier one of the same state
    /// named, when it could be read.
    private var lastDefiniteUser: String?
    /// What the events since the oldest unanswered check began recorded:
    /// they're the account's that the checks answer for, so they survive its
    /// start-over.
    private var failuresSinceCheck = SyncFailures()
    private var succeededSinceCheck = false
    /// The checks begun since the last account change that haven't answered.
    private var pendingChecks: Set<Int> = []
    /// iCloud's key-value store, which carries the evening start and the
    /// planning day (`SettingsSync`), reported a quota violation. Nothing
    /// reports it clearing, so it stays until the next launch or until the
    /// store reports an account change (`keyValueStoreChanged`), since the
    /// quota belongs to the account. Not reset by the CloudKit account's
    /// answers (`accountChanged`, `accountRead`) or events: those can be a
    /// passing outage of the same account.
    private(set) var settingsQuotaExceeded = false

    /// The account may have changed (`.CKAccountChanged`), so a check already
    /// started answers for the old one. The notice also comes when the account
    /// is only briefly unavailable (Apple's `CKAccountStatus` docs), so it
    /// forgets nothing itself: the next answer starts over when it names
    /// another account.
    mutating func accountChanged() {
        account = .checking
        accountReadAt = nil
        generation += 1
        pendingChecks = []
    }

    /// Starts an account check; pass its tag to the answer. The Mac checks
    /// on every switch back to the app, so a check can start while another
    /// is unanswered: the window then stays open from the older one, whose
    /// events are the same account's.
    mutating func beginCheck() -> Int {
        generation += 1
        if pendingChecks.isEmpty {
            failuresSinceCheck.reset()
            succeededSinceCheck = false
        }
        pendingChecks.insert(generation)
        return generation
    }

    /// An answer that names another account than the last one means the
    /// account changed, so what was recorded before its check began is
    /// forgotten; the events since are the new account's. Another account is
    /// another account state, or another signed-in user: a switch posts a
    /// notice for the sign-out and one for the sign-in, so the sign-out's
    /// `noAccount` answer can come too late to count, and only the user tells
    /// the two accounts apart. A user that couldn't be read (nil) is taken to
    /// be the last one. The first answer after launch doesn't start over: the
    /// events before it are this account's. `temporarilyUnavailable` names no
    /// account state either: the same account comes back from it.
    ///
    /// - Parameters:
    ///   - user: the signed-in user's record name
    ///     (`CKContainer.userRecordID()`), for an available account.
    ///   - instant: when the answer came (`accountReadAt`).
    mutating func accountRead(
        _ status: SyncAccount, user: String? = nil, generation: Int, at instant: ContinuousClock.Instant = .now
    ) {
        pendingChecks.remove(generation)
        guard generation == self.generation else { return }
        if status != .checking, status != .couldNotDetermine, status != .temporarilyUnavailable {
            let sameState = lastDefiniteAccount == status
            let sameUser = user == nil || lastDefiniteUser == nil || user == lastDefiniteUser
            if lastDefiniteAccount != nil, !(sameState && sameUser) {
                failures = failuresSinceCheck
                hasSucceeded = succeededSinceCheck
            }
            lastDefiniteAccount = status
            lastDefiniteUser = sameState ? user ?? lastDefiniteUser : user
        }
        account = status
        accountReadAt = instant
    }

    /// Names no account state, so nothing starts over.
    mutating func accountCheckFailed(generation: Int, at instant: ContinuousClock.Instant = .now) {
        pendingChecks.remove(generation)
        guard generation == self.generation else { return }
        account = .couldNotDetermine
        accountReadAt = instant
    }

    /// iCloud's key-value store reported a change
    /// (`NSUbiquitousKeyValueStore.didChangeExternallyNotification`). Only a
    /// quota violation is a problem. An account change clears it: the quota
    /// belongs to the account, and the new one starts empty. The other
    /// reasons (server, initial download), a missing one and unknown ones
    /// change nothing.
    mutating func keyValueStoreChanged(reason: Int?) {
        switch reason {
        case NSUbiquitousKeyValueStoreQuotaViolationChange: settingsQuotaExceeded = true
        case NSUbiquitousKeyValueStoreAccountChange: settingsQuotaExceeded = false
        default: break
        }
    }

    /// A finished event; `error` nil for a success.
    mutating func record(_ kind: SyncEventKind, error: SyncProblem?) {
        failures.record(kind, error: error)
        failuresSinceCheck.record(kind, error: error)
        if error == nil {
            hasSucceeded = true
            succeededSinceCheck = true
        }
    }
}

/// What Settings shows for iCloud sync: the status, the line under it, the
/// note about signing out, and the Mac's button. Pure, so the hostless tests
/// pin every row of the table.
///
/// The first that applies wins: a build that doesn't sync, then a store that
/// isn't open, then the account, then the worst recorded failure, then
/// whether anything worked yet.
nonisolated struct SyncStatus: Equatable, Sendable {
    enum Platform: Equatable, Sendable { case iOS, macOS }

    /// The Status row's value.
    let value: String
    /// The line under it: what the state means for the person's data, and
    /// what to do.
    let explanation: String?
    let isError: Bool
    /// The section's footer, one paragraph each; empty for none.
    let footer: [String]
    /// "Open System Settings", on the Mac.
    let showsSettingsButton: Bool
    /// A second row, when iCloud's key-value store can't take the settings it
    /// carries. Only with an available account: otherwise the Status row
    /// already says why nothing syncs, and names the settings.
    private(set) var settingsNote: SettingsNote?

    struct SettingsNote: Equatable, Sendable {
        let value: String
        let explanation: String
    }

    init(syncs: Bool, state: SyncState, platform: Platform, storeIsOpen: Bool = true) {
        self.init(rowFor: syncs, state: state, platform: platform, storeIsOpen: storeIsOpen)
        if syncs, state.account == .available, state.settingsQuotaExceeded {
            // Not Storage Full's words or advice: this is the app's own
            // key-value limit, and nothing the person can free up.
            settingsNote = SettingsNote(
                value: "Not Syncing",
                explanation: "iCloud has no more room for Daily Planner's settings, so the evening session's start time and the planning day don't reach your other devices. They're saved on this device."
            )
        }
    }

    private init(rowFor syncs: Bool, state: SyncState, platform: Platform, storeIsOpen: Bool) {
        guard syncs else {
            self.init("Off", "This build keeps its data on this device and doesn't sync.")
            return
        }
        guard storeIsOpen else {
            // No event comes, so "Checking…" would never end.
            self.init("Not Syncing", "Sync starts again once Daily Planner can open your data.", isError: true)
            return
        }
        switch state.account {
        case .checking:
            self.init("Checking…")
        case .noAccount:
            // Nothing synced is on the device, so the footer has nothing to say.
            self.init(
                "iCloud Off",
                "This device isn't signed in to iCloud, or iCloud is off for Daily Planner. New changes stay on this device, and so do the evening session's start time and the planning day. What was synced before is still in iCloud and comes back when iCloud is on again with the same Apple Account.",
                path: "To turn it on, open the Settings app and sign in at the top, or tap your name, then iCloud.",
                platform: platform
            )
        case .restricted:
            self.init("Restricted", "Screen Time or a device profile blocks iCloud for Daily Planner. Your data stays on this device, the evening session's start time and planning day included.")
        case .temporarilyUnavailable:
            self.init(signInNeededOn: platform)
        case .couldNotDetermine:
            self.init("Couldn't Check", "Your iCloud account couldn't be read. Daily Planner checks again when it next opens.")
        case .available:
            self.init(available: state, platform: platform)
        }
    }

    private init(available state: SyncState, platform: Platform) {
        let saved = "Your changes are saved on this device."
        guard let failure = state.failures.worst else {
            if state.hasSucceeded {
                self.init(
                    "On", "Your plans, tasks and goals sync to your devices signed in to the same Apple Account.",
                    footer: [Self.signOutNote]
                )
            } else {
                self.init("Checking…", footer: [Self.signOutNote])
            }
            return
        }
        let footer = [Self.signOutNote, Self.lossNote]
        switch failure.problem {
        case .storageFull:
            self.init(
                "iCloud Storage Full",
                "Changes made since your iCloud storage filled up stay on this device until there's room. Free up space or upgrade iCloud storage.",
                isError: true, footer: footer, path: Self.storagePath, platform: platform
            )
        case .notAuthenticated:
            self.init(signInNeededOn: platform)
        case .other, .unexplained:
            let code = switch failure.problem {
            case .other(let domain, let code): "\(domain) \(code)"
            default: "\(CKErrorDomain) \(CKError.Code.partialFailure.rawValue)"
            }
            if failure.kind == .setup {
                // Setup isn't known to retry.
                self.init(
                    "Not Syncing",
                    "Sync couldn't start (error \(code)). Quit and reopen Daily Planner to try again. \(saved)",
                    isError: true, footer: footer
                )
            } else if failure.problem == .unexplained, failure.kind == .export {
                // An upload that failed without naming why: often a full
                // iCloud, by forum reports.
                self.init(
                    "Not Syncing",
                    "The last sync failed (error \(code)). Daily Planner tries again with the next change. \(saved) If your iCloud storage is full, free up space or upgrade it.",
                    isError: true, footer: footer, path: Self.storagePath, platform: platform
                )
            } else {
                self.init(
                    "Not Syncing",
                    "The last sync failed (error \(code)). Daily Planner tries again with the next change. \(saved)",
                    isError: true, footer: footer
                )
            }
        case .offline:
            self.init("Waiting for Network", "This device seems to be offline. \(saved)", footer: footer)
        case .busy:
            self.init("iCloud Busy", "iCloud asked Daily Planner to wait. \(saved)", footer: footer)
        }
    }

    private init(signInNeededOn platform: Platform) {
        self.init(
            "Sign-In Needed",
            "iCloud needs you to confirm your Apple Account before sync continues. Your changes, the evening session's start time and the planning day included, are saved on this device.",
            isError: true, footer: [Self.signOutNote, Self.lossNote],
            path: "Open the Settings app and tap your name.", platform: platform
        )
    }

    /// Core Data removes a signed-out account's synced data from the device,
    /// by design (forum reports; not checked on a device).
    private static let signOutNote = "Signing out of iCloud removes the synced data from this device. What reached iCloud stays there and comes back when you sign in again with the same Apple Account."
    private static let lossNote = "Changes that haven't reached iCloud yet would be lost."
    private static let storagePath = "In the Settings app, tap your name, then iCloud."

    /// - Parameters:
    ///   - path: where to fix it. iOS has no public link to the Apple Account
    ///     page, so the line ends with the way there; the Mac shows the
    ///     button instead.
    private init(
        _ value: String, _ explanation: String? = nil, isError: Bool = false, footer: [String] = [],
        path: String? = nil, platform: Platform = .iOS
    ) {
        self.value = value
        if let path, let explanation, platform == .iOS {
            self.explanation = "\(explanation) \(path)"
        } else {
            self.explanation = explanation
        }
        self.isError = isError
        self.footer = footer
        showsSettingsButton = path != nil && platform == .macOS
    }
}
