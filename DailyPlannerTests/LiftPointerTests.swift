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
        #expect(pointer.release(began: 410, at: 426, stripReach: 16) == .anytime)
        // Released back on the grid, 190 pt below where the lift began.
        #expect(pointer.release(began: 410, at: 600, stripReach: 16) == .moved(by: 190))
        // Extended — Value: protects=a release over the strip when the strip doesn't take the drag (a resize, or no strip) moves the block instead, held at the visible top; fails_when=the nil stripReach guard is dropped or inverted, or the held travel is wrong; why_new=only the strip-taking case was checked; seam=none; no_claim=which drags the view lets the strip take
        // Held at the visible top (0), plus the offset 452, less the start 410.
        #expect(pointer.release(began: 410, at: 426, stripReach: nil) == .moved(by: 42))
    }

    // Value: protects=a Mac release that finds its lift cancelled first lands where its preview showed, even once the cancel hid the empty strip and the grid scrolled back, or the strip slid in after the last sample (run-2 review blockers: the release read the view's scroll offset then, so a release over the strip moved the block, and a release just below where it began went to Anytime); fails_when=the release reads any frame but the one the pointer last heard; why_new=the release took the view's offset and height as it found them; seam=LiftPointer; no_claim=that the view feeds the pointer every sample and auto-scroll frame
    @Test func aCancelledReleaseUsesTheFrameItsPreviewLastHad() {
        // Lifted 22 pt below the visible top at offset 400, moved 3 pt down.
        var pointer = LiftPointer(id: 1, contentY: 422, offset: 400, visibleHeight: 600)
        pointer.move(to: 425, offset: 400, visibleHeight: 600)
        // The strip then slid in, pushing the offset to 452, with no sample
        // since: the release lands where the preview showed, 3 pt down.
        #expect(pointer.release(began: 422, at: 425, stripReach: 16) == .moved(by: 3))
    }

    // Value: protects=a Mac release that finds its lift cancelled first after edge auto-scroll carried the grid under a still pointer lands where the preview showed, not short by the scrolled distance; fails_when=an auto-scroll frame's offset isn't kept for the release; why_new=only drag samples fed the pointer's frame; seam=LiftPointer; no_claim=that the view reports every frame
    @Test func aCancelledReleaseAfterAutoScrollCountsTheScroll() {
        // Lifted at 500, moved to 580 below the visible top at offset 400.
        var pointer = LiftPointer(id: 1, contentY: 500, offset: 400, visibleHeight: 600)
        pointer.move(to: 980, offset: 400, visibleHeight: 600)
        // Auto-scroll carried the grid 200 pt under the still pointer.
        pointer.scrolled(to: 600)
        // 580 below the top at 600 is content 1180: 680 below the start.
        #expect(pointer.release(began: 500, at: 1180, stripReach: nil) == .moved(by: 680))
    }

    // Value: protects=a Mac release that finds its lift cancelled first, after the strip slid in and edge auto-scroll then carried the grid, lands where the preview showed, not lower by the strip's height (run-2 pass-2 review blocker: the release clamped the pointer to the visible height from before the strip, so it saved a later time than the preview); fails_when=the release clamps by any height but the one the preview last used; why_new=no frame test had the strip slide in before an auto-scroll frame; seam=LiftPointer; no_claim=that the view reports every frame
    @Test func aCancelledReleaseAfterTheStripSlidInClampsToTheShorterView() {
        // Lifted at 500, dragged past the bottom of a 600 pt view at offset 400.
        var pointer = LiftPointer(id: 1, contentY: 500, offset: 400, visibleHeight: 600)
        pointer.move(to: 1020, offset: 400, visibleHeight: 600)
        // The strip slid in, 52 pt off the view's top, then auto-scroll
        // carried the grid to 600. The preview holds the pointer at the new
        // bottom, 548 below the top: 648 below the start.
        pointer.topHeld(52)
        pointer.scrolled(to: 600)
        #expect(pointer.release(began: 500, at: 1168, stripReach: nil) == .moved(by: 648))
    }

    // Value: protects=a Mac release that finds its lift cancelled first, over a strip that slid in after the last sample, goes to Anytime as a release that still found its lift would (run-2 pass-2 review: the pointer moved its held top but not the offset it keeps, so it read the release a strip's height lower than it was); fails_when=hearing the held top doesn't move the kept offset with the grid; why_new=every frame test had a sample or auto-scroll frame after the strip slid in; seam=LiftPointer; no_claim=that the view reports every frame
    @Test func aCancelledReleaseOverAStripThatSlidInUnderAStillPointerGoesToAnytime() {
        // Lifted at 500, 100 below the visible top at offset 400, moved up to
        // 10 below it.
        var pointer = LiftPointer(id: 1, contentY: 500, offset: 400, visibleHeight: 600)
        pointer.move(to: 410, offset: 400, visibleHeight: 600)
        // The strip slid in, 52 pt off the view's top, and the grid scrolled
        // with it to 452: the still pointer is 42 above the new top, over the
        // strip, and released there.
        pointer.topHeld(52)
        #expect(pointer.release(began: 500, at: 410, stripReach: 16) == .anytime)
    }

    // Value: protects=a later drag of the same block whose lift never began (another block was being moved by keyboard) isn't landed by the last lift's pointer, kept past its end (pass-3 review note: a stale strip state sent such a block to Anytime); fails_when=a pointer answers for a drag that began somewhere else; why_new=the view keeps the pointer past the lift's end; seam=LiftPointer; no_claim=what the view does with no pointer
    @Test func anEarlierLiftsPointerDoesNotLandALaterDrag() {
        var pointer = LiftPointer(id: 1, contentY: 410, offset: 400, visibleHeight: 600)
        pointer.topHeld(52)
        pointer.move(to: 752, offset: 452, visibleHeight: 548)
        pointer.move(to: 426, offset: 452, visibleHeight: 548)
        // A later drag began at 500 and is released over the strip.
        #expect(pointer.release(began: 500, at: 426, stripReach: 16) == nil)
    }
}
