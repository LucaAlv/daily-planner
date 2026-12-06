import Testing

@Suite("ScreenRequest")
@MainActor
struct ScreenRequestTests {
    @Test func nothingIsPendingAtFirst() {
        let request = ScreenRequest()
        #expect(request.pending == nil)
        #expect(request.take() == nil)
    }

    @Test func aRequestedScreenIsTakenOnce() {
        let request = ScreenRequest()
        request.open(.backlog)
        #expect(request.pending == .backlog)
        #expect(request.take() == .backlog)
        #expect(request.pending == nil)
        #expect(request.take() == nil)
    }

    /// The Evening Session control's request.
    @Test func anEveningSessionRequestIsTakenOnce() {
        let request = ScreenRequest()
        request.open(.eveningSession)
        #expect(request.pending == .eveningSession)
        #expect(request.take() == .eveningSession)
        #expect(request.pending == nil)
        #expect(request.take() == nil)
    }

    /// The Evening Session control's request that no `RootView` passed on
    /// before the app left the front (a cold launch sent to the background
    /// before it became active) is dropped, as the reminder drops an untaken
    /// open, so it never pulls you to Plan hours later.
    @Test func anUntakenEveningSessionRequestIsDroppedWhenTheAppLeaves() {
        let request = ScreenRequest()
        request.open(.eveningSession)
        let dropped = request.appLeft()
        #expect(dropped)
        #expect(request.pending == nil)
        #expect(request.take() == nil)
    }

    /// A Backlog request waits for the next activation, as it always has.
    @Test func aBacklogRequestOutlivesTheAppLeaving() {
        let request = ScreenRequest()
        request.open(.backlog)
        let dropped = request.appLeft()
        #expect(!dropped)
        #expect(request.take() == .backlog)
    }

    @Test func leavingWithNothingPendingDropsNothing() {
        let request = ScreenRequest()
        let dropped = request.appLeft()
        #expect(!dropped)
        #expect(request.pending == nil)
    }

    /// Two controls tapped before the app takes either: the last tap decides.
    @Test func theLatestRequestWins() {
        let request = ScreenRequest()
        request.open(.backlog)
        request.open(.eveningSession)
        #expect(request.take() == .eveningSession)
        #expect(request.take() == nil)
    }
}
