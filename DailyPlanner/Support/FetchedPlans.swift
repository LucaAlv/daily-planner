import Foundation

/// The `PeriodPlan`s a view fetched after the last import end
/// (`LaunchImportWatch`), beside its `@Query`, which missed the import that
/// ran during launch (28 November). `through` is the `importsEnded` they were
/// fetched at, for `LaunchImportWatch.isReady`.
struct FetchedPlans {
    private(set) var plans: [PeriodPlan] = []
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
            plans = try fetch()
            return nil
        } catch {
            return error
        }
    }
}
