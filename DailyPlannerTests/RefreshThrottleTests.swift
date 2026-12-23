import Foundation
import Testing

@Suite("Refresh throttle")
struct RefreshThrottleTests {
    /// Time that moves only when a test or a wait moves it, and the moments
    /// a refresh ran and a wait was for, counted from the start.
    @MainActor final class Time {
        let start = ContinuousClock.now
        var passed: Duration = .zero
        var refreshes: [Duration] = []
        var waits: [Duration] = []

        func throttle() -> RefreshThrottle {
            RefreshThrottle(
                interval: .seconds(2), now: { self.start + self.passed },
                sleep: { end in
                    self.waits.append(end - self.start)
                    self.passed = max(self.passed, end - self.start)
                },
                refresh: { self.refreshes.append(self.passed) }
            )
        }
    }

    let time = Time()

    // Value: protects=a task added after a quiet spell is a name Siri knows at once; fails_when=every change waits, or the interval never ends; why_new=nothing compiles the updater in tests; seam=now, sleep; no_claim=that updateAppShortcutParameters works
    @Test func aChangeAfterAQuietSpellRefreshesAtOnce() {
        let throttle = time.throttle()

        throttle.changed()
        time.passed = .seconds(2)
        throttle.changed()

        #expect(time.refreshes == [.zero, .seconds(2)])
        #expect(throttle.trailing == nil)
    }

    // Value: protects=changes right after a refresh reach Siri too, in one refresh at the interval's end; fails_when=the trailing refresh never fires (names silently stop updating), fires per change, or comes early; why_new=as above; seam=now, sleep; no_claim=none
    @Test func changesWithinTheIntervalShareOneRefreshAtItsEnd() async {
        let throttle = time.throttle()
        throttle.refresh()

        for passed in [500, 1000, 1900] {
            time.passed = .milliseconds(passed)
            throttle.changed()
        }
        #expect(time.refreshes == [.zero])
        await throttle.trailing?.value

        #expect(time.refreshes == [.zero, .seconds(2)])
        #expect(time.waits == [.seconds(2)])
    }

    // Value: protects=the names keep updating after a trailing refresh, which starts an interval of its own; fails_when=the finished wait still counts as pending, so every later change is dropped, or its refresh doesn't start the interval; why_new=the test above stops at the first trailing refresh; seam=now, sleep; no_claim=none
    @Test func aChangeAfterATrailingRefreshWaitsForTheNextOne() async {
        let throttle = time.throttle()
        throttle.refresh()
        time.passed = .seconds(1)
        throttle.changed()
        await throttle.trailing?.value

        time.passed = .seconds(3)
        throttle.changed()
        #expect(time.refreshes == [.zero, .seconds(2)])
        await throttle.trailing?.value
        time.passed = .seconds(6)
        throttle.changed()

        #expect(time.refreshes == [.zero, .seconds(2), .seconds(4), .seconds(6)])
        #expect(time.waits == [.seconds(2), .seconds(4)])
    }
}
