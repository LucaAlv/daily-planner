import Foundation
import Testing

/// When the weekly session may be offered after launch, or on iPhone and iPad
/// after a return from the background (`LaunchImport`).
@Suite("Launch import")
struct LaunchImportTests {
    let launch = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func at(_ seconds: TimeInterval) -> Date { launch.addingTimeInterval(seconds) }

    func launched(syncs: Bool = true) -> LaunchImport { LaunchImport(syncs: syncs, launchedAt: launch) }

    // Value: protects=the weekly pages waiting for the launch's first iCloud import (TODOS "The weekly session done on one device still shows as due on another": the iPhone offered a week the Mac had planned, 2 s before its import brought the plan); fails_when=isReady ignores whether an import ended; why_new=no hold existed; seam=LaunchImport; no_claim=that the watcher sees the import event
    /// The iPhone's launch at 01:21:06: its import ended 2 s later. A failed
    /// import ends too (offline fails fast), and settles the same way.
    @Test func itHoldsUntilTheFirstImportEnds() {
        var imports = launched()
        #expect(!imports.isReady(now: at(0), fetchedThrough: 0))
        #expect(!imports.isReady(now: at(1.9), fetchedThrough: 0))
        imports.importEnded(at: at(2))
        #expect(imports.isReady(now: at(2), fetchedThrough: 1))
    }

    /// No account, or an import event the watcher missed: it opens anyway
    /// once the cap has passed.
    @Test(arguments: [(9.0, false), (10.0, true), (60.0, true)])
    func withoutAnImportItOpensAtTheCap(seconds: TimeInterval, ready: Bool) {
        #expect(launched().isReady(now: at(seconds), fetchedThrough: 0) == ready)
    }

    /// Simulators and Debug Mac apps don't sync: nothing to wait for.
    @Test func aBuildThatDoesNotSyncIsReadyAtOnce() {
        #expect(launched(syncs: false).isReady(now: at(0), fetchedThrough: 0))
    }

    // Value: protects=the pages not flashing for one frame between the import ending and the view's re-fetch of PeriodPlan; fails_when=isReady ignores fetchedThrough; why_new=new rule; seam=LaunchImport; no_claim=SwiftUI's onChange ordering
    /// The plans the view holds were fetched before the import ended, so the
    /// gate stays shut until it has fetched again.
    @Test func itHoldsUntilTheFetchHasCaughtUp() {
        var imports = launched()
        imports.importEnded(at: at(2))
        #expect(!imports.isReady(now: at(2), fetchedThrough: 0))
        #expect(!imports.isReady(now: at(30), fetchedThrough: -1))
        #expect(imports.isReady(now: at(2), fetchedThrough: 1))
    }

    /// Back from the background on iPhone and iPad, the store may again lag
    /// another device: an import that ended before doesn't count, the next
    /// one or the cap from the return does.
    @Test func aReturnHoldsAgainUntilTheNextImportOrTheCap() {
        var imports = launched()
        imports.importEnded(at: at(2))
        imports.rearm(at: at(100))
        #expect(!imports.isReady(now: at(101), fetchedThrough: 1))
        #expect(!imports.isReady(now: at(109), fetchedThrough: 1))
        #expect(imports.isReady(now: at(110), fetchedThrough: 1))

        imports.rearm(at: at(200))
        imports.importEnded(at: at(202))
        #expect(imports.isReady(now: at(202), fetchedThrough: 2))
    }

    /// Every import end counts, before and after a return, so a fetch made
    /// before the return's import never passes for one made after it.
    @Test func importsKeepCountingAcrossReturns() {
        var imports = launched()
        imports.importEnded(at: at(2))
        imports.importEnded(at: at(25))
        imports.rearm(at: at(100))
        imports.importEnded(at: at(102))
        #expect(imports.importsEnded == 3)
        #expect(!imports.isReady(now: at(102), fetchedThrough: 2))
        #expect(imports.isReady(now: at(102), fetchedThrough: 3))
    }
}
