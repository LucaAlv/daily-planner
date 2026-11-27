import CoreGraphics
import Testing

/// Pulling past either end of the timeline flows into the day before or
/// after. `y` is the content's y at the top of the visible area: 0 at the
/// top, `maxY` at the bottom, beyond them while the view is pulled.
struct DayFlowTests {
    let maxY: CGFloat = 900

    @Test func insideTheDayNothingTurns() {
        #expect(DayFlow.pull(y: 0, maxY: maxY) == nil)
        #expect(DayFlow.pull(y: 450, maxY: maxY) == nil)
        #expect(DayFlow.pull(y: maxY, maxY: maxY) == nil)
    }

    @Test func pullingAboveTheTopReachesForTheDayBefore() {
        #expect(DayFlow.pull(y: -10, maxY: maxY) == DayFlow.Pull(turn: .previous, isArmed: false))
        #expect(DayFlow.pull(y: -DayFlow.distance, maxY: maxY) == DayFlow.Pull(turn: .previous, isArmed: true))
    }

    @Test func pullingBelowTheBottomReachesForTheDayAfter() {
        #expect(DayFlow.pull(y: maxY + 10, maxY: maxY) == DayFlow.Pull(turn: .next, isArmed: false))
        #expect(DayFlow.pull(y: maxY + DayFlow.distance, maxY: maxY) == DayFlow.Pull(turn: .next, isArmed: true))
    }

    /// A day shorter than the view can't scroll, so its bottom is its top:
    /// a pull up from there still reaches for the next day.
    @Test func aDayThatFitsTheViewTurnsBothWays() {
        #expect(DayFlow.pull(y: DayFlow.distance, maxY: 0)?.turn == .next)
        #expect(DayFlow.pull(y: -DayFlow.distance, maxY: 0)?.turn == .previous)
    }

    /// Letting go turns the page only once the pull went far enough.
    @Test func lettingGoTurnsOnlyWhenArmed() {
        #expect(DayFlow.turn(lettingGoAt: -DayFlow.distance - 1, maxY: maxY) == .previous)
        #expect(DayFlow.turn(lettingGoAt: maxY + DayFlow.distance, maxY: maxY) == .next)
        #expect(DayFlow.turn(lettingGoAt: -DayFlow.distance + 1, maxY: maxY) == nil)
        #expect(DayFlow.turn(lettingGoAt: 300, maxY: maxY) == nil)
    }

    @Test func aBrokenOffsetTurnsNothing() {
        #expect(DayFlow.pull(y: .nan, maxY: maxY) == nil)
        #expect(DayFlow.pull(y: -.infinity, maxY: maxY) == nil)
    }
}
