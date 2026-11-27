import Foundation
import Testing

/// A 400 pt view over 1000 pt of content, scrolled to 200.
struct TimelineRevealScrollTests {
    func offset(revealing span: ClosedRange<CGFloat>, from offset: CGFloat = 200) -> CGFloat? {
        TimelineReveal.scrollOffset(revealing: span, from: offset, visibleHeight: 400, maxOffset: 600, margin: 24)
    }

    @Test func inViewStays() {
        #expect(offset(revealing: 300...400) == nil)
        #expect(offset(revealing: 224...576) == nil)  // margins exactly fit
    }

    @Test func belowTheViewScrollsDownToItsEndAndMargin() {
        #expect(offset(revealing: 560...620) == 244)
    }

    @Test func aboveTheViewScrollsUpToItsStartAndMargin() {
        #expect(offset(revealing: 180...240) == 156)
    }

    @Test func aSpanTallerThanTheViewShowsItsTop() {
        #expect(offset(revealing: 400...900) == 400)
        #expect(offset(revealing: 100...700) == 100)
    }

    @Test func marginsShrinkToFitAnAlmostFullSpan() {
        // 380 pt leaves 10 pt each side.
        #expect(offset(revealing: 500...880) == 490)
    }

    @Test func clampsToTheContent() {
        #expect(offset(revealing: 10...60) == 0)
        #expect(offset(revealing: 950...1000) == 600)
        #expect(offset(revealing: 950...1000, from: 600) == nil)  // already at the end
    }

    @Test func noViewNoScroll() {
        #expect(TimelineReveal.scrollOffset(revealing: 0...10, from: 0, visibleHeight: 0, maxOffset: 0, margin: 24) == nil)
    }
}

/// 6:00–24:00 drawn, a view to scroll.
struct TimelineRevealReadyTests {
    let drawn = TimelineHours(start: 6, end: 24)

    func span(start: Int?, minutes: Int = 60, drawn: TimelineHours? = nil, visibleHeight: CGFloat = 400) -> Range<Int>? {
        TimelineReveal.readySpan(start: start, minutes: minutes, drawn: drawn ?? self.drawn, visibleHeight: visibleHeight)
    }

    @Test func aTimedBlockInsideTheRangeIsReady() {
        #expect(span(start: 9 * 60 + 45, minutes: 15) == (9 * 60 + 45)..<(10 * 60))
        // Both edges included.
        #expect(span(start: 6 * 60) == (6 * 60)..<(7 * 60))
        #expect(span(start: 23 * 60) == (23 * 60)..<(24 * 60))
    }

    @Test func anAnytimeBlockIsNotReady() {
        #expect(span(start: nil) == nil)
    }

    @Test func aBlockStraddlingTheDrawnRangeWaitsForItToWiden() {
        #expect(span(start: 5 * 60 + 30) == nil)
        #expect(span(start: 16 * 60 + 30, drawn: TimelineHours(start: 6, end: 17)) == nil)
        #expect(span(start: 5 * 60 + 30, drawn: TimelineHours(start: 5, end: 24)) == (5 * 60 + 30)..<(6 * 60 + 30))
    }

    @Test func withoutAViewNothingIsReady() {
        #expect(span(start: 9 * 60, visibleHeight: 0) == nil)
    }

    /// The default day runs on to 6:00, so a block across midnight is revealed whole.
    @Test func aBlockAcrossMidnightIsRevealedWhole() {
        #expect(span(start: 23 * 60 + 30, drawn: .default) == (23 * 60 + 30)..<(24 * 60 + 30))
    }

        @Test func aZeroLengthBlockStillHasAMinute() {
        #expect(span(start: 9 * 60, minutes: 0) == (9 * 60)..<(9 * 60 + 1))
    }
}
