import CoreData
import Foundation
import Observation
#if os(iOS)
import UIKit
#endif

/// Runs `LaunchImport` for the process: import events settle the hold, and on
/// iPhone and iPad a return from the background holds again. The views that
/// offer the weekly session (`PlanView`, `EveningStatusReader`) read it
/// themselves, so an import redraws them and not the root.
///
/// Writes from Siri, a shortcut or an agent wait on it too, and on a hold of
/// their own after longer in the background (`FreshImport`), which these views
/// never see.
///
/// The app starts it before the `ModelContainer`, whose first import can
/// begin as it opens, and arms it once the container has opened, so the cap
/// counts from launch and a store upgrade doesn't use it up
/// (`DailyPlannerApp.init`). It must be armed before any view reads it.
/// Until then it doesn't hold: a missing `arm` leaves the weekly session
/// unheld, never Start disabled for good.
@MainActor @Observable
final class LaunchImportWatch {
    static let shared = LaunchImportWatch(syncs: StoreSync.syncs)

    private(set) var state: LaunchImport
    /// Moves when the cap passes, so `isReady` is read again then.
    private var tick = 0
    @ObservationIgnored private let center: NotificationCenter
    @ObservationIgnored private let now: () -> LaunchImport.Moment
    /// The iCloud account as `SyncStatusMonitor` last heard it, and when,
    /// from `start`.
    @ObservationIgnored private var account: () -> LaunchImport.AccountAnswer = {
        .init(account: .checking, readAt: nil)
    }
    @ObservationIgnored private var capTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// `center` and `now` are for tests; the app uses `shared`.
    init(
        syncs: Bool, center: NotificationCenter = .default,
        now: @escaping () -> LaunchImport.Moment = { .now }
    ) {
        state = LaunchImport(syncs: syncs)
        self.center = center
        self.now = now
    }

    /// Observes import events, and on iPhone and iPad returns from the
    /// background, and reads the iCloud `account` on each check, so the
    /// views that read it redraw when the account's answer comes. Call once,
    /// before the `ModelContainer` opens; a second call does nothing.
    func start(account: @escaping () -> LaunchImport.AccountAnswer) {
        guard state.syncs, observers.isEmpty else { return }
        self.account = account
        observers.append(center.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main
        ) { [weak self] note in
            // Failed imports end too, and settle the hold as well.
            let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            guard let event = note.userInfo?[key] as? NSPersistentCloudKitContainer.Event,
                  event.type == .import, let end = event.endDate
            else { return }
            let start = event.startDate
            MainActor.assumeIsolated { self?.importEnded(startedAt: start, endedAt: end) }
        })
        #if os(iOS)
        // Only the system posts this: `StoreSyncRefresher` posts
        // `didBecomeActive` to ask for an import, never this one, so a refresh
        // doesn't hold the session again. The Mac holds only at launch: it
        // switches apps all the time and its refresher imports every 20 to
        // 60 s while visible.
        observers.append(center.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rearm() }
        })
        #endif
    }

    /// Holds from `moment`, when the store has opened, until an import ends
    /// or the cap passes. Call once, right after the `ModelContainer` opens;
    /// a second call does nothing.
    func arm(at moment: LaunchImport.Moment) {
        guard state.armedAt == nil else { return }
        state.arm(at: moment)
        scheduleCap()
    }

    /// An import ended (its CloudKit event): every one counts towards
    /// `importsEnded`, and one ending after arming settles the hold.
    func importEnded(startedAt start: Date, endedAt end: Date) {
        state.importEnded(startedAt: start, endedAt: end)
    }

    /// Every import end since launch, for the views' fresh fetch.
    var importsEnded: Int { state.importsEnded }

    /// Whether the weekly session may be offered, given the `importsEnded`
    /// the caller's `PeriodPlan` fetch was made at (`LaunchImport.isReady`).
    func isReady(fetchedThrough: Int) -> Bool {
        _ = tick
        return state.isReady(now: now(), account: state.account(from: account()), fetchedThrough: fetchedThrough)
    }

    /// Whether the store is still waiting to hear from iCloud
    /// (`LaunchImport.isHolding`), for Plan's Start.
    var isHolding: Bool {
        _ = tick
        return state.isHolding(now: now(), account: state.account(from: account()))
    }

    /// Only once armed: while the store can't be opened (`AppStore`), a
    /// return would use up the hold of the store a later retry opens.
    private func rearm() {
        guard state.armedAt != nil else { return }
        state.rearm(at: now())
        scheduleCap()
    }

    private func scheduleCap() {
        guard state.syncs, let capEnds = state.capEnds else { return }
        capTask?.cancel()
        // A little past the cap, so `isReady` reads it as passed. On the
        // continuous clock, which the cap is measured on.
        let wake = capEnds + .milliseconds(100)
        capTask = Task { [weak self] in
            try? await Task.sleep(until: wake, clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.tick += 1
        }
    }
}
