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

    /// Fetches again at `importsEnded` and returns the fetch's error, for the
    /// log. A failed fetch keeps the plans it had, never none: plans are only
    /// ever added, so those are still planned. It catches up anyway, so the
    /// weekly session isn't held for good.
    @discardableResult
    mutating func refresh(through importsEnded: Int, fetch: () throws -> [PeriodPlan]) -> (any Error)? {
        defer { through = importsEnded }
        do {
            plans = try fetch().map(\.planned)
            return nil
        } catch {
            return error
        }
    }
}
