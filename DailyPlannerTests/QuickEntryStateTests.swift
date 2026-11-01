import Testing

@Suite("QuickEntryState")
struct QuickEntryStateTests {
    private func filled() -> QuickEntryState {
        QuickEntryState(title: "Call the bank", choice: .preset(30))
    }

    private func failed() -> QuickEntryState {
        var state = filled()
        _ = state.finish(.failed)
        return state
    }

    @Test func messageText() {
        #expect(QuickEntryState.saveFailedMessage == "Couldn't save this task. Try again.")
    }

    @Test(arguments: [
        (QuickEntryState.Outcome.blank, "", EstimateChoice.none, false, false),
        (.captured, "", .none, false, true),
        (.failed, "Call the bank", .preset(30), true, true),
    ])
    func finishFromFilledDraft(
        outcome: QuickEntryState.Outcome, title: String, choice: EstimateChoice,
        saveFailed: Bool, keepsFocus: Bool
    ) {
        var state = filled()
        let focus = state.finish(outcome)
        #expect(focus == keepsFocus)
        #expect(state.title == title)
        #expect(state.choice == choice)
        #expect(state.saveFailed == saveFailed)
    }

    @Test func failedThenCapturedClears() {
        var state = failed()
        let keepsFocus = state.finish(.captured)
        #expect(keepsFocus)
        #expect(state == QuickEntryState())
    }

    @Test func failedThenBlankClears() {
        var state = failed()
        let keepsFocus = state.finish(.blank)
        #expect(!keepsFocus)
        #expect(state == QuickEntryState())
    }

    @Test func failedThenFailedStaysFailed() {
        var state = failed()
        let keepsFocus = state.finish(.failed)
        #expect(keepsFocus)
        #expect(state.saveFailed)
        #expect(state.title == "Call the bank")
        #expect(state.choice == .preset(30))
    }

    @Test func editingTheTitleKeepsTheMessage() {
        var state = failed()
        state.title = "Call the bank about the card"
        #expect(state.saveFailed)
    }

    @Test func pickingAnEstimateKeepsTheMessage() {
        var state = failed()
        state.choice = .custom(45)
        #expect(state.saveFailed)
    }

    @Test func emptyingTheTitleClearsTheMessage() {
        var state = failed()
        state.title = ""
        #expect(!state.saveFailed)
    }

    @Test func emptyingTheTitleKeepsTheEstimate() {
        var state = failed()
        state.title = ""
        #expect(state.choice == .preset(30))
    }
}
