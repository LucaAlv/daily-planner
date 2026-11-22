import Foundation
import os

// The app's side of `EveningStartSync`: the iCloud store and the observers.
extension EveningStartSync {
    fileprivate static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "EveningStartSync")

    /// Starts syncing for the app's lifetime: the launch rule now, then the
    /// two observers. Call once, at launch.
    @MainActor
    static func start(
        local: UserDefaults = .standard, cloud: NSUbiquitousKeyValueStore = .default,
        center: NotificationCenter = .default
    ) {
        // Fetches what iCloud already has; without the entitlement it's a
        // local store and returns false.
        if !cloud.synchronize() { logger.info("iCloud key-value store unavailable; the evening start stays local") }
        launch(local: local, cloud: cloud)
        center.addObserver(forName: .settingsClosed, object: nil, queue: .main) { _ in
            if push(from: local, to: cloud) { cloud.synchronize() }
        }
        center.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { note in
            let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            guard keys.contains(key) else { return }
            if pull(from: cloud, into: local) { logger.info("Took the evening start from iCloud") }
        }
    }
}
