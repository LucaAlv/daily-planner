import Foundation
import Testing

/// Bringing the stored settings up to date at launch (`LaunchSettings`),
/// which a launch before the first unlock must not do: every setting reads
/// as missing then, and a default written in its place would replace it.
@Suite("Launch settings")
struct LaunchSettingsTests {
    let defaults = UserDefaults(suiteName: "LaunchSettingsTests.\(UUID().uuidString)")!

    @Test func aLockedLaunchWritesNothing() {
        // As it reads while locked: no working hours, though some are saved.
        #expect(!LaunchSettings.migrate(isLocked: true, in: defaults))
        #expect(defaults.object(forKey: WorkingHours.startKey) == nil)
        #expect(defaults.object(forKey: WorkingHours.endKey) == nil)
    }

    @Test func aLockedLaunchLeavesAnOlderDayForTheNextOne() {
        defaults.set(0.0, forKey: "morningGateDay")
        #expect(!LaunchSettings.migrate(isLocked: true, in: defaults))
        #expect(defaults.object(forKey: "morningGateDay") != nil)
    }

    @Test func anUnlockedLaunchBringsThemUpToDate() {
        defaults.set(0.0, forKey: "morningGateDay")
        #expect(LaunchSettings.migrate(isLocked: false, in: defaults))
        #expect(defaults.object(forKey: WorkingHours.startKey) as? Int == 9)
        #expect(defaults.object(forKey: WorkingHours.endKey) as? Int == 18)
        #expect(defaults.object(forKey: "morningGateDay") == nil)
    }
}
