import Foundation
import Testing

/// When Goals for the Month scrolls to a goal New Goal just set for a later
/// month: only once the sheet has closed and Coming Up lists the goal, and
/// only once.
@Suite("Coming Up reveal")
struct ComingUpRevealTests {
    let december = GoalPeriod.month(containing: CalendarDay(year: 2026, month: 12, day: 1))
    let january = CalendarDay(year: 2027, month: 1, day: 1)
    let goal = UUID()

    func addedForJanuary() -> ComingUpReveal {
        var reveal = ComingUpReveal()
        reveal.sheetOpened()
        reveal.added(goal, periodStart: january, page: december)
        return reveal
    }

    @Test func aGoalForThePagesMonthIsNeverRevealed() {
        var reveal = ComingUpReveal()
        reveal.sheetOpened()
        reveal.added(goal, periodStart: december.lowerBound, page: december)
        reveal.sheetClosed()
        #expect(reveal.take(listed: [goal]) == nil)
    }

    /// The query reports the save while the sheet is still closing: no scroll
    /// under it. Once it has closed, the goal is revealed, and only once.
    @Test func aLaterGoalWaitsForTheSheetToClose() {
        var reveal = addedForJanuary()
        #expect(reveal.take(listed: [goal]) == nil)
        reveal.sheetClosed()
        #expect(reveal.take(listed: [goal]) == goal)
        #expect(reveal.take(listed: [goal]) == nil)
    }

    /// The sheet closed before Coming Up had the goal: it's revealed when it
    /// arrives.
    @Test func aLaterGoalListedAfterTheSheetClosedIsRevealedThen() {
        var reveal = addedForJanuary()
        reveal.sheetClosed()
        #expect(reveal.take(listed: []) == nil)
        #expect(reveal.take(listed: [UUID()]) == nil)
        #expect(reveal.take(listed: [goal]) == goal)
    }

    /// Cancel, or a save that failed: nothing was added.
    @Test func nothingAddedRevealsNothing() {
        var reveal = ComingUpReveal()
        reveal.sheetOpened()
        reveal.sheetClosed()
        #expect(reveal.take(listed: [goal]) == nil)
    }

    /// New Goal again forgets a goal that never showed up (deleted by sync).
    @Test func openingTheSheetAgainForgetsAnEarlierGoal() {
        var reveal = addedForJanuary()
        reveal.sheetClosed()
        reveal.sheetOpened()
        reveal.sheetClosed()
        #expect(reveal.take(listed: [goal]) == nil)
    }
}
