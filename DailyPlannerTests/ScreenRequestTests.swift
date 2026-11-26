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
}
