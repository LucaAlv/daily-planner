import Testing

@Suite("Estimate prompt swap")
struct PromptSwapTests {
    /// Nothing waiting, or a sheet: the new prompt opens at once.
    @Test func aPromptOverNoPopoverOpensAtOnce() {
        var swap = PromptSwap<String>()
        #expect(swap.ask("A", over: nil) == .now)
        #expect(swap.ask("A", over: .sheet) == .now)
    }

    /// Over a waiting popover the new prompt waits for it to close, and
    /// comes due once the wait is over.
    @Test func aPromptOverAPopoverWaitsAndThenComesDue() throws {
        var swap = PromptSwap<String>()
        let ticket = try #require(swap.ask("A", over: .popover).ticket)
        #expect(swap.due(ticket) == "A")
        #expect(swap.due(ticket) == nil)
    }

    /// A second prompt while one waits (the popover is gone, still closing)
    /// waits too, instead of opening over the closing popover, and takes the
    /// earlier one's place: only the newest comes due.
    @Test func aPromptBehindAWaitingOneWaitsInItsPlace() throws {
        var swap = PromptSwap<String>()
        let first = try #require(swap.ask("A", over: .popover).ticket)
        let second = try #require(swap.ask("B", over: nil).ticket)
        #expect(swap.due(first) == nil)
        #expect(swap.due(second) == "B")
    }

    /// A prompt that opened meanwhile (a drop's own) is the newest: the
    /// waiting one never opens after it's been dealt with.
    @Test func aPromptThatOpenedDropsTheWaitingOne() throws {
        var swap = PromptSwap<String>()
        let ticket = try #require(swap.ask("A", over: .popover).ticket)
        swap.opened()
        #expect(swap.due(ticket) == nil)
    }

    /// The page leaving the front or going away cancels the waiting prompt,
    /// handing it back so an add can say it didn't happen; then nothing
    /// comes due, and the next prompt opens at once.
    @Test func cancellingHandsBackTheWaitingPrompt() throws {
        var swap = PromptSwap<String>()
        let ticket = try #require(swap.ask("A", over: .popover).ticket)
        #expect(swap.cancel() == "A")
        #expect(swap.cancel() == nil)
        #expect(swap.due(ticket) == nil)
        #expect(swap.ask("B", over: nil) == .now)
    }

    nonisolated static let today = CalendarDay(year: 2026, month: 11, day: 29)
    nonisolated static let yesterday = CalendarDay(year: 2026, month: 11, day: 28)

    /// Once due, the prompt asks for the estimate of a task still in the
    /// backlog without one, on today or later.
    @Test func aDuePromptAsks() {
        #expect(DuePrompt.resolve(day: Self.today, today: Self.today, inBacklog: true, estimateMinutes: nil) == .ask)
    }

    /// The task got an estimate while it waited (another device, its
    /// detail): it's planned with that, as it would have been at once.
    @Test func aTaskThatGotAnEstimateIsPlacedWithIt() {
        #expect(
            DuePrompt.resolve(day: Self.today, today: Self.today, inBacklog: true, estimateMinutes: 30)
                == .place(minutes: 30)
        )
    }

    /// A task that left the backlog, or a day that went past at midnight,
    /// can't be planned: it's cancelled, and an add says so.
    @Test func aDuePromptThatCantLandIsCancelled() {
        #expect(
            DuePrompt.resolve(day: Self.today, today: Self.today, inBacklog: false, estimateMinutes: nil)
                == .cancel(stillInBacklog: false)
        )
        #expect(
            DuePrompt.resolve(day: Self.yesterday, today: Self.today, inBacklog: true, estimateMinutes: 30)
                == .cancel(stillInBacklog: true)
        )
    }
}
