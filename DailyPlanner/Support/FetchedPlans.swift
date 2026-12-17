import Foundation

/// The `PeriodPlan`s a view fetched after the last import end
/// (`LaunchImportWatch`), beside its `@Query`, which missed the import that
/// ran during launch (28 November). `through` is the `importsEnded` they were
/// fetched at, for `LaunchImportWatch.isReady`.
///
/// Kept as values, read right after the fetch: an iCloud sign-out can purge
/// the plans from the store before the next import end, and a purged model
/// traps on its first unread value. A purged plan still counts until then,
/// which is harmless, since its period was planned.
struct FetchedPlans {
    private(set) var plans: [PlannedPeriod] = []
    /// None fetched yet at -1.
    private(set) var through = -1

    /// Tries at most this often, one right after the other.
    private static let maxTries = 3

    /// Fetches again at `importsEnded`. A failed fetch is tried again, up to
    /// three times in all with no wait: it leaves the context usable (measured
    /// 2026-12-17), and `refresh` runs on the main actor, which a wait would
    /// block. That is a cheap precaution, not a cure: a cause that outlasts
    /// the three tries, such as a locked device's protected file, still fails
    /// them all. Returns the last error, for the log, or nil once a try
    /// succeeds. After the last failure it keeps the plans it had, never none:
    /// plans are only ever added, so those are still planned. It catches up
    /// anyway, so the weekly session isn't held for good.
    @discardableResult
    mutating func refresh(through importsEnded: Int, fetch: () throws -> [PeriodPlan]) -> (any Error)? {
        defer { through = importsEnded }
        var lastError: (any Error)?
        for _ in 0..<Self.maxTries {
            do {
                plans = try fetch().map(\.planned)
                return nil
            } catch {
                lastError = error
            }
        }
        return lastError
    }
}
