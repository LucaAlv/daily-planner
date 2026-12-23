import CoreData
import Foundation
import Network
import os
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// When the app asks CloudKit for other devices' changes itself, while it's
/// on screen, instead of waiting for the push (`StoreSync`).
///
/// A push can come minutes late: CloudKit sends them at low priority, and in
/// development builds `apsd` gets them over a connection that is idle most of
/// the time and only notices it went deaf at its next keep-alive, 10 to 15
/// minutes on. Coming back to the app already imports, within about 2 seconds;
/// this covers the app staying in front, or visible beside another one. Out of
/// sight it asks only for Siri, a shortcut or an agent (`FreshImport`).
///
/// There's no API to start an import. Core Data's mirroring imports when the
/// app becomes active, so the refresher posts that notification
/// (`StoreSyncRefresher.activation`). Apple doesn't document this; if it stops
/// working, sync falls back to pushes and activation, as without it.
///
/// Everything else in the process that watches it gets it too. Checked in
/// builds that didn't sync, posting for minutes on the Mac and an iPhone
/// simulator (2026-11-28). SwiftData's `ModelContext` autosaves on it: on the
/// iPhone, pending changes were saved at once instead of within about 15 s
/// (the Mac had none pending), so an edit syncs sooner and a skipped
/// `SyncRepair` runs, as after any save. On iPhone and iPad, UIKit's
/// keyboard, motion and accessibility bookkeeping runs too, and a focused
/// field kept its keyboard and the text being composed. TipKit, the
/// key-value store, SwiftUI's scene phase and the app's own observers don't
/// watch it.
///
/// **In the background.** A Mac app that isn't in front imported on it too,
/// within 2 to 3 s, and a burst gave one import (a scratch copy, 2026-11-26).
/// Not tried: a Mac app hidden for hours, and an iPhone app that an intent
/// woke, where the system may put the import off, or Core Data may not import
/// at all. A write then waits for the cap once and goes ahead.
nonisolated enum StoreSyncRefresh {
    /// How much of the app the person can see.
    enum Presence: Equatable, Sendable {
        /// In front, with a window on screen.
        case active
        /// On screen behind another app's window, on the Mac.
        case visible
        /// Hidden, minimized, behind a locked screen, or in the background;
        /// on the Mac, also with nothing on screen.
        case hidden
    }

    /// What the Mac's presence reads from one of the app's windows.
    struct MacWindow: Equatable, Sendable {
        /// Neither closed nor minimized, and the app isn't hidden.
        let isVisible: Bool
        /// A main window or Settings, unlike a panel or a menu's window.
        let canBecomeMain: Bool
    }

    /// The Mac's presence. It takes both a visible window that can become
    /// main and the app's occlusion state (`isOnScreen`) to have something on
    /// screen, even with the app in front. A window can be visible to AppKit
    /// and show nothing, and the occlusion state may still read visible just
    /// after the last window closes.
    static func macPresence(isActive: Bool, isOnScreen: Bool, windows: [MacWindow]) -> Presence {
        let hasVisibleWindow = windows.contains { $0.isVisible && $0.canBecomeMain }
        guard hasVisibleWindow, isOnScreen else { return .hidden }
        return isActive ? .active : .visible
    }

    static let visibleInterval: TimeInterval = 60

    /// How long after the last check, by presence. Checks are cheap when
    /// nothing changed, but CloudKit throttles an app that syncs very often,
    /// for up to hours (TN3163), so they stay far apart; nil never checks.
    static func interval(for presence: Presence) -> TimeInterval? {
        switch presence {
        case .active: 20
        case .visible: visibleInterval
        case .hidden: nil
        }
    }

    /// Whether to check now. The last check is the later of the last import,
    /// whatever started it (a push, activation, a refresh), and the last
    /// refresh asked for, which may not import at all while offline.
    static func isDue(presence: Presence, lastImport: Date?, lastRequest: Date?, now: Date) -> Bool {
        guard let interval = interval(for: presence) else { return false }
        guard let last = [lastImport, lastRequest].compactMap(\.self).max() else { return true }
        return now.timeIntervalSince(last) >= interval
    }
}

/// Runs `StoreSyncRefresh` for the app's lifetime: a light timer looks every
/// few seconds whether a check is due, and import events move the last check
/// on. It also asks for Siri, shortcuts and agents, whose writes wait while it
/// holds (`FreshImport`, `PlannerSync`).
final class StoreSyncRefresher {
    /// Core Data imports on this, whoever posts it. The Mac posts the "will"
    /// one: the app's own observers (the evening session, the reminder, the
    /// calendar) watch the "did" one, and would refresh every time. On iPhone
    /// and iPad they only watch resigning. Keep it that way: an observer of
    /// this name would run on every refresh (`StoreSyncRefresh`).
    #if os(macOS)
    static let activation = NSApplication.willBecomeActiveNotification
    #else
    static let activation = UIApplication.didBecomeActiveNotification
    #endif

    private var imports = FreshImport()
    private var isOffline = false
    private let account: () -> SyncAccount
    private let now: () -> LaunchImport.Moment
    private let ask: @MainActor () -> Void
    private var timer: Timer?
    private let network = NWPathMonitor()
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "StoreSync")

    /// `account` is the iCloud account as `SyncStatusMonitor` last heard it.
    /// `now` and `ask`, which starts an import, are for tests.
    init(
        account: @escaping () -> SyncAccount, now: @escaping () -> LaunchImport.Moment = { .now },
        ask: @escaping @MainActor () -> Void = StoreSyncRefresher.postActivation
    ) {
        self.account = account
        self.now = now
        self.ask = ask
    }

    /// Call once, at launch, in builds that sync. Launch imports by itself, so
    /// the first check waits a full interval.
    func start() {
        imports.launched(at: now().date)
        NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main
        ) { [weak self] note in
            let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            guard let event = note.userInfo?[key] as? NSPersistentCloudKitContainer.Event,
                  event.type == .import, let end = event.endDate
            else { return }
            let (start, succeeded) = (event.startDate, event.succeeded)
            MainActor.assumeIsolated { self?.importEnded(startedAt: start, endedAt: end, succeeded: succeeded) }
        }
        network.pathUpdateHandler = { [weak self] path in
            let isOffline = path.status == .unsatisfied
            MainActor.assumeIsolated { self?.networkChanged(isOffline: isOffline) }
        }
        network.start(queue: .main)
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick(presence: Self.presence()) }
        }
        timer.tolerance = 2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func importEnded(startedAt start: Date, endedAt end: Date, succeeded: Bool) {
        imports.importEnded(startedAt: start, endedAt: end, succeeded: succeeded)
    }

    func networkChanged(isOffline: Bool) {
        self.isOffline = isOffline
    }

    func tick(presence: StoreSyncRefresh.Presence) {
        guard StoreSyncRefresh.isDue(
            presence: presence, lastImport: imports.lastImport, lastRequest: imports.lastRequest, now: now().date
        ) else { return }
        request(for: String(describing: presence))
    }

    /// For Siri, a shortcut or an agent: asks when no import ended and none
    /// was asked for within `FreshImport.limit`, on screen or not. Not without
    /// an account or a network, which would bring none: the first action
    /// after either is back asks.
    func askIfDue() {
        guard canImport, imports.isDue(at: now().date) else { return }
        request(for: "action")
    }

    /// Whether a write waits for the import the app asked for.
    var isHolding: Bool { canImport && imports.isHolding(at: now()) }

    /// Whether other devices' latest changes may not be here yet. Never
    /// without an account, when there are none to come.
    var isBehind: Bool { account() != .noAccount && imports.isBehind(at: now().date) }

    /// An old "no account" counts, unlike in `LaunchImport.account(from:)`:
    /// nothing checks the account again on a wake, so every write would wait
    /// for the cap. A sign-in posts `CKAccountChanged`, which clears it.
    private var canImport: Bool { !isOffline && account() != .noAccount }

    private func request(for reason: String) {
        imports.asked(at: now())
        Self.logger.info("Asking CloudKit for changes (\(reason, privacy: .public))")
        ask()
    }

    static func postActivation() {
        #if os(macOS)
        NotificationCenter.default.post(name: activation, object: NSApplication.shared)
        #else
        NotificationCenter.default.post(name: activation, object: UIApplication.shared)
        #endif
    }

    private static func presence() -> StoreSyncRefresh.Presence {
        #if os(macOS)
        let app = NSApplication.shared
        return StoreSyncRefresh.macPresence(
            isActive: app.isActive,
            isOnScreen: app.occlusionState.contains(.visible),
            windows: app.windows.map { .init(isVisible: $0.isVisible, canBecomeMain: $0.canBecomeMain) })
        #else
        UIApplication.shared.applicationState == .active ? .active : .hidden
        #endif
    }
}
