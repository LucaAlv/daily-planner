import Foundation

/// When to refresh after a change: at once, unless a refresh ran in the last
/// `interval`; changes within it share one refresh at its end, so the last
/// one is never missed. `ShortcutParametersUpdater` uses it for the task
/// names Siri knows; here, apart from the app's shortcuts, tests can drive it.
@MainActor
final class RefreshThrottle {
    private let interval: Duration
    private let now: () -> ContinuousClock.Instant
    private let sleep: (ContinuousClock.Instant) async -> Void
    private let run: () -> Void
    private var lastRefresh: ContinuousClock.Instant?
    /// The wait for the interval's end while there is one, then its refresh.
    private(set) var trailing: Task<Void, Never>?

    /// `now` and `sleep`, which waits until a moment, are for tests.
    init(
        interval: Duration, now: @escaping () -> ContinuousClock.Instant = { .now },
        sleep: @escaping (ContinuousClock.Instant) async -> Void = { try? await Task.sleep(until: $0, clock: .continuous) },
        refresh: @escaping () -> Void
    ) {
        self.interval = interval
        self.now = now
        self.sleep = sleep
        run = refresh
    }

    /// Refreshes now, whenever the last one was.
    func refresh() {
        lastRefresh = now()
        run()
    }

    /// Something changed: refreshes now or at the interval's end.
    func changed() {
        guard trailing == nil else { return }
        guard let lastRefresh, now() < lastRefresh + interval else {
            refresh()
            return
        }
        trailing = Task { [weak self, sleep, interval] in
            await sleep(lastRefresh + interval)
            self?.trailing = nil
            self?.refresh()
        }
    }
}
