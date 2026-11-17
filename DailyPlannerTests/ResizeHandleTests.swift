import CoreGraphics
import Testing

/// `ResizeHandle.hitRect`: a selected block's grabber gets a 44 pt target on
/// its bottom edge, however short the block.
@Suite("Resize handle")
struct ResizeHandleTests {
    private func target(_ frame: CGRect) -> CGRect {
        ResizeHandle.hitRect(blockFrame: frame, side: 44)
    }

    /// An hour block: centred on the bottom edge, half inside and half below.
    @Test func centresOnTheBottomEdgeOfATallBlock() {
        #expect(target(CGRect(x: 100, y: 200, width: 200, height: 60)) == CGRect(x: 178, y: 238, width: 44, height: 44))
    }

    /// A 15-minute block: the bottom half is the target, and the rest of it
    /// hangs past the edge, so the top half still ticks, opens and moves.
    @Test func takesOnlyTheBottomHalfOfAShortBlock() {
        let rect = target(CGRect(x: 100, y: 200, width: 200, height: 15))
        #expect(rect.minY == 207.5)
        #expect(rect.height == 44)
        #expect(rect.maxY == 251.5)
    }

    /// Exactly the side tall: still half and half.
    @Test func halfAndHalfAtTheSide() {
        #expect(target(CGRect(x: 0, y: 0, width: 100, height: 44)).minY == 22)
    }

    /// A column narrower than the target: the target keeps its width,
    /// centred on the column, and spills to both sides.
    @Test func keepsItsWidthOnANarrowColumn() {
        let rect = target(CGRect(x: 100, y: 0, width: 30, height: 60))
        #expect(rect.width == 44)
        #expect(rect.midX == 115)
    }

    /// A degenerate block starts its target at its edge.
    @Test func emptyBlockStartsAtItsEdge() {
        #expect(target(CGRect(x: 0, y: 300, width: 100, height: 0)).minY == 300)
    }
}
