import CloudKit
import CoreData
import Foundation
#if os(macOS)
import AppKit
#endif

/// Watches iCloud sync for Settings: the account, and how each CloudKit event
/// ended. Only wiring: every change goes through `SyncState`, whose order
/// rules are tested, and `SyncStatus` says what it means.
///
/// Does nothing in a build that doesn't sync (`StoreSync.cloudKitContainer`
/// is nil there): CloudKit would trap.
@Observable
final class SyncStatusMonitor {
    private(set) var state = SyncState()
    @ObservationIgnored private let syncs: Bool
    @ObservationIgnored private let container: CKContainer?
    @ObservationIgnored private var started = false

    func status(storeIsOpen: Bool) -> SyncStatus {
        SyncStatus(syncs: syncs, state: state, platform: .current, storeIsOpen: storeIsOpen)
    }

    init() {
        syncs = StoreSync.syncs
        container = StoreSync.cloudKitContainer
    }

    #if DEBUG
    /// For previews: a fixed state, and nothing watched.
    init(fixed state: SyncState, syncs: Bool = true) {
        self.state = state
        self.syncs = syncs
        container = nil
    }
    #endif

    /// Starts watching, for the app's lifetime. Call once, in
    /// `DailyPlannerApp.init`, before the `ModelContainer`: the first setup
    /// event comes as it opens.
    func start() {
        guard container != nil, !started else { return }
        started = true
        let center = NotificationCenter.default
        _ = center.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main
        ) { [weak self] note in
            let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            guard let event = note.userInfo?[key] as? NSPersistentCloudKitContainer.Event, event.endDate != nil
            else { return }
            let kind: SyncEventKind
            switch event.type {
            case .setup: kind = .setup
            case .import: kind = .import
            case .export: kind = .export
            @unknown default: return
            }
            let problem = event.error.map(SyncProblem.classify)
            MainActor.assumeIsolated { self?.update { $0.record(kind, error: problem) } }
        }
        // Posted on any queue; `queue: .main` brings it to the main thread.
        _ = center.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.update { $0.accountChanged() }
                self?.checkAccount()
            }
        }
        #if os(macOS)
        // The Mac's `scenePhase` doesn't change on an app switch. The
        // refresher posts `willBecomeActive`, never this one.
        _ = center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        #endif
        checkAccount()
    }

    /// Reads the account again, when the app comes back: it may have
    /// changed while the app wasn't watching. On iOS from the scene phase,
    /// never `didBecomeActive`, which `StoreSyncRefresher` posts every 20 s.
    func refresh() {
        guard started else { return }
        checkAccount()
    }

    private func checkAccount() {
        guard let container else { return }
        var generation = 0
        update { generation = $0.beginCheck() }
        Task { [weak self] in
            do {
                let status = SyncAccount(try await container.accountStatus())
                status.remember(in: .standard)
                // Tells a switch to another account from the same one back.
                // Unread (offline, say) is taken to be the last user.
                let user = status == .available ? try? await container.userRecordID().recordName : nil
                self?.update { $0.accountRead(status, user: user, generation: generation) }
            } catch {
                self?.update { $0.accountCheckFailed(generation: generation) }
            }
        }
    }

    /// iCloud's key-value store reported a change, for its quota violation.
    func keyValueStoreChanged(reason: Int?) {
        update { $0.keyValueStoreChanged(reason: reason) }
    }

    /// Writes `state` only when it changed: imports succeed every 20 s while
    /// the app is in front, and an open Settings shouldn't redraw for them.
    private func update(_ change: (inout SyncState) -> Void) {
        var next = state
        change(&next)
        if next != state { state = next }
    }
}

extension SyncStatus.Platform {
    static var current: Self {
        #if os(macOS)
        .macOS
        #else
        .iOS
        #endif
    }
}
