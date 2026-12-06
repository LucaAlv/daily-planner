import Foundation
import Testing

/// The synced settings' rules, with a `UserDefaults` suite standing in for
/// iCloud's key-value store.
@Suite("Settings sync")
struct SettingsSyncTests {
    let local: UserDefaults
    let cloud: UserDefaults

    init() {
        let id = UUID().uuidString
        local = UserDefaults(suiteName: "SettingsSyncTests.local.\(id)")!
        cloud = UserDefaults(suiteName: "SettingsSyncTests.cloud.\(id)")!
    }

    /// Two different valid values of each setting.
    nonisolated static let values: [(key: String, mine: Int, theirs: Int)] = [
        (EveningTime.key, 21 * 60, 19 * 60),
        (PlanningDay.key, 1, 7),
        (WeeklyPlanning.offKey, 0, 1),
    ]

    nonisolated static let corruptValues: [(key: String, good: Int, corrupt: Int)] = [
        (EveningTime.key, 1200, 180), (EveningTime.key, 1200, 1440), (EveningTime.key, 1200, -1),
        (PlanningDay.key, 2, 0), (PlanningDay.key, 2, 8), (WeeklyPlanning.offKey, 1, 2),
    ]

    @Test func everySettingIsCovered() {
        #expect(SettingsSync.settings.map(\.key) == Self.values.map(\.key))
    }

    @Test(arguments: values)
    func launchTakesTheCloudsValue(key: String, mine: Int, theirs: Int) {
        local.set(mine, forKey: key)
        cloud.set(theirs, forKey: key)
        #expect(SettingsSync.launch(local: local, cloud: cloud) == [key])
        #expect(local.integer(forKey: key) == theirs)
        #expect(cloud.integer(forKey: key) == theirs)
    }

    /// The first device to sync seeds the others.
    @Test(arguments: values)
    func launchSeedsAnEmptyCloud(key: String, mine: Int, theirs: Int) {
        local.set(mine, forKey: key)
        #expect(SettingsSync.launch(local: local, cloud: cloud).isEmpty)
        #expect(cloud.object(forKey: key) as? Int == mine)
    }

    /// Each setting goes its own way: one the cloud has comes down while
    /// another it lacks goes up.
    @Test func settingsTravelOnTheirOwn() {
        local.set(21 * 60, forKey: EveningTime.key)
        local.set(1, forKey: PlanningDay.key)
        cloud.set(7, forKey: PlanningDay.key)
        #expect(SettingsSync.launch(local: local, cloud: cloud) == [PlanningDay.key])
        #expect(PlanningDay.stored(in: local).weekday == 7)
        #expect(cloud.integer(forKey: EveningTime.key) == 21 * 60)
    }

    /// A device that never set anything doesn't seed the defaults.
    @Test func launchWithNothingSetWritesNothing() {
        SettingsSync.launch(local: local, cloud: cloud)
        for setting in SettingsSync.settings {
            #expect(local.object(forKey: setting.key) == nil)
            #expect(cloud.object(forKey: setting.key) == nil)
        }
    }

    /// A corrupt value never travels: the cloud's is ignored and the local
    /// one goes up instead, and a corrupt local one stays put.
    @Test(arguments: corruptValues)
    func corruptValuesDontTravel(key: String, good: Int, corrupt: Int) throws {
        let setting = try #require(SettingsSync.settings.first { $0.key == key })
        local.set(good, forKey: key)
        cloud.set(corrupt, forKey: key)
        SettingsSync.launch(local: local, cloud: cloud)
        #expect(local.integer(forKey: key) == good)
        #expect(cloud.integer(forKey: key) == good)

        local.set(corrupt, forKey: key)
        #expect(!SettingsSync.copy(setting, from: local, to: cloud))
        #expect(cloud.integer(forKey: key) == good)
    }

    @Test func copyReportsOnlyChanges() {
        cloud.set(19 * 60, forKey: EveningTime.key)
        #expect(SettingsSync.copy(SettingsSync.eveningStart, from: cloud, to: local))
        #expect(!SettingsSync.copy(SettingsSync.eveningStart, from: cloud, to: local))
        local.set(22 * 60, forKey: EveningTime.key)
        #expect(SettingsSync.copy(SettingsSync.eveningStart, from: local, to: cloud))
        #expect(!SettingsSync.copy(SettingsSync.eveningStart, from: local, to: cloud))
        #expect(cloud.integer(forKey: EveningTime.key) == 22 * 60)
    }

    /// A string where a number belongs is corrupt too.
    @Test func aNonNumericValueIsIgnored() {
        cloud.set("late", forKey: EveningTime.key)
        #expect(SettingsSync.valid(SettingsSync.eveningStart, in: cloud) == nil)
        #expect(!SettingsSync.copy(SettingsSync.eveningStart, from: cloud, to: local))
    }

    /// Settings writes Off as a Boolean, and On again must travel as well.
    @Test func offTravelsBothWaysAsTheAppReadsIt() {
        local.set(true, forKey: WeeklyPlanning.offKey)
        SettingsSync.launch(local: local, cloud: cloud)
        #expect(cloud.object(forKey: WeeklyPlanning.offKey) as? Bool == true)

        cloud.set(false, forKey: WeeklyPlanning.offKey)
        SettingsSync.launch(local: local, cloud: cloud)
        #expect(WeeklyPlanning.stored(in: local).isOn)
        #expect(local.object(forKey: WeeklyPlanning.offKey) as? Bool == false)
    }

    /// The store drops writes made before its first download, so the launch
    /// rule runs again when that download arrives.
    @Test func theFirstDownloadRunsTheLaunchRuleAgain() {
        local.set(6, forKey: PlanningDay.key)
        #expect(SettingsSync.externalChange(
            reason: NSUbiquitousKeyValueStoreInitialSyncChange, keys: [], local: local, cloud: cloud
        ).isEmpty)
        #expect(cloud.integer(forKey: PlanningDay.key) == 6)

        cloud.set(7, forKey: PlanningDay.key)
        #expect(SettingsSync.externalChange(
            reason: NSUbiquitousKeyValueStoreAccountChange, keys: [], local: local, cloud: cloud
        ) == [PlanningDay.key])
        #expect(PlanningDay.stored(in: local).weekday == 7)
    }

    @Test func anotherDevicesChangeIsPulledOnlyForItsKeys() {
        cloud.set(19 * 60, forKey: EveningTime.key)
        cloud.set(7, forKey: PlanningDay.key)
        let server = NSUbiquitousKeyValueStoreServerChange
        func change(_ reason: Int?, _ keys: [String]) -> Set<String> {
            SettingsSync.externalChange(reason: reason, keys: keys, local: local, cloud: cloud)
        }
        #expect(change(server, ["other"]).isEmpty)
        #expect(change(nil, [EveningTime.key]).isEmpty)
        #expect(change(server, [EveningTime.key]) == [EveningTime.key])
        #expect(local.object(forKey: PlanningDay.key) == nil)
        #expect(change(server, [PlanningDay.key, EveningTime.key]) == [PlanningDay.key])
        #expect(PlanningDay.stored(in: local).weekday == 7)
    }

    /// A change of one setting doesn't push another whose newer cloud value
    /// hasn't been copied down yet.
    @Test func onlyChangedSettingsGoUp() {
        local.set(1, forKey: PlanningDay.key)
        local.set(18 * 60, forKey: EveningTime.key)
        let pusher = SettingsPusher(local: local, cloud: cloud)
        cloud.set(7, forKey: PlanningDay.key)

        #expect(!pusher.localChanged())
        local.set(20 * 60, forKey: EveningTime.key)
        #expect(pusher.localChanged())
        #expect(cloud.integer(forKey: EveningTime.key) == 20 * 60)
        #expect(cloud.integer(forKey: PlanningDay.key) == 7)

        // Seen now, so it doesn't go up again over a newer one.
        cloud.set(21 * 60, forKey: EveningTime.key)
        #expect(!pusher.localChanged())
        #expect(cloud.integer(forKey: EveningTime.key) == 21 * 60)
    }

    /// A cloud store whose write reports a change at once, as the defaults
    /// observer would hear it.
    final class ReportingCloud: SettingsSync.Values {
        var values: [String: Any] = [:]
        var writes = 0
        var onWrite: () -> Void = {}

        func object(forKey key: String) -> Any? { values[key] }
        func set(_ value: Any?, forKey key: String) {
            writes += 1
            onWrite()
            values[key] = value
        }
    }

    /// A push that reports a change while it writes goes up once.
    @Test func aPushThatReportsAChangeGoesUpOnce() {
        let cloud = ReportingCloud()
        let pusher = SettingsPusher(local: local, cloud: cloud)
        var depth = 0
        cloud.onWrite = {
            // Stops a pusher that would go round for ever.
            guard depth < 3 else { return }
            depth += 1
            _ = pusher.localChanged()
        }
        local.set(6, forKey: PlanningDay.key)
        #expect(pusher.localChanged())
        #expect(cloud.writes == 1)
        #expect(cloud.values[PlanningDay.key] as? Int == 6)
    }

    // MARK: The reason of a change

    @Test(arguments: [
        NSUbiquitousKeyValueStoreServerChange, NSUbiquitousKeyValueStoreInitialSyncChange,
        NSUbiquitousKeyValueStoreQuotaViolationChange, NSUbiquitousKeyValueStoreAccountChange, 99,
    ])
    func theReasonIsReadFromTheNotification(reason: Int) {
        #expect(SettingsSync.reason(from: [NSUbiquitousKeyValueStoreChangeReasonKey: reason]) == reason)
    }

    @Test func aMissingOrMalformedReasonIsNil() {
        #expect(SettingsSync.reason(from: nil) == nil)
        #expect(SettingsSync.reason(from: [:]) == nil)
        #expect(SettingsSync.reason(from: [NSUbiquitousKeyValueStoreChangeReasonKey: "2"]) == nil)
        #expect(SettingsSync.reason(from: ["other": 2]) == nil)
    }

    /// Settings hears of the quota violation separately; the settings stay.
    @Test func aQuotaViolationOrNoReasonChangesNothing() {
        local.set(21 * 60, forKey: EveningTime.key)
        cloud.set(19 * 60, forKey: EveningTime.key)
        for reason in [NSUbiquitousKeyValueStoreQuotaViolationChange, nil] as [Int?] {
            #expect(SettingsSync.externalChange(
                reason: reason, keys: [EveningTime.key], local: local, cloud: cloud
            ).isEmpty)
        }
        #expect(local.integer(forKey: EveningTime.key) == 21 * 60)
    }
}
