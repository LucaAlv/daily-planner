import Foundation
import Testing
#if os(iOS)
import UIKit
#endif

/// When the weekly session may be offered after launch, or on iPhone and iPad
/// after a return from the background (`LaunchImport`).
@Suite("Launch import")
struct LaunchImportTests {
    let launch = LaunchImport.Moment(date: Date(timeIntervalSinceReferenceDate: 800_000_000), instant: .now)

    /// `seconds` after launch, on both clocks alike.
    func at(_ seconds: TimeInterval) -> LaunchImport.Moment {
        LaunchImport.Moment(date: launch.date.addingTimeInterval(seconds), instant: launch.instant + .seconds(seconds))
    }

    /// `seconds` after launch on the wall clock, as CloudKit dates its events.
    func date(_ seconds: TimeInterval) -> Date { launch.date.addingTimeInterval(seconds) }

    func launched(syncs: Bool = true) -> LaunchImport { LaunchImport(syncs: syncs, launchedAt: launch) }

    // Value: protects=the weekly pages waiting for the launch's first iCloud import (TODOS "The weekly session done on one device still shows as due on another": the iPhone offered a week the Mac had planned, 2 s before its import brought the plan); fails_when=isReady ignores whether an import ended; why_new=no hold existed; seam=LaunchImport; no_claim=that the watcher sees the import event
    /// The iPhone's launch at 01:21:06: its import ended 2 s later. A failed
    /// import ends too (offline fails fast), and settles the same way.
    @Test func itHoldsUntilTheFirstImportEnds() {
        var imports = launched()
        #expect(!imports.isReady(now: at(0), account: .available, fetchedThrough: 0))
        #expect(!imports.isReady(now: at(1.9), account: .available, fetchedThrough: 0))
        imports.importEnded(startedAt: date(1), endedAt: date(2))
        #expect(imports.isReady(now: at(2), account: .available, fetchedThrough: 1))
    }

    /// No account, or an import event the watcher missed: it opens anyway
    /// once the cap has passed.
    @Test(arguments: [(9.0, false), (10.0, true), (60.0, true)])
    func withoutAnImportItOpensAtTheCap(seconds: TimeInterval, ready: Bool) {
        #expect(launched().isReady(now: at(seconds), account: .available, fetchedThrough: 0) == ready)
    }

    // Value: protects=Plan's Start not staying disabled past the cap when the clock is set back during the hold (TODOS "Import hold, smaller follow-ups": Codex on PR 107); fails_when=isHolding compares the cap on the wall clock; why_new=every other test moves both clocks together; seam=LaunchImport; no_claim=that the watcher's cap tick wakes on time (Task.sleep on the continuous clock)
    /// Setting the clock back an hour during the hold doesn't stretch it:
    /// 11 s after launch it's over, whatever the wall clock reads.
    @Test func aBackwardClockChangeDoesNotExtendTheHold() {
        let setBack = LaunchImport.Moment(
            date: launch.date.addingTimeInterval(-3600 + 11), instant: launch.instant + .seconds(11)
        )
        #expect(!launched().isHolding(now: setBack, account: .available))
        #expect(launched().isReady(now: setBack, account: .available, fetchedThrough: 0))
    }

    // Value: protects=Plan's Start not waiting the full 10 s on a device without an iCloud account, which no import will ever reach (TODOS "Import hold, smaller follow-ups"); fails_when=isHolding ignores the account, or skips the hold for an account still being checked or one that's there, or the watcher doesn't pass the account it was started with; why_new=the hold had no account input; seam=LaunchImport, LaunchImportWatch; no_claim=that CKContainer.accountStatus never answers noAccount early in a launch that has an account
    /// Without an iCloud account no import comes: it's ready at once. While
    /// the account is still being checked, or is there, it holds as before;
    /// a later sign-in holds again within the cap.
    @Test(arguments: [(SyncAccount.noAccount, false), (.checking, true), (.available, true)])
    func withoutAnAccountItDoesNotHold(account: SyncAccount, holds: Bool) {
        #expect(launched().isHolding(now: at(0), account: account) == holds)
        #expect(launched().isReady(now: at(0), account: account, fetchedThrough: 0) == !holds)
        #expect(!launched(syncs: false).isHolding(now: at(0), account: account))
    }

    // Value: protects=Plan's Start holding on a return after the person signed in to iCloud while the app was in the background (review 2026-12-06, Codex: SyncState keeps the old noAccount until the return's account check answers); fails_when=a noAccount answer read before the arming skips the hold, or a fresh one doesn't; why_new=the account had no time; seam=LaunchImport; no_claim=that CKContainer answers the return's check before the cap
    /// A "no account" answer read before a return may be stale: the person
    /// may have signed in meanwhile. It counts as still being checked until
    /// one read after the return comes; other answers count as they are.
    @Test func aNoAccountAnswerFromBeforeAReturnDoesNotSkipItsHold() {
        var imports = launched()
        let beforeReturn = LaunchImport.AccountAnswer(account: .noAccount, readAt: at(5).instant)
        #expect(imports.account(from: beforeReturn) == .noAccount)

        imports.rearm(at: at(100))
        #expect(imports.account(from: beforeReturn) == .checking)
        #expect(imports.isHolding(now: at(101), account: imports.account(from: beforeReturn)))
        let unread = LaunchImport.AccountAnswer(account: .noAccount, readAt: nil)
        #expect(imports.account(from: unread) == .checking)

        let afterReturn = LaunchImport.AccountAnswer(account: .noAccount, readAt: at(101).instant)
        #expect(imports.account(from: afterReturn) == .noAccount)
        #expect(!imports.isHolding(now: at(102), account: imports.account(from: afterReturn)))
        #expect(imports.account(from: .init(account: .available, readAt: at(5).instant)) == .available)
    }

    /// The watcher asks the account `start` gave it on every check, so the
    /// account's answer arriving after launch lets Start go at once, and an
    /// answer from before the arming doesn't.
    @MainActor @Test func theWatcherReadsTheAccountItWasStartedWith() {
        var answer = LaunchImport.AccountAnswer(account: .checking, readAt: nil)
        let watch = LaunchImportWatch(syncs: true, center: NotificationCenter(), now: { self.at(1) })
        watch.start(account: { answer })
        watch.arm(at: at(0))
        #expect(watch.isHolding)
        answer = .init(account: .noAccount, readAt: at(-1).instant)
        #expect(watch.isHolding)
        answer = .init(account: .noAccount, readAt: at(0.5).instant)
        #expect(!watch.isHolding)
        #expect(watch.isReady(fetchedThrough: 0))
    }

    /// Simulators and Debug Mac apps don't sync: nothing to wait for.
    @Test func aBuildThatDoesNotSyncIsReadyAtOnce() {
        #expect(launched(syncs: false).isReady(now: at(0), account: .available, fetchedThrough: 0))
    }

    // Value: protects=the pages not flashing for one frame between the import ending and the view's re-fetch of PeriodPlan; fails_when=isReady ignores fetchedThrough; why_new=new rule; seam=LaunchImport; no_claim=SwiftUI's onChange ordering
    /// The plans the view holds were fetched before the import ended, so the
    /// gate stays shut until it has fetched again.
    @Test func itHoldsUntilTheFetchHasCaughtUp() {
        var imports = launched()
        imports.importEnded(startedAt: date(1), endedAt: date(2))
        #expect(!imports.isReady(now: at(2), account: .available, fetchedThrough: 0))
        #expect(!imports.isReady(now: at(30), account: .available, fetchedThrough: -1))
        #expect(imports.isReady(now: at(2), account: .available, fetchedThrough: 1))
    }

    /// Back from the background on iPhone and iPad, the store may again lag
    /// another device: an import that ended before doesn't count, the next
    /// one or the cap from the return does.
    @Test func aReturnHoldsAgainUntilTheNextImportOrTheCap() {
        var imports = launched()
        imports.importEnded(startedAt: date(1), endedAt: date(2))
        imports.rearm(at: at(100))
        #expect(!imports.isReady(now: at(101), account: .available, fetchedThrough: 1))
        #expect(!imports.isReady(now: at(109), account: .available, fetchedThrough: 1))
        #expect(imports.isReady(now: at(110), account: .available, fetchedThrough: 1))

        imports.rearm(at: at(200))
        imports.importEnded(startedAt: date(201), endedAt: date(202))
        #expect(imports.isReady(now: at(202), account: .available, fetchedThrough: 2))
    }

    // Value: protects=a return's hold not settled by an import that ended before the return but whose event arrives after it; fails_when=importEnded settles without comparing its end to armedAt; why_new=every importEnded call in this suite ends after the arming; seam=none; no_claim=the order NotificationCenter delivers events in
    /// An import's event can arrive after the return from the background
    /// although the import ended before it: that one didn't see what the
    /// other device did meanwhile. One starting at the return itself counts.
    @Test func anImportThatEndedBeforeTheReturnDoesNotSettleIt() {
        var imports = launched()
        imports.rearm(at: at(100))
        imports.importEnded(startedAt: date(98), endedAt: date(99))
        #expect(imports.importsEnded == 1)
        #expect(!imports.isReady(now: at(101), account: .available, fetchedThrough: 1))
        #expect(imports.isReady(now: at(110), account: .available, fetchedThrough: 1))

        imports.rearm(at: at(200))
        imports.importEnded(startedAt: date(200), endedAt: date(201))
        #expect(imports.isReady(now: at(201), account: .available, fetchedThrough: 2))
    }

    // Value: protects=a return's hold not settled by an import that was already running when the app went to the background (review 2026-11-30); fails_when=importEnded settles on its end alone after a return; why_new=every return test's import starts after the return; seam=none; no_claim=that CloudKit reports an import's start as when it fetched
    /// An import already running when the app went to the background can end
    /// after the return, having fetched before the other device's change: it
    /// doesn't settle the return's hold, the next import does. At launch the
    /// store opens with the process, so an import that started before the
    /// watcher did still counts.
    @Test func aReturnIgnoresAnImportThatStartedBeforeIt() {
        var imports = launched()
        imports.importEnded(startedAt: date(-1), endedAt: date(2))
        #expect(!imports.isHolding(now: at(2), account: .available))

        imports.rearm(at: at(100))
        imports.importEnded(startedAt: date(95), endedAt: date(101))
        #expect(imports.isHolding(now: at(101), account: .available))
        imports.importEnded(startedAt: date(102), endedAt: date(103))
        #expect(!imports.isHolding(now: at(103), account: .available))
    }

    /// Every import end counts, before and after a return, so a fetch made
    /// before the return's import never passes for one made after it.
    @Test func importsKeepCountingAcrossReturns() {
        var imports = launched()
        imports.importEnded(startedAt: date(1), endedAt: date(2))
        imports.importEnded(startedAt: date(24), endedAt: date(25))
        imports.rearm(at: at(100))
        imports.importEnded(startedAt: date(101), endedAt: date(102))
        #expect(imports.importsEnded == 3)
        #expect(!imports.isReady(now: at(102), account: .available, fetchedThrough: 2))
        #expect(imports.isReady(now: at(102), account: .available, fetchedThrough: 3))
    }

    // Value: protects=Plan's Start waiting, as "Checking iCloud", only while the store hasn't heard from iCloud (review 2026-11-30: a Start tapped in the hold skipped or showed stale weekly pages); fails_when=isHolding ignores the import, the cap, a return or a build that doesn't sync, or a fetch lag reads as holding; why_new=new rule; seam=LaunchImport; no_claim=that PlanView disables Start on it
    /// Plan's Start waits while the hold is on, saying it checks iCloud. A
    /// fetch that lags an import shuts the gate for an update but isn't the
    /// hold, so Start doesn't flash "Checking iCloud" after every import.
    @Test func itHoldsStartOnlyUntilTheImportOrTheCap() {
        var imports = launched()
        #expect(imports.isHolding(now: at(0), account: .available))
        #expect(imports.isHolding(now: at(9.9), account: .available))
        #expect(!imports.isHolding(now: at(10), account: .available))

        imports.importEnded(startedAt: date(1), endedAt: date(2))
        #expect(!imports.isHolding(now: at(2), account: .available))
        #expect(!imports.isReady(now: at(2), account: .available, fetchedThrough: 0))

        imports.rearm(at: at(100))
        #expect(imports.isHolding(now: at(101), account: .available))
        imports.importEnded(startedAt: date(101), endedAt: date(102))
        #expect(!imports.isHolding(now: at(102), account: .available))

        #expect(!launched(syncs: false).isHolding(now: at(0), account: .available))
    }

    // Value: protects=the 10 s cap counting from launch, when the store opens, not from the evening cue's first read of the watcher (TODOS "Import hold, smaller follow-ups": the hold started at the watcher's first access); fails_when=the watcher arms itself when built or read, or an import ending before arming settles the hold, or an unarmed watcher holds; why_new=the watcher wasn't compiled into the tests; seam=LaunchImportWatch; no_claim=that DailyPlannerApp.init calls start and arm (no hostless test can see the App)
    /// Built and read before the store has opened, the watcher doesn't
    /// hold: a missing `arm` never leaves Start disabled. Armed, it holds for
    /// the cap from then, and an import that ended before doesn't settle it;
    /// the next one does.
    @MainActor @Test func theHoldCountsFromArmingNotFromTheFirstRead() {
        var current = at(-30)
        let watch = LaunchImportWatch(syncs: true, center: NotificationCenter(), now: { current })
        #expect(!watch.isHolding)
        #expect(watch.isReady(fetchedThrough: 0))

        watch.importEnded(startedAt: date(-2), endedAt: date(-1))
        #expect(watch.importsEnded == 1)
        watch.arm(at: at(0))
        current = at(1)
        #expect(watch.isHolding)
        current = at(9.9)
        #expect(watch.isHolding)
        current = at(10)
        #expect(!watch.isHolding)
        #expect(watch.isReady(fetchedThrough: 1))

        current = at(-30)
        let settled = LaunchImportWatch(syncs: true, center: NotificationCenter(), now: { current })
        settled.arm(at: at(0))
        current = at(2)
        settled.importEnded(startedAt: date(1), endedAt: date(2))
        #expect(!settled.isHolding)
        #expect(settled.isReady(fetchedThrough: 1))
    }

    // Generated by /gstack-ship test coverage audit.
    // Value: protects=LaunchImportWatch.arm arming only once, so a settled launch hold stays settled; fails_when=the armedAt == nil guard in arm is removed and a second arm holds again for a new cap; why_new=theHoldCountsFromArmingNotFromTheFirstRead arms each watcher once; seam=none; no_claim=that the app calls arm only once (DailyPlannerApp.init isn't reachable hostless)
    /// A second `arm` does nothing: the hold an import settled stays
    /// settled, and the cap still counts from the first arming.
    @MainActor @Test func aSecondArmDoesNotHoldAgain() {
        var current = at(0)
        let watch = LaunchImportWatch(syncs: true, center: NotificationCenter(), now: { current })
        watch.arm(at: at(0))
        current = at(2)
        watch.importEnded(startedAt: date(1), endedAt: date(2))
        watch.arm(at: at(3))
        current = at(4)
        #expect(!watch.isHolding)

        let unsettled = LaunchImportWatch(syncs: true, center: NotificationCenter(), now: { current })
        unsettled.arm(at: at(0))
        unsettled.arm(at: at(8))
        current = at(10)
        #expect(!unsettled.isHolding)
    }

    #if os(iOS)
    // Generated by /gstack-ship test coverage audit.
    // Value: protects=a return from the background (willEnterForeground) holding the weekly session again until an import ends or the cap passes; fails_when=start stops observing willEnterForeground, or rearm doesn't reset the settled hold; why_new=no test posted the foreground notification to a started watcher; seam=none; no_claim=that the system posts it on return (own NotificationCenter stands in for .default)
    /// Settled at launch, the watcher holds again when the app returns to
    /// the foreground, and a later import settles it again.
    @MainActor @Test func aReturnFromTheBackgroundHoldsAgain() {
        var current = at(0)
        let center = NotificationCenter()
        let watch = LaunchImportWatch(syncs: true, center: center, now: { current })
        watch.start(account: { .init(account: .available, readAt: nil) })
        watch.arm(at: at(0))
        current = at(2)
        watch.importEnded(startedAt: date(1), endedAt: date(2))
        #expect(!watch.isHolding)

        current = at(100)
        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        current = at(101)
        #expect(watch.isHolding)
        watch.importEnded(startedAt: date(101), endedAt: date(102))
        current = at(102)
        #expect(!watch.isHolding)
    }

    /// While the store can't be opened, coming back to the app doesn't start
    /// a hold: the one that counts starts when a retry opens the store.
    @MainActor @Test func aReturnBeforeTheStoreOpensLeavesItsHold() {
        var current = at(0)
        let center = NotificationCenter()
        let watch = LaunchImportWatch(syncs: true, center: center, now: { current })
        watch.start(account: { .init(account: .available, readAt: nil) })
        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        #expect(!watch.isHolding)

        current = at(60)
        watch.arm(at: at(60))
        #expect(watch.isHolding)
        current = at(70)
        #expect(!watch.isHolding)
    }
    #endif
}
