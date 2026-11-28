import Foundation
import Testing

/// When the app asks CloudKit for changes itself (`StoreSyncRefresh`).
@Suite("Store sync refresh")
struct StoreSyncRefreshTests {
    let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func ago(_ seconds: TimeInterval) -> Date { now.addingTimeInterval(-seconds) }

    @Test func aHiddenAppNeverChecks() {
        #expect(!StoreSyncRefresh.isDue(presence: .hidden, lastImport: nil, lastRequest: nil, now: now))
        #expect(!StoreSyncRefresh.isDue(presence: .hidden, lastImport: ago(3600), lastRequest: ago(3600), now: now))
    }

    @Test func theAppInFrontChecksEveryTwentySeconds() {
        #expect(!StoreSyncRefresh.isDue(presence: .active, lastImport: ago(19), lastRequest: ago(60), now: now))
        #expect(StoreSyncRefresh.isDue(presence: .active, lastImport: ago(20), lastRequest: ago(60), now: now))
    }

    /// On the Mac, beside another app's window.
    @Test func aVisibleAppChecksEveryMinute() {
        #expect(!StoreSyncRefresh.isDue(presence: .visible, lastImport: ago(59), lastRequest: ago(120), now: now))
        #expect(StoreSyncRefresh.isDue(presence: .visible, lastImport: ago(60), lastRequest: ago(120), now: now))
    }

    /// A push or coming back to the app imported just now: no second check
    /// right after it.
    @Test func anyImportMovesTheNextCheckOn() {
        #expect(!StoreSyncRefresh.isDue(presence: .active, lastImport: ago(5), lastRequest: ago(300), now: now))
    }

    /// Offline, a request imports nothing, so the request alone must hold off
    /// the next one, or every tick would ask.
    @Test func aRequestWithoutAnImportHoldsOffTheNext() {
        #expect(!StoreSyncRefresh.isDue(presence: .active, lastImport: ago(600), lastRequest: ago(5), now: now))
        #expect(!StoreSyncRefresh.isDue(presence: .active, lastImport: nil, lastRequest: ago(5), now: now))
        #expect(StoreSyncRefresh.isDue(presence: .active, lastImport: nil, lastRequest: ago(20), now: now))
    }

    @Test func nothingYetChecksAtOnce() {
        #expect(StoreSyncRefresh.isDue(presence: .active, lastImport: nil, lastRequest: nil, now: now))
    }

    /// Every window closed or minimized leaves the Mac app in front.
    @Test func aMacAppInFrontWithNoVisibleWindowIsHidden() {
        let presence = StoreSyncRefresh.macPresence(isActive: true, isOnScreen: true, hasVisibleWindow: false)
        #expect(presence == .hidden)
    }

    @Test func aMacAppInFrontWithAVisibleWindowIsActive() {
        let presence = StoreSyncRefresh.macPresence(isActive: true, isOnScreen: true, hasVisibleWindow: true)
        #expect(presence == .active)
    }

    @Test func aMacAppBehindAnotherIsVisibleUntilFullyCovered() {
        let besideAnother = StoreSyncRefresh.macPresence(isActive: false, isOnScreen: true, hasVisibleWindow: true)
        let covered = StoreSyncRefresh.macPresence(isActive: false, isOnScreen: false, hasVisibleWindow: true)
        #expect(besideAnother == .visible)
        #expect(covered == .hidden)
    }

    /// The app's occlusion state may still read visible with every window
    /// closed.
    @Test func aMacAppBehindAnotherWithNoVisibleWindowIsHidden() {
        let presence = StoreSyncRefresh.macPresence(isActive: false, isOnScreen: true, hasVisibleWindow: false)
        #expect(presence == .hidden)
    }
}
