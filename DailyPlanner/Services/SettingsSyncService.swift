import Foundation
import os

// The app's side of `SettingsSync`: the iCloud store and the observers.
extension SettingsSync {
    fileprivate static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "SettingsSync")

    /// Starts syncing for the app's lifetime: the launch rule now, then the
    /// two observers: this device's settings go up as soon as they change
    /// (Settings, first run), so quitting before Settings closes can't
    /// lose one to the launch rule. `onPull` runs with the keys whose local
    /// value changed from iCloud, so the reminder can be rescheduled. Call
    /// once, at launch. `onReason` hears the reason of every report from
    /// iCloud before anything else happens, for Settings' sync status.
    @MainActor
    static func start(
        local: UserDefaults = .standard, cloud: NSUbiquitousKeyValueStore = .default,
        center: NotificationCenter = .default,
        onReason: @escaping @MainActor @Sendable (Int?) -> Void = { _ in },
        onPull: @escaping @MainActor @Sendable (Set<String>) -> Void
    ) {
        // Fetches what iCloud already has; without the entitlement it's a
        // local store and returns false.
        if !cloud.synchronize() { logger.info("iCloud key-value store unavailable; the settings stay local") }
        let pulled = launch(local: local, cloud: cloud)
        if !pulled.isEmpty { onPull(pulled) }
        // Posted for any write to the defaults.
        let pusher = SettingsPusher(local: local, cloud: cloud)
        center.addObserver(forName: UserDefaults.didChangeNotification, object: local, queue: .main) { _ in
            if pusher.localChanged() { cloud.synchronize() }
        }
        center.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { note in
            let reason = SettingsSync.reason(from: note.userInfo)
            // Before the empty-`pulled` return below: a quota violation always
            // pulls nothing. `queue: .main` guarantees the main thread.
            MainActor.assumeIsolated { onReason(reason) }
            // Not a status in Settings: the launch rule below already takes
            // the new account's valid values over this device's, and nothing
            // is broken.
            if reason == NSUbiquitousKeyValueStoreAccountChange { logger.info("iCloud account changed; launch rule applied") }
            let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            let pulled = externalChange(reason: reason, keys: keys, local: local, cloud: cloud)
            guard !pulled.isEmpty else { return }
            logger.info("Took settings from iCloud: \(pulled.sorted().joined(separator: ", "), privacy: .public)")
            MainActor.assumeIsolated { onPull(pulled) }
        }
    }
}
