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

    /// Two controls tapped before the app takes either: the last tap decides.
    @Test func theLatestRequestWins() {
        let request = ScreenRequest()
        request.open(.backlog)
        request.open(.eveningSession)
        #expect(request.take() == .eveningSession)
        #expect(request.take() == nil)
    }
}
