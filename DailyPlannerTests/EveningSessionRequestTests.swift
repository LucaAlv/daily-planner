import Testing

/// The open evening session request: what a reminder tap, the Open Evening
/// Session intent or the Evening Session control leaves for the `RootView`
/// the rules pick.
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

    /// The Evening Session control opens it like the intent; the log names it.
    @Test func aControlOpensLikeTheIntent() {
        var request = EveningSessionRequest()
        request.open(from: .control)
        #expect(request.isPending)
        #expect(request.opens == 1)
        let first = request.take()
        #expect(first)
        let second = request.take()
        #expect(!second)
        #expect(EveningSessionRequest.Source.control.rawValue == "control")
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

    /// Siri over the app: it has already resigned active when the open
    /// arrives, so no resign-active follows. Going to the background drops
    /// it instead, and the reason goes to the log.
    @Test func goingToTheBackgroundDropsAnOpenThatArrivedWhileInactive() {
        var request = EveningSessionRequest()
        _ = request.appLeft(.resignActive)
        request.open(from: .intent)
        let dropped = request.appLeft(.enterBackground)
        #expect(dropped)
        #expect(!request.isPending)
        #expect(EveningSessionRequest.Departure.enterBackground.rawValue == "background")
    }

    @Test func resigningActiveDropsAPendingOpen() {
        var request = EveningSessionRequest()
        request.open(from: .reminder)
        let dropped = request.appLeft(.resignActive)
        #expect(dropped)
        #expect(!request.isPending)
        #expect(EveningSessionRequest.Departure.resignActive.rawValue == "resign-active")
    }

    @Test func leavingWithNothingPendingChangesNothing() {
        var request = EveningSessionRequest()
        let dropped = request.appLeft(.enterBackground)
        #expect(!dropped)
        #expect(request == EveningSessionRequest())
    }
}
