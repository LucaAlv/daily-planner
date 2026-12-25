import CoreGraphics
import Testing

/// When a lifted timeline block's pointer is over the Anytime strip above
/// the timeline. y is in points from the timeline's visible top, negative
/// above it; the lowest point is from the visible top when the lift began.
/// The reach is 16 pt, and the timeline 320 pt wide.
@Suite("Lift to Anytime")
struct LiftToAnytimeTests {
    func isOver(
        _ pointerY: CGFloat, x: CGFloat = 160, lowest lowestY: CGFloat, held: CGFloat = 0, wasOver: Bool = false
    ) -> Bool {
        LiftToAnytime(reach: 16, width: 320).isOverStrip(
            CGPoint(x: x, y: pointerY), lowestY: lowestY, held: held, wasOver: wasOver
        )
    }

    // Value: protects=on Plan, where the strip always shows, a block dragged up past the timeline's top by the reach drops on the strip, and one in the overshoot band above the top doesn't (it scrolls earlier); fails_when=the new travel rule changes a strip that never slid in; why_new=the rule moved out of the view into a testable type; seam=LiftToAnytime; no_claim=the edge auto-scroll
    @Test func aStripThatWasAlwaysThereTakesABlockDraggedPastTheTop() {
        #expect(isOver(-20, lowest: 100))
        #expect(!isOver(-10, lowest: 100))
        #expect(!isOver(-16, lowest: 100))
        // Lifted right at the top and dragged up past the reach.
        #expect(isOver(-17, lowest: 0))
    }

    // Value: protects=the empty strip sliding in above the timeline (52 pt) under a still finger doesn't take the block, and neither does a drag down from there (review blocker); fails_when=the rule reads the pointer's place against the moved top alone; why_new=the Timeline's empty strip appears during a lift; seam=LiftToAnytime; no_claim=whether the view reports the hold's shift
    @Test func aStripThatSlidInUnderTheFingerDoesntTakeIt() {
        // Lifted 20 pt below the top; the strip pushed the top 52 pt down.
        #expect(!isOver(-32, lowest: 20, held: 52))
        // Dragged 20 pt down, still above the new top.
        #expect(!isOver(-12, lowest: 40, held: 52))
        // Moved up, but less than the reach.
        #expect(!isOver(-47, lowest: 20, held: 52))
    }

    // Value: protects=a finger the strip slid under still drops on it after a deliberate move up by the reach; fails_when=a slid-in strip can never be dropped on from there; why_new=see above; seam=LiftToAnytime; no_claim=the strip lighting for it
    @Test func aDeliberateMoveUpOntoTheStripTakesIt() {
        #expect(isOver(-48, lowest: 20, held: 52))
        // Lifted lower down, before the strip slid in, and dragged up onto it.
        #expect(isOver(-20, lowest: 100, held: 52))
    }

    // Value: protects=a block resting at the strip's edge doesn't flicker between the strip and the timeline (#214): once over, it stays until the pointer is more than 8 pt back inside the timeline; fails_when=leaving uses the line entering does, or the 8 pt are lost; why_new=the rule had no memory of being over; seam=LiftToAnytime; no_claim=who remembers it
    @Test func aBlockOverTheStripStaysUntilThePointerIsBackInsideTheTimeline() {
        #expect(isOver(-15, lowest: 100, wasOver: true))
        #expect(isOver(0, lowest: 100, wasOver: true))
        #expect(isOver(8, lowest: 100, wasOver: true))
        #expect(!isOver(9, lowest: 100, wasOver: true))
        // The same band doesn't take a block that wasn't over.
        #expect(!isOver(-15, lowest: 100))
        #expect(!isOver(8, lowest: 100))
    }

    // Value: protects=a pointer that left the timeline sideways, over the backlog pane on iPad or the Mac, is never over the strip, however high it is (#213): it neither lights it nor keeps it lit; fails_when=only the height is checked, or being over already skips the width; why_new=the rule had no x; seam=LiftToAnytime; no_claim=which width the view passes
    @Test func aPointerBesideTheTimelineIsNeverOverTheStrip() {
        #expect(!isOver(-20, x: -1, lowest: 100))
        #expect(!isOver(-20, x: 321, lowest: 100))
        #expect(!isOver(-20, x: 321, lowest: 100, wasOver: true))
        #expect(!isOver(5, x: -1, lowest: 100, wasOver: true))
        // Its own edges count.
        #expect(isOver(-20, x: 0, lowest: 100))
        #expect(isOver(-20, x: 320, lowest: 100))
    }
}
