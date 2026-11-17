import CoreGraphics
import Testing

/// `TipPlacement.free`: the move-and-resize tip goes in free space beside
/// its block, never over another block or event.
@Suite("Tip placement")
struct TipPlacementTests {
    /// A block at 200...260 in 1000 pt of content; the tip is 100 pt tall
    /// with a 4 pt gap.
    private func place(_ obstacles: [ClosedRange<CGFloat>], anchor: ClosedRange<CGFloat> = 200...260, content: CGFloat = 1000) -> TipPlacement? {
        TipPlacement.free(anchor: anchor, height: 100, gap: 4, obstacles: obstacles, contentHeight: content)
    }

    @Test func goesBelowWhenItsFree() {
        #expect(place([]) == .below(top: 264))
    }

    /// The case from review: a current block starting where the missed one
    /// ends must stay uncovered.
    @Test func goesAboveWhenTheNextBlockTouches() {
        #expect(place([260...320]) == .above(bottom: 196))
    }

    @Test func belowNeedsItsGapFromTheNextBlock() {
        #expect(place([368...400]) == .below(top: 264))
        #expect(place([367...400]) == .above(bottom: 196))
    }

    @Test func goesAboveAtTheEndOfTheContent() {
        #expect(place([], content: 350) == .above(bottom: 196))
    }

    /// Hemmed in on both sides, or no room above the first hour: it waits.
    @Test func noneWithoutRoomOnEitherSide() {
        #expect(place([360...420, 150...200], anchor: 300...360) == nil)
        #expect(place([110...170], anchor: 50...110) == nil)
    }

    /// A block beside the anchor in another column that runs past its end
    /// is under the tip's width too.
    @Test func sideBySideBlocksCount() {
        #expect(place([200...300]) == .above(bottom: 196))
    }
}
