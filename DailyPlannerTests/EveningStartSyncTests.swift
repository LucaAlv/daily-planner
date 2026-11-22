import Foundation
import Testing

/// The evening start's sync rules, with a `UserDefaults` suite standing in
/// for iCloud's key-value store.
@Suite("Evening start sync")
struct EveningStartSyncTests {
    let local: UserDefaults
    let cloud: UserDefaults

    init() {
        let id = UUID().uuidString
        local = UserDefaults(suiteName: "EveningStartSyncTests.local.\(id)")!
        cloud = UserDefaults(suiteName: "EveningStartSyncTests.cloud.\(id)")!
    }

    @Test func launchTakesTheCloudsStart() {
        local.set(21 * 60, forKey: EveningTime.key)
        cloud.set(19 * 60, forKey: EveningTime.key)
        EveningStartSync.launch(local: local, cloud: cloud)
        #expect(local.integer(forKey: EveningTime.key) == 19 * 60)
        #expect(cloud.integer(forKey: EveningTime.key) == 19 * 60)
    }

    /// The first device to sync seeds the others.
    @Test func launchSeedsAnEmptyCloud() {
        local.set(21 * 60, forKey: EveningTime.key)
        EveningStartSync.launch(local: local, cloud: cloud)
        #expect(cloud.integer(forKey: EveningTime.key) == 21 * 60)
    }

    /// A device that never set a start doesn't seed the default.
    @Test func launchWithNothingSetWritesNothing() {
        EveningStartSync.launch(local: local, cloud: cloud)
        #expect(local.object(forKey: EveningTime.key) == nil)
        #expect(cloud.object(forKey: EveningTime.key) == nil)
    }

    /// A corrupt value never travels: the cloud's is ignored and the local
    /// start goes up instead, and a corrupt local one stays put.
    @Test(arguments: [3 * 60, 24 * 60, -1] as [Int])
    func corruptValuesDontTravel(corrupt: Int) {
        local.set(20 * 60, forKey: EveningTime.key)
        cloud.set(corrupt, forKey: EveningTime.key)
        EveningStartSync.launch(local: local, cloud: cloud)
        #expect(local.integer(forKey: EveningTime.key) == 20 * 60)
        #expect(cloud.integer(forKey: EveningTime.key) == 20 * 60)

        local.set(corrupt, forKey: EveningTime.key)
        #expect(!EveningStartSync.push(from: local, to: cloud))
        #expect(cloud.integer(forKey: EveningTime.key) == 20 * 60)
    }

    @Test func pullAndPushReportOnlyChanges() {
        cloud.set(19 * 60, forKey: EveningTime.key)
        #expect(EveningStartSync.pull(from: cloud, into: local))
        #expect(!EveningStartSync.pull(from: cloud, into: local))
        local.set(22 * 60, forKey: EveningTime.key)
        #expect(EveningStartSync.push(from: local, to: cloud))
        #expect(!EveningStartSync.push(from: local, to: cloud))
        #expect(cloud.integer(forKey: EveningTime.key) == 22 * 60)
    }

    /// A string where a number belongs is corrupt too.
    @Test func aNonNumericValueIsIgnored() {
        cloud.set("late", forKey: EveningTime.key)
        #expect(EveningStartSync.validMinute(in: cloud) == nil)
        #expect(!EveningStartSync.pull(from: cloud, into: local))
    }

    /// The store drops writes made before its first download, so the launch
    /// rule runs again when that download arrives.
    @Test func theFirstDownloadRunsTheLaunchRuleAgain() {
        local.set(21 * 60, forKey: EveningTime.key)
        #expect(!EveningStartSync.externalChange(
            reason: NSUbiquitousKeyValueStoreInitialSyncChange, keys: [], local: local, cloud: cloud
        ))
        #expect(cloud.integer(forKey: EveningTime.key) == 21 * 60)

        cloud.set(19 * 60, forKey: EveningTime.key)
        #expect(EveningStartSync.externalChange(
            reason: NSUbiquitousKeyValueStoreAccountChange, keys: [], local: local, cloud: cloud
        ))
        #expect(local.integer(forKey: EveningTime.key) == 19 * 60)
    }

    @Test func anotherDevicesChangeIsPulledOnlyForThisKey() {
        cloud.set(19 * 60, forKey: EveningTime.key)
        let server = NSUbiquitousKeyValueStoreServerChange
        #expect(!EveningStartSync.externalChange(reason: server, keys: ["other"], local: local, cloud: cloud))
        #expect(!EveningStartSync.externalChange(reason: nil, keys: [EveningTime.key], local: local, cloud: cloud))
        #expect(EveningStartSync.externalChange(reason: server, keys: [EveningTime.key], local: local, cloud: cloud))
        #expect(local.integer(forKey: EveningTime.key) == 19 * 60)
    }
}
