import CoreGraphics
import Testing

/// A lifted timeline block's pointer since its lift began. y is scroll-content
/// y; the offset is the visible top's.
@Suite("Lift pointer")
struct LiftPointerTests {
    // Value: protects=a Mac release that finds its lift cancelled first rebuilds the drop with the travel the preview showed, also once the empty strip slid in under a still pointer (pass-2 review blocker: the rebuild fell back to the static travel, 30 pt instead of 0); fails_when=the pointer's edge state is lost or ignored after the top moved; why_new=the rebuild had no state of its own to read; seam=LiftPointer; no_claim=that the view keeps it past the lift's end
    @Test func aStillPointerTheStripSlidUnderTravelsNowhere() {
        // Lifted 22 pt below the visible top at offset 400.
        var pointer = LiftPointer(id: 1, contentY: 422, offset: 400, visibleHeight: 600)
        // The strip slid in: the top moved 52 pt down, the grid held in place.
        pointer.topHeld(52)
        #expect(pointer.travel(to: 422, offset: 452, visibleHeight: 548) == 0)
        // The same once the strip has gone again and the grid scrolled back.
        #expect(pointer.travel(to: 422, offset: 400, visibleHeight: 600) == 0)
        // A move down still travels.
        #expect(pointer.travel(to: 472, offset: 452, visibleHeight: 548) == 50)
    }

    // Value: protects=a block lifted near the top of an empty Timeline strip, dragged down into the grid and brought back up onto the strip, drops there (pass-2 review blocker: the move up counted from where the lift began, so it was refused and the grid raced up to the day's first hour); fails_when=the move up is measured from the start, not from the lowest point reached; why_new=LiftToAnytime's tests take the point to measure from as given; seam=LiftPointer; no_claim=the strip lighting, or the view feeding every move
    @Test func aLiftThatWentDownAndCameBackUpOntoTheStripIsOverIt() {
        // Lifted 10 pt below the visible top at offset 400; the strip slid in.
        var pointer = LiftPointer(id: 1, contentY: 410, offset: 400, visibleHeight: 600)
        pointer.topHeld(52)
        #expect(!pointer.isOverStrip(at: 410, offset: 452, reach: 16))
        // Down into the grid, then back up onto the middle of the strip.
        pointer.move(to: 752, offset: 452, visibleHeight: 548)
        pointer.move(to: 426, offset: 452, visibleHeight: 548)
        #expect(pointer.isOverStrip(at: 426, offset: 452, reach: 16))
    }

    // Value: protects=a Mac release that finds its lift cancelled first lands where the pointer is released, not where the last drag sample was (pass-3 review blocker: it dropped on the strip from the last sample, so a release back on the grid lost the block's time); fails_when=the release is judged by anything but its own location; why_new=the cancelled release had no rule of its own; seam=LiftPointer; no_claim=that the Mac cancels before it releases
    @Test func aCancelledLiftLandsWhereItIsReleased() {
        // Lifted 10 pt below the visible top at offset 400; the strip slid in.
        var pointer = LiftPointer(id: 1, contentY: 410, offset: 400, visibleHeight: 600)
        pointer.topHeld(52)
        // Down into the grid, then up onto the strip.
        pointer.move(to: 752, offset: 452, visibleHeight: 548)
        pointer.move(to: 426, offset: 452, visibleHeight: 548)
        #expect(pointer.release(began: 410, at: 426, offset: 452, visibleHeight: 548, stripReach: 16) == .anytime)
        // Released back on the grid, 190 pt below where the lift began.
        #expect(pointer.release(began: 410, at: 600, offset: 452, visibleHeight: 548, stripReach: 16) == .moved(by: 190))
    }

    // Value: protects=a later drag of the same block whose lift never began (another block was being moved by keyboard) isn't landed by the last lift's pointer, kept past its end (pass-3 review note: a stale strip state sent such a block to Anytime); fails_when=a pointer answers for a drag that began somewhere else; why_new=the view keeps the pointer past the lift's end; seam=LiftPointer; no_claim=what the view does with no pointer
    @Test func anEarlierLiftsPointerDoesNotLandALaterDrag() {
        var pointer = LiftPointer(id: 1, contentY: 410, offset: 400, visibleHeight: 600)
        pointer.topHeld(52)
        pointer.move(to: 752, offset: 452, visibleHeight: 548)
        pointer.move(to: 426, offset: 452, visibleHeight: 548)
        // A later drag began at 500 and is released over the strip.
        #expect(pointer.release(began: 500, at: 426, offset: 452, visibleHeight: 548, stripReach: 16) == nil)
    }
}
