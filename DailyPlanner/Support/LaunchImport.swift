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
/// It holds until the first import after arming ends, a failed one included
/// (offline fails fast), or until `cap` has passed (no account, or an event
/// the watcher missed). A build that doesn't sync (`StoreSync.syncs`) never
/// holds. Run by `LaunchImportWatch`.
nonisolated struct LaunchImport: Equatable, Sendable {
    /// How long it holds without an import.
    static let cap: TimeInterval = 10

    let syncs: Bool
    /// Launch, or the last return from the background.
    private(set) var armedAt: Date
    private(set) var settledByImport = false
    /// Every import end since launch, never reset.
    private(set) var importsEnded = 0

    init(syncs: Bool, launchedAt: Date) {
        self.syncs = syncs
        armedAt = launchedAt
    }

    /// An import ended, successful or not: settles the current hold.
    mutating func importEnded(at date: Date) {
        importsEnded += 1
        if date >= armedAt { settledByImport = true }
    }

    /// Back from the background (iPhone and iPad): holds again until the next
    /// import ends or `cap` passes.
    mutating func rearm(at date: Date) {
        armedAt = date
        settledByImport = false
    }

    /// When the hold ends without an import.
    var capEnds: Date { armedAt.addingTimeInterval(Self.cap) }

    /// Whether the store is still waiting to hear from iCloud: no import has
    /// ended since arming and `cap` hasn't passed. Plan's Start waits while
    /// it holds.
    func isHolding(now: Date) -> Bool {
        syncs && !settledByImport && now < capEnds
    }

    /// Whether the weekly session may be offered. `fetchedThrough` is the
    /// `importsEnded` the caller's fresh `PeriodPlan` fetch was made at: the
    /// gate stays shut until that fetch has caught up, so the pages never
    /// show for a frame between an import and the fetch after it.
    func isReady(now: Date, fetchedThrough: Int) -> Bool {
        fetchedThrough == importsEnded && !isHolding(now: now)
    }
}
