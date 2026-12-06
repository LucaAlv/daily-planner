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
/// Starts at first access, which `EveningStatusReader` makes at launch from
/// `RootView`'s background; `LaunchImport.cap` covers a later start.
@MainActor @Observable
final class LaunchImportWatch {
    static let shared = LaunchImportWatch()

    private(set) var state: LaunchImport
    /// Moves when the cap passes, so `isReady` is read again then.
    private var tick = 0
    @ObservationIgnored private var capTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        state = LaunchImport(syncs: StoreSync.syncs, launchedAt: .now)
        guard StoreSync.syncs else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main
        ) { [weak self] note in
            // Failed imports end too, and settle the hold as well.
            let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            guard let event = note.userInfo?[key] as? NSPersistentCloudKitContainer.Event,
                  event.type == .import, let end = event.endDate
            else { return }
            let start = event.startDate
            MainActor.assumeIsolated { self?.state.importEnded(startedAt: start, endedAt: end) }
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
        scheduleCap()
    }

    /// Every import end since launch, for the views' fresh fetch.
    var importsEnded: Int { state.importsEnded }

    /// Whether the weekly session may be offered, given the `importsEnded`
    /// the caller's `PeriodPlan` fetch was made at (`LaunchImport.isReady`).
    func isReady(fetchedThrough: Int) -> Bool {
        _ = tick
        return state.isReady(now: .now, fetchedThrough: fetchedThrough)
    }

    /// Whether the store is still waiting to hear from iCloud
    /// (`LaunchImport.isHolding`), for Plan's Start.
    var isHolding: Bool {
        _ = tick
        return state.isHolding(now: .now)
    }

    private func rearm() {
        state.rearm(at: .now)
        scheduleCap()
    }

    private func scheduleCap() {
        capTask?.cancel()
        // A little past the cap, so `isReady` reads it as passed. On the
        // continuous clock, which the cap is measured on.
        let wake = state.capEnds + .milliseconds(100)
        capTask = Task { [weak self] in
            try? await Task.sleep(until: wake, clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.tick += 1
        }
    }
}
