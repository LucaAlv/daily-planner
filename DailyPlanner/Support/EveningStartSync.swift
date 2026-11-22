import Foundation

/// Keeps the evening start (`EveningTime`) the same on every device, through
/// iCloud's key-value store (ADR 0001): it decides from when today can be
/// reviewed, so two devices mustn't disagree once the data syncs. The
/// reminder toggle and weekdays stay per device, since syncing them would
/// ring every device at once.
///
/// `UserDefaults` stays what the app reads; this only copies the one key
/// between it and the cloud, last write wins:
/// - At launch the cloud's value wins, if it has a valid one; otherwise this
///   device's start goes up, so the first device to sync seeds the others.
/// - When this device's start changes (in Settings or first run), it goes
///   up at once, so a quit before Settings closes doesn't leave the launch
///   rule an older cloud value to take.
/// - When iCloud reports a change from another device, it's copied down. It
///   applies to the plan at the next activation, as a start set in Settings
///   does, so a session under way isn't pulled to the other side; the
///   reminder is rescheduled at once (`start(onPull:)`).
/// - After iCloud's first download, the launch rule runs again
///   (`externalChange`).
///
/// The cloud and local stores are passed in, so tests use `UserDefaults`
/// suites for both.
nonisolated enum EveningStartSync {
    static let key = EveningTime.key

    /// The stores, as far as this needs them; `NSUbiquitousKeyValueStore` and
    /// `UserDefaults` both fit.
    protocol Values: AnyObject {
        func object(forKey key: String) -> Any?
        func set(_ value: Any?, forKey key: String)
    }

    /// The start stored in `values`, only if it's an integer in range: a
    /// corrupt or missing value never travels either way.
    static func validMinute(in values: Values) -> Int? {
        guard let minute = values.object(forKey: key) as? Int, EveningTime.range.contains(minute) else { return nil }
        return minute
    }

    /// Copies the cloud's start down. Returns whether the local one changed.
    @discardableResult
    static func pull(from cloud: Values, into local: Values) -> Bool {
        guard let minute = validMinute(in: cloud), validMinute(in: local) != minute else { return false }
        local.set(minute, forKey: key)
        return true
    }

    /// Copies this device's start up. Returns whether the cloud's changed.
    @discardableResult
    static func push(from local: Values, to cloud: Values) -> Bool {
        guard let minute = validMinute(in: local), validMinute(in: cloud) != minute else { return false }
        cloud.set(minute, forKey: key)
        return true
    }

    /// At launch: the cloud's start if it has one, else this device's goes up.
    /// Returns whether the local one changed.
    @discardableResult
    static func launch(local: Values, cloud: Values) -> Bool {
        if validMinute(in: cloud) != nil {
            return pull(from: cloud, into: local)
        }
        push(from: local, to: cloud)
        return false
    }

    /// iCloud's report of a change (`didChangeExternallyNotification`), by
    /// its `reason` and changed keys. Returns whether the local start changed.
    /// - The first download, or a new iCloud account: the launch rule again.
    ///   The store drops writes made before its first download, so a seed
    ///   pushed at launch may not have gone up.
    /// - Another device's change: copied down if it's this key.
    /// - Over quota, or no reason: nothing.
    @discardableResult
    static func externalChange(reason: Int?, keys: [String], local: Values, cloud: Values) -> Bool {
        switch reason {
        case NSUbiquitousKeyValueStoreInitialSyncChange, NSUbiquitousKeyValueStoreAccountChange:
            launch(local: local, cloud: cloud)
        case NSUbiquitousKeyValueStoreServerChange:
            keys.contains(key) && pull(from: cloud, into: local)
        default:
            false
        }
    }
}

extension UserDefaults: EveningStartSync.Values {}
extension NSUbiquitousKeyValueStore: EveningStartSync.Values {}
