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

    private let shown = StoreSyncRefresh.MacWindow(isVisible: true, canBecomeMain: true)
    /// A closed or minimized window.
    private let putAway = StoreSyncRefresh.MacWindow(isVisible: false, canBecomeMain: true)
    /// On screen, but no window of the app's own, like a panel.
    private let panel = StoreSyncRefresh.MacWindow(isVisible: true, canBecomeMain: false)

    private func presence(
        isActive: Bool = true, isOnScreen: Bool = true, windows: [StoreSyncRefresh.MacWindow]
    ) -> StoreSyncRefresh.Presence {
        StoreSyncRefresh.macPresence(isActive: isActive, isOnScreen: isOnScreen, windows: windows)
    }

    /// Every window closed or minimized leaves the Mac app in front.
    @Test func aMacAppInFrontWithNoVisibleWindowIsHidden() {
        #expect(presence(windows: []) == .hidden)
        #expect(presence(windows: [putAway, putAway]) == .hidden)
    }

    @Test func aVisibleWindowThatCannotBecomeMainDoesNotCount() {
        #expect(presence(windows: [panel]) == .hidden)
    }

    /// Visible and able to become main have to be true of the same window.
    @Test func oneWindowHasToBeBothVisibleAndAbleToBecomeMain() {
        #expect(presence(windows: [putAway, panel]) == .hidden)
    }

    @Test func aMacAppInFrontWithAVisibleWindowIsActive() {
        #expect(presence(windows: [shown]) == .active)
        #expect(presence(windows: [putAway, panel, shown]) == .active)
    }

    /// A window can be ordered in and still show nothing, such as with the
    /// display asleep.
    @Test func aMacAppInFrontWithNothingOnScreenIsHidden() {
        #expect(presence(isOnScreen: false, windows: [shown]) == .hidden)
    }

    @Test func aMacAppBehindAnotherIsVisibleUntilFullyCovered() {
        #expect(presence(isActive: false, windows: [shown]) == .visible)
        #expect(presence(isActive: false, isOnScreen: false, windows: [shown]) == .hidden)
    }

    /// The app's occlusion state may still read visible with every window
    /// closed.
    @Test func aMacAppBehindAnotherWithNoVisibleWindowIsHidden() {
        #expect(presence(isActive: false, windows: [putAway]) == .hidden)
    }
}
