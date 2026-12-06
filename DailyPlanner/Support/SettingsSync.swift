import Foundation

/// Keeps the settings that decide how synced data is read the same on every
/// device, through iCloud's key-value store (ADR 0001):
/// - the evening start (`EveningTime`): from when today can be reviewed;
/// - the Weekly Goals planning day (`PlanningDay`): which week a goal is in;
/// - whether the weekly session is off (`WeeklyPlanning`): the same picker in
///   Settings as the planning day, so the two travel together.
///
/// Two devices that disagree on one of them would disagree on the data. The
/// reminder toggle and weekdays stay per device, since syncing them would
/// ring every device at once.
///
/// `UserDefaults` stays what the app reads; this only copies the keys between
/// it and the cloud, each on its own, last write wins:
/// - At launch the cloud's value wins, if it has a valid one; otherwise this
///   device's goes up, so the first device to sync seeds the others.
/// - When this device's value changes (in Settings or first run), it goes up
///   at once, so a quit before Settings closes doesn't leave the launch rule
///   an older cloud value to take.
/// - When iCloud reports a change from another device, it's copied down. It
///   applies to the plan at the next activation, as one set in Settings does,
///   so a session under way isn't pulled to the other side; the reminder is
///   rescheduled at once (`start(onPull:)`).
/// - After iCloud's first download, the launch rule runs again
///   (`externalChange`).
///
/// The cloud and local stores are passed in, so tests use `UserDefaults`
/// suites for both.
nonisolated enum SettingsSync {
    /// A synced setting: its key, the same in both stores, and the integers
    /// it can hold. A flag is 0 or 1.
    struct Setting: Equatable, Sendable {
        let key: String
        let range: ClosedRange<Int>
    }

    static let eveningStart = Setting(key: EveningTime.key, range: EveningTime.range)
    static let planningDay = Setting(key: PlanningDay.key, range: PlanningDay.range)
    static let weeklyOff = Setting(key: WeeklyPlanning.offKey, range: 0...1)

    static let settings = [eveningStart, planningDay, weeklyOff]

    /// The stores, as far as this needs them; `NSUbiquitousKeyValueStore` and
    /// `UserDefaults` both fit.
    protocol Values: AnyObject {
        func object(forKey key: String) -> Any?
        func set(_ value: Any?, forKey key: String)
    }

    /// What `values` holds for `setting`, only if it's an integer in range: a
    /// corrupt or missing value never travels either way.
    static func valid(_ setting: Setting, in values: Values) -> Int? {
        guard let value = values.object(forKey: setting.key) as? Int, setting.range.contains(value) else { return nil }
        return value
    }

    /// Copies `setting` from one store to the other. Returns whether the
    /// other one's value changed.
    @discardableResult
    static func copy(_ setting: Setting, from source: Values, to target: Values) -> Bool {
        guard let value = valid(setting, in: source), valid(setting, in: target) != value else { return false }
        // The stored object, so a flag stays a Boolean.
        target.set(source.object(forKey: setting.key), forKey: setting.key)
        return true
    }

    /// At launch: the cloud's value of each setting if it has one, else this
    /// device's goes up. Returns the keys whose local value changed.
    @discardableResult
    static func launch(local: Values, cloud: Values) -> Set<String> {
        var pulled: Set<String> = []
        for setting in settings {
            if valid(setting, in: cloud) == nil {
                copy(setting, from: local, to: cloud)
            } else if copy(setting, from: cloud, to: local) {
                pulled.insert(setting.key)
            }
        }
        return pulled
    }

    /// The reason in a `didChangeExternallyNotification`'s `userInfo`, if it
    /// names one as an integer.
    static func reason(from userInfo: [AnyHashable: Any]?) -> Int? {
        userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
    }

    /// iCloud's report of a change (`didChangeExternallyNotification`), by
    /// its `reason` and changed keys. Returns the keys whose local value
    /// changed.
    /// - The first download, or a new iCloud account: the launch rule again.
    ///   The store drops writes made before its first download, so a seed
    ///   pushed at launch may not have gone up.
    /// - Another device's change: each setting among `keys` is copied down.
    /// - Over quota, or no reason: nothing.
    @discardableResult
    static func externalChange(reason: Int?, keys: [String], local: Values, cloud: Values) -> Set<String> {
        switch reason {
        case NSUbiquitousKeyValueStoreInitialSyncChange, NSUbiquitousKeyValueStoreAccountChange:
            return launch(local: local, cloud: cloud)
        case NSUbiquitousKeyValueStoreServerChange:
            let pulled = settings.filter { keys.contains($0.key) && copy($0, from: cloud, to: local) }
            return Set(pulled.map(\.key))
        default:
            return []
        }
    }

    /// The valid values in `values`, by key.
    static func snapshot(of values: Values) -> [String: Int] {
        settings.reduce(into: [:]) { $0[$1.key] = valid($1, in: values) }
    }
}

/// Sends a device's settings up as they change. `localChanged` runs at every
/// write to the local store and copies up only the settings that changed
/// since it last ran: comparing with the cloud alone would push a stale value
/// over one iCloud has just brought in, before its notification copies it
/// down. Only one observer uses it, always on the main queue.
nonisolated final class SettingsPusher: @unchecked Sendable {
    private let local: SettingsSync.Values
    private let cloud: SettingsSync.Values
    private var seen: [String: Int]

    init(local: SettingsSync.Values, cloud: SettingsSync.Values) {
        self.local = local
        self.cloud = cloud
        seen = SettingsSync.snapshot(of: local)
    }

    /// Returns whether the cloud's values changed. What was seen moves on
    /// before anything is written, so a write that reports a change and lands
    /// here again finds nothing to do.
    func localChanged() -> Bool {
        let before = seen
        let current = SettingsSync.snapshot(of: local)
        seen = current
        var pushed = false
        for setting in SettingsSync.settings where current[setting.key] != before[setting.key] {
            if SettingsSync.copy(setting, from: local, to: cloud) { pushed = true }
        }
        return pushed
    }
}

extension UserDefaults: SettingsSync.Values {}
extension NSUbiquitousKeyValueStore: SettingsSync.Values {}
