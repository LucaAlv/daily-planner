import Foundation
import os

// The app's side of `EveningStartSync`: the iCloud store and the observers.
extension EveningStartSync {
    fileprivate static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "EveningStartSync")

    /// Starts syncing for the app's lifetime: the launch rule now, then the
    /// two observers: this device's start goes up as soon as it changes
    /// (Settings, first run), so quitting before Settings closes can't
    /// lose it to the launch rule. `onPull` runs whenever the local start changes from
    /// iCloud, so the reminder can be rescheduled. Call once, at launch.
    @MainActor
    static func start(
        local: UserDefaults = .standard, cloud: NSUbiquitousKeyValueStore = .default,
        center: NotificationCenter = .default, onPull: @escaping @MainActor @Sendable () -> Void
    ) {
        // Fetches what iCloud already has; without the entitlement it's a
        // local store and returns false.
        if !cloud.synchronize() { logger.info("iCloud key-value store unavailable; the evening start stays local") }
        if launch(local: local, cloud: cloud) { onPull() }
        // Posted for any write to the defaults, so it pushes only when this
        // key itself changed since last seen: comparing with the cloud alone
        // would push a stale start over one iCloud has just brought in,
        // before its notification below copies it down.
        let seen = SeenMinute(validMinute(in: local))
        center.addObserver(forName: UserDefaults.didChangeNotification, object: local, queue: .main) { _ in
            let minute = validMinute(in: local)
            guard minute != seen.minute else { return }
            seen.minute = minute
            if push(from: local, to: cloud) { cloud.synchronize() }
        }
        center.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { note in
            let reason = note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
            let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            guard externalChange(reason: reason, keys: keys, local: local, cloud: cloud) else { return }
            logger.info("Took the evening start from iCloud")
            // `queue: .main` guarantees the main thread.
            MainActor.assumeIsolated { onPull() }
        }
    }
}

/// The evening start the defaults observer last saw. Only that observer
/// touches it, always on the main queue.
nonisolated private final class SeenMinute: @unchecked Sendable {
    var minute: Int?
    init(_ minute: Int?) { self.minute = minute }
}
