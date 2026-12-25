import CoreGraphics
import Testing

/// A lifted timeline block's pointer since its lift began. y is scroll-content
/// y; the offset is the visible top's.
@Suite("Lift pointer")
struct LiftPointerTests {
    /// A strip above a 320 pt wide timeline, entered 16 pt above its top.
    let strip = LiftToAnytime(reach: 16, width: 320)

    /// A point at content y `y`, in the middle of that width unless `x` says.
    func at(_ y: CGFloat, x: CGFloat = 160) -> CGPoint {
        CGPoint(x: x, y: y)
    }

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
        pointer.hover(x: 160, strip: strip)
        #expect(!pointer.isOverStrip)
        // Down into the grid, then back up onto the middle of the strip.
        pointer.move(to: 752, offset: 452, visibleHeight: 548)
        pointer.hover(x: 160, strip: strip)
        pointer.move(to: 426, offset: 452, visibleHeight: 548)
        pointer.hover(x: 160, strip: strip)
        #expect(pointer.isOverStrip)
    }

    // Value: protects=a Mac release that finds its lift cancelled first lands where the pointer is released, not where the last drag sample was (pass-3 review blocker: it dropped on the strip from the last sample, so a release back on the grid lost the block's time); fails_when=the release is judged by anything but its own location; why_new=the cancelled release had no rule of its own; seam=LiftPointer; no_claim=that the Mac cancels before it releases
    @Test func aCancelledLiftLandsWhereItIsReleased() {
        // Lifted 10 pt below the visible top at offset 400; the strip slid in.
        var pointer = LiftPointer(id: 1, contentY: 410, offset: 400, visibleHeight: 600)
        pointer.topHeld(52)
        // Down into the grid, then up onto the strip.
        pointer.move(to: 752, offset: 452, visibleHeight: 548)
        pointer.move(to: 426, offset: 452, visibleHeight: 548)
        pointer.hover(x: 160, strip: strip)
        #expect(pointer.release(began: 410, at: at(426)) == .anytime)
        // Released back on the grid, 190 pt below where the lift began.
        #expect(pointer.release(began: 410, at: at(600)) == .moved(by: 190))
        // Extended — Value: protects=a release over the strip when the strip doesn't take the drag (a resize, or no strip) moves the block instead, held at the visible top; fails_when=a strip that takes nothing counts as lit, or the held travel is wrong; why_new=only the strip-taking case was checked; seam=none; no_claim=which drags the view lets the strip take
        // Held at the visible top (0), plus the offset 452, less the start 410.
        pointer.hover(x: 160, strip: nil)
        #expect(pointer.release(began: 410, at: at(426)) == .moved(by: 42))
    }

    // Value: protects=a Mac release that finds its lift cancelled first lands where its preview showed, even once the cancel hid the empty strip and the grid scrolled back, or the strip slid in after the last sample (run-2 review blockers: the release read the view's scroll offset then, so a release over the strip moved the block, and a release just below where it began went to Anytime); fails_when=the release reads any frame but the one the pointer last heard; why_new=the release took the view's offset and height as it found them; seam=LiftPointer; no_claim=that the view feeds the pointer every sample and auto-scroll frame
    @Test func aCancelledReleaseUsesTheFrameItsPreviewLastHad() {
        // Lifted 22 pt below the visible top at offset 400, moved 3 pt down.
        var pointer = LiftPointer(id: 1, contentY: 422, offset: 400, visibleHeight: 600)
        pointer.move(to: 425, offset: 400, visibleHeight: 600)
        pointer.hover(x: 160, strip: strip)
        // The strip then slid in, pushing the offset to 452, with no sample
        // since: the release lands where the preview showed, 3 pt down.
        #expect(pointer.release(began: 422, at: at(425)) == .moved(by: 3))
    }

    // Value: protects=a Mac release that finds its lift cancelled first after edge auto-scroll carried the grid under a still pointer lands where the preview showed, not short by the scrolled distance; fails_when=an auto-scroll frame's offset isn't kept for the release; why_new=only drag samples fed the pointer's frame; seam=LiftPointer; no_claim=that the view reports every frame
    @Test func aCancelledReleaseAfterAutoScrollCountsTheScroll() {
        // Lifted at 500, moved to 580 below the visible top at offset 400.
        var pointer = LiftPointer(id: 1, contentY: 500, offset: 400, visibleHeight: 600)
        pointer.move(to: 980, offset: 400, visibleHeight: 600)
        // Auto-scroll carried the grid 200 pt under the still pointer.
        pointer.scrolled(to: 600)
        // 580 below the top at 600 is content 1180: 680 below the start.
        #expect(pointer.release(began: 500, at: at(1180)) == .moved(by: 680))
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
        #expect(pointer.release(began: 500, at: at(1168)) == .moved(by: 648))
    }

    // Value: protects=a Mac release that finds its lift cancelled first, over a strip that slid in after the last sample, goes to Anytime as a release that still found its lift would (run-2 pass-2 review: the pointer moved its held top but not the offset it keeps, so it read the release a strip's height lower than it was); fails_when=hearing the held top doesn't move the kept offset with the grid; why_new=every frame test had a sample or auto-scroll frame after the strip slid in; seam=LiftPointer; no_claim=that the view reports every frame
    @Test func aCancelledReleaseOverAStripThatSlidInUnderAStillPointerGoesToAnytime() {
        // Lifted at 500, 100 below the visible top at offset 400, moved up to
        // 10 below it.
        var pointer = LiftPointer(id: 1, contentY: 500, offset: 400, visibleHeight: 600)
        pointer.move(to: 410, offset: 400, visibleHeight: 600)
        pointer.hover(x: 160, strip: strip)
        // The strip slid in, 52 pt off the view's top, and the grid scrolled
        // with it to 452: the still pointer is 42 above the new top, over the
        // strip, which lights without another sample, and released there.
        pointer.topHeld(52)
        #expect(pointer.isOverStrip)
        #expect(pointer.release(began: 500, at: at(410)) == .anytime)
    }

    // Value: protects=a later drag of the same block whose lift never began (another block was being moved by keyboard) isn't landed by the last lift's pointer, kept past its end (pass-3 review note: a stale strip state sent such a block to Anytime); fails_when=a pointer answers for a drag that began somewhere else; why_new=the view keeps the pointer past the lift's end; seam=LiftPointer; no_claim=what the view does with no pointer
    @Test func anEarlierLiftsPointerDoesNotLandALaterDrag() {
        var pointer = LiftPointer(id: 1, contentY: 410, offset: 400, visibleHeight: 600)
        pointer.topHeld(52)
        pointer.move(to: 752, offset: 452, visibleHeight: 548)
        pointer.move(to: 426, offset: 452, visibleHeight: 548)
        pointer.hover(x: 160, strip: strip)
        // A later drag began at 500 and is released over the strip.
        #expect(pointer.release(began: 500, at: at(426)) == nil)
    }

    /// Lifted 100 pt below the visible top at offset 400, over a 600 pt view.
    func lifted() -> LiftPointer<Int> {
        LiftPointer(id: 1, contentY: 500, offset: 400, visibleHeight: 600)
    }

    /// Moves the pointer to `y` from the visible top, with a strip that takes
    /// its block unless `takes` is off.
    func move(_ pointer: inout LiftPointer<Int>, to y: CGFloat, x: CGFloat = 160, takes: Bool = true) {
        pointer.move(to: 400 + y, offset: 400, visibleHeight: 600)
        pointer.hover(x: x, strip: takes ? strip : nil)
    }

    // Value: protects=a block held at the strip's edge lights the strip once and keeps it lit while the finger wobbles there, and leaving and coming back takes a real move each way (#214); fails_when=the pointer forgets it was over between samples, or remembers it past leaving; why_new=the rule takes whether it was over as given; seam=LiftPointer; no_claim=the strip's own look
    @Test func aPointerRestingAtTheEdgeStaysOverTheStrip() {
        var pointer = lifted()
        let lit = [-15, -17, -15, -2, 5, 8, 9, 5, -15, -17].map { (y: CGFloat) in
            move(&pointer, to: y)
            return pointer.isOverStrip
        }
        #expect(lit == [false, true, true, true, true, true, false, false, false, true])
        // A strip that stops taking the block lets go of it where it is.
        move(&pointer, to: -17, takes: false)
        #expect(!pointer.isOverStrip)
    }

    // Value: protects=the grid stands still while the strip is lit, also in the band just inside the timeline where the strip stays lit and the top zone would scroll at near full speed (#214, plan E10); fails_when=being over the strip doesn't pause auto-scroll, or leaving doesn't resume it; why_new=the band inside the timeline didn't count as over the strip before; seam=LiftPointer; no_claim=that the view stops its clock
    @Test func autoScrollPausesWhileTheStripIsLit() {
        var pointer = lifted()
        move(&pointer, to: 5)
        #expect(pointer.edge.canScroll(from: 400, maxOffset: 840))
        move(&pointer, to: -17)
        #expect(!pointer.edge.canScroll(from: 400, maxOffset: 840))
        move(&pointer, to: 5)
        #expect(!pointer.edge.canScroll(from: 400, maxOffset: 840))
        move(&pointer, to: 9)
        #expect(pointer.edge.canScroll(from: 400, maxOffset: 840))
    }

    // Value: protects=a block drops on the strip exactly when the strip is lit as the finger lifts, whether the release still finds its lift or the Mac's cancel came first (#214): in the band just inside the timeline too, and never on a strip that wasn't lit; fails_when=a release is judged by the line entering takes, or by its place alone; why_new=leaving takes more than entering, so the release's place no longer says which; seam=LiftPointer; no_claim=that the view lights the strip from the same pointer
    @Test func aReleaseDropsOnTheStripOnlyWhileItIsLit() {
        var pointer = lifted()
        // Lit, and released where it stays lit though it wouldn't enter.
        move(&pointer, to: -17)
        move(&pointer, to: 5)
        #expect(pointer.dropsOnStrip(at: at(405), offset: 400))
        #expect(pointer.release(began: 500, at: at(405)) == .anytime)
        // Lit, but let go 60 pt inside the timeline.
        #expect(!pointer.dropsOnStrip(at: at(460), offset: 400))
        #expect(pointer.release(began: 500, at: at(460)) == .moved(by: -40))
        // Not lit: short of the reach, and a release past it no sample saw.
        move(&pointer, to: 9)
        move(&pointer, to: -15)
        #expect(!pointer.dropsOnStrip(at: at(385), offset: 400))
        #expect(!pointer.dropsOnStrip(at: at(380), offset: 400))
        #expect(pointer.release(began: 500, at: at(380)) == .moved(by: -100))
    }

    // Value: protects=a lifted block carried off sideways from the lit strip, over the backlog pane, lets go of it and moves on the timeline when released there, scrolling earlier again meanwhile (#213); fails_when=the pointer's x is dropped, by a sample or by the release; why_new=the pointer kept no x; seam=LiftPointer; no_claim=that the view passes its own width
    @Test func aPointerThatLeavesSidewaysLetsGoOfTheStrip() {
        var pointer = lifted()
        move(&pointer, to: -17)
        #expect(pointer.isOverStrip)
        // Let go beside the timeline before any sample said so.
        #expect(!pointer.dropsOnStrip(at: at(383, x: 330), offset: 400))
        #expect(pointer.release(began: 500, at: at(383, x: 330)) == .moved(by: -100))
        move(&pointer, to: -17, x: 330)
        #expect(!pointer.isOverStrip)
        #expect(pointer.edge.canScroll(from: 400, maxOffset: 840))
        // Back above the timeline, still as high.
        move(&pointer, to: -17)
        #expect(pointer.isOverStrip)
    }

    // Value: protects=a strip that slides in while the still pointer is beside the timeline doesn't light for it (#213); fails_when=the slide-in is judged without the last x; why_new=the slide-in brings no sample of its own; seam=LiftPointer; no_claim=that the view reports the slide-in
    @Test func aStripThatSlidInAboveAPointerBesideTheTimelineStaysDark() {
        var pointer = lifted()
        move(&pointer, to: 10, x: 330)
        pointer.topHeld(52)
        #expect(!pointer.isOverStrip)
    }
}
