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
/// - When Settings closes (`.settingsClosed`), this device's start goes up.
/// - When iCloud reports a change from another device, it's copied down. It
///   applies at the next activation, as a start set in Settings does, so a
///   session under way isn't pulled to the other side.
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
    static func launch(local: Values, cloud: Values) {
        if validMinute(in: cloud) != nil {
            pull(from: cloud, into: local)
        } else {
            push(from: local, to: cloud)
        }
    }
}

extension UserDefaults: EveningStartSync.Values {}
extension NSUbiquitousKeyValueStore: EveningStartSync.Values {}
