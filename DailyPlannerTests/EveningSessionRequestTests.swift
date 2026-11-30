import Testing

/// The open evening session request: what a reminder tap or the Open Evening
/// Session intent leaves for the `RootView` the rules pick.
@Suite("Evening session request")
struct EveningSessionRequestTests {
    @Test func nothingIsPendingAtFirst() {
        let request = EveningSessionRequest()
        #expect(!request.isPending)
        #expect(request.opens == 0)
    }

    @Test func openingLeavesOnePendingAndCountsTheOpen() {
        var request = EveningSessionRequest()
        request.open(from: .intent)
        #expect(request.isPending)
        #expect(request.opens == 1)
    }

    @Test func oneTakeTakesTheOpenAndASecondFindsNothing() {
        var request = EveningSessionRequest()
        request.open(from: .reminder)
        let first = request.take()
        #expect(first)
        #expect(!request.isPending)
        let second = request.take()
        #expect(!second)
        #expect(request.opens == 1)
    }

    /// A second open before anyone took the first still closes the sheets
    /// again, but leaves one session to open.
    @Test func aSecondOpenWhilePendingCountsButOneTakeClearsIt() {
        var request = EveningSessionRequest()
        request.open(from: .reminder)
        request.open(from: .intent)
        #expect(request.opens == 2)
        let first = request.take()
        #expect(first)
        let second = request.take()
        #expect(!second)
    }

    /// Resigning active (or the Mac finding no window) drops an open nobody
    /// took; the answer says whether there was one, for the log.
    @Test func dropClearsAPendingOpen() {
        var request = EveningSessionRequest()
        request.open(from: .intent)
        let dropped = request.drop()
        #expect(dropped)
        #expect(!request.isPending)
        #expect(request.opens == 1)
        let taken = request.take()
        #expect(!taken)
    }

    @Test func dropWithNothingPendingSaysSo() {
        var request = EveningSessionRequest()
        let dropped = request.drop()
        #expect(!dropped)
        #expect(request == EveningSessionRequest())
    }
}
