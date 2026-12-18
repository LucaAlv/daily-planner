import SwiftUI
import Testing

/// Opening the evening session closes Recently Completed, and on the Mac its
/// pushed task detail gets no `onDisappear`, so that one writes its drafts as
/// the session opens (#220). Every other task detail stays open and keeps
/// its drafts: one that wrote too could put its stale copy over what another
/// window of the same task just saved.
@Suite("Session open drafts")
struct SessionOpenDraftsTests {
    @Test func aScreenThatStaysOpenKeepsItsDrafts() {
        #expect(!EnvironmentValues().sessionOpenBehavior.commitsDrafts)
    }

    @Test func aScreenTheSessionClosesWritesItsDrafts() {
        #expect(SessionOpenBehavior.closes.commitsDrafts)
    }
}
