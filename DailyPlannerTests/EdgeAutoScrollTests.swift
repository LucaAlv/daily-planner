import Foundation
import Testing

/// A 600 pt visible area, tall enough for full 44 pt zones.
private let height: CGFloat = 600

struct EdgeAutoScrollTests {
    typealias Scroll = EdgeAutoScroll

    /// A drag that began mid-screen, so both zones are at full depth, then
    /// moved to `y`.
    func dragged(to y: CGFloat, height: CGFloat = height) -> Scroll {
        var scroll = Scroll(pointerY: height / 2, visibleHeight: height)
        scroll.move(to: y, visibleHeight: height)
        return scroll
    }

    @Test func outsideBothZonesDoesNotScroll() {
        #expect(dragged(to: 300).velocity == 0)
        #expect(dragged(to: Scroll.zoneDepth).velocity == 0)
        #expect(dragged(to: height - Scroll.zoneDepth).velocity == 0)
    }

    @Test func topZoneScrollsUpAndBottomZoneDown() {
        #expect(dragged(to: 20).velocity < 0)
        #expect(dragged(to: height - 20).velocity > 0)
    }

    @Test func fasterTheCloserToTheEdge() {
        let speeds = [40, 30, 20, 10, 0].map { abs(dragged(to: CGFloat($0)).velocity) }
        #expect(speeds == speeds.sorted())
        #expect(Set(speeds).count == speeds.count)
        let bottom = [40, 30, 20, 10, 0].map { dragged(to: height - CGFloat($0)).velocity }
        #expect(bottom == speeds)
    }

    @Test func fullSpeedAtTheEdgeAndPastIt() {
        #expect(dragged(to: 0).velocity == -Scroll.maxSpeed)
        #expect(dragged(to: -80).velocity == -Scroll.maxSpeed)
        #expect(dragged(to: height).velocity == Scroll.maxSpeed)
        #expect(dragged(to: height + 80).velocity == Scroll.maxSpeed)
    }

    @Test func speedRampsQuadraticallyFromTheBoundary() {
        let halfway = dragged(to: Scroll.zoneDepth / 2).velocity
        #expect(abs(halfway + Scroll.maxSpeed / 4) < 0.001)
    }

    @Test func zonesShrinkToAThirdOfAShortArea() {
        let scroll = dragged(to: 30, height: 90)
        #expect(scroll.zone == 30)
        #expect(scroll.velocity == 0)
        #expect(dragged(to: 15, height: 90).velocity < 0)
        #expect(dragged(to: 45, height: 90).velocity == 0)
    }

    @Test func noVisibleAreaNeverScrolls() {
        #expect(Scroll(pointerY: 0, visibleHeight: 0).velocity == 0)
        #expect(Scroll(pointerY: -10, visibleHeight: 0).velocity == 0)
    }

    @Test func aDragStartingInAZoneWaitsForTheEdge() {
        var scroll = Scroll(pointerY: height - 10, visibleHeight: height)
        #expect(scroll.velocity == 0)
        // Away from the edge: still nothing.
        scroll.move(to: height - 20, visibleHeight: height)
        #expect(scroll.velocity == 0)
        // Back toward it: scrolls from 0, with no jump.
        scroll.move(to: height - 19, visibleHeight: height)
        let slow = scroll.velocity
        #expect(slow > 0 && slow < 1)
        scroll.move(to: height - 10, visibleHeight: height)
        #expect(scroll.velocity < dragged(to: height - 10).velocity)
    }

    @Test func aStartedZoneWidensToFullDepth() {
        var scroll = Scroll(pointerY: 10, visibleHeight: height)
        scroll.move(to: 200, visibleHeight: height)
        scroll.move(to: 10, visibleHeight: height)
        #expect(scroll.velocity == dragged(to: 10).velocity)
    }

    @Test func scrollsBySpeedTimesElapsed() {
        let scroll = dragged(to: height)
        #expect(scroll.offset(after: 0.05, from: 100, maxOffset: 1000) == 100 + Scroll.maxSpeed * 0.05)
        let up = dragged(to: 0)
        #expect(up.offset(after: 0.05, from: 100, maxOffset: 1000) == 100 - Scroll.maxSpeed * 0.05)
    }

    @Test func stopsAtTheContentsEnds() {
        #expect(dragged(to: 0).offset(after: 0.1, from: 20, maxOffset: 1000) == 0)
        #expect(dragged(to: height).offset(after: 0.1, from: 990, maxOffset: 1000) == 1000)
        #expect(!dragged(to: 0).canScroll(from: 0, maxOffset: 1000))
        #expect(!dragged(to: height).canScroll(from: 1000, maxOffset: 1000))
        #expect(dragged(to: 0).canScroll(from: 1, maxOffset: 1000))
        #expect(dragged(to: height).canScroll(from: 999, maxOffset: 1000))
    }

    @Test func contentShorterThanTheViewNeverScrolls() {
        #expect(!dragged(to: height).canScroll(from: 0, maxOffset: 0))
        #expect(dragged(to: height).offset(after: 0.1, from: 0, maxOffset: -50) == 0)
    }

    @Test func outsideTheZonesCanNotScroll() {
        #expect(!dragged(to: 300).canScroll(from: 500, maxOffset: 1000))
        #expect(dragged(to: 300).offset(after: 0.1, from: 500, maxOffset: 1000) == 500)
    }

    @Test func pixelRoundedEndsCountAsTheEnd() {
        #expect(!dragged(to: 0).canScroll(from: 0.3, maxOffset: 1000))
        #expect(!dragged(to: height).canScroll(from: 999.7, maxOffset: 1000))
    }

    // MARK: Following the pointer

    @Test func thePointerIsHeldInsideTheVisibleArea() {
        #expect(dragged(to: 300).heldPointerY == 300)
        #expect(dragged(to: -80).heldPointerY == 0)
        #expect(dragged(to: height + 80).heldPointerY == height)
    }

    @Test func travelAddsTheScrollUnderAStillPointer() {
        // Began at content y 400 with the view's top at 100: visible y 300.
        let scroll = Scroll(pointerY: 300, visibleHeight: height)
        #expect(scroll.travel(from: 400, offset: 100) == 0)
        #expect(scroll.travel(from: 400, offset: 250) == 150)
        #expect(scroll.travel(from: 400, offset: 0) == -100)
    }

    // Value: protects=a block lifted near the top stays put when the empty Anytime strip slides in above the grid; fails_when=the strip's height reads as the pointer moving onto it, so the block jumps later and the grid scrolls earlier at speed; why_new=review blocker (four readers); seam=EdgeAutoScroll; no_claim=the strip's slide-in itself
    @Test func aTopThatMovesUnderAStillPointerNeitherScrollsNorMovesTheDrag() {
        // Began at content y 422 with the view's top at 400: visible y 22.
        var scroll = Scroll(pointerY: 22, visibleHeight: height)
        // The strip slid in: the top moved 52 down the screen, and the
        // content held still under it, so the top is now at content y 452.
        scroll.topMoved(by: 52)
        #expect(scroll.pointerY == -30)
        #expect(scroll.velocity == 0)
        #expect(scroll.travel(from: 422, offset: 452) == 0)
        // Toward the top, it scrolls again, from a standstill.
        scroll.move(to: -31, visibleHeight: height - 52)
        #expect(scroll.velocity < 0 && scroll.velocity > -1)
    }

    // Value: protects=after the strip slides in, a drag that moves back down into the grid is held inside the visible area again, so the block stays in view; fails_when=the pointer stays free past the new top for the rest of the drag, hiding the block under the strip; why_new=review blocker fix; seam=EdgeAutoScroll; no_claim=where the strip's drop starts (LiftToAnytime)
    @Test func aDragTheTopMovedPastIsHeldInsideTheViewOnceItMovesDown() {
        var scroll = Scroll(pointerY: 22, visibleHeight: height)
        scroll.topMoved(by: 52)
        // Down, still above the new top: follows the pointer.
        scroll.move(to: -10, visibleHeight: height - 52)
        #expect(scroll.travel(from: 422, offset: 452) == 20)
        // Into the grid, then back up past its top: held at the top.
        scroll.move(to: 40, visibleHeight: height - 52)
        #expect(scroll.travel(from: 422, offset: 452) == 70)
        scroll.move(to: -30, visibleHeight: height - 52)
        #expect(scroll.travel(from: 422, offset: 452) == 30)
    }

    @Test func aPointerPastAnEdgeTravelsAsIfAtTheEdge() {
        let past = dragged(to: -50)
        let atEdge = dragged(to: 0)
        #expect(past.travel(from: 400, offset: 100) == atEdge.travel(from: 400, offset: 100))
        #expect(past.travel(from: 400, offset: 100) == -300)
        let below = dragged(to: height + 50)
        #expect(below.travel(from: 400, offset: 100) == height + 100 - 400)
    }

    @Test(arguments: [(150.0, 100.0), (60.0, 100.0), (900.0, 100.0), (300.0, 0.0)])
    func anEventsTravelMatchesTheTrackedPointer(y: Double, offset: Double) {
        var scroll = Scroll(pointerY: 300, visibleHeight: height)
        scroll.move(to: CGFloat(y - offset), visibleHeight: height)
        let tracked = scroll.travel(from: 400, offset: CGFloat(offset))
        let event = Scroll.travel(from: 400, to: CGFloat(y), offset: CGFloat(offset), visibleHeight: height)
        #expect(tracked == event)
    }

    // MARK: A drag that can't follow

    @Test func aStuckDragScrollsUpOnlyUntilItClearsTheZone() {
        let up = dragged(to: 10)
        #expect(up.canScroll(from: 500, maxOffset: 1000, stuck: 520...535))
        #expect(!up.canScroll(from: 500, maxOffset: 1000, stuck: 550...565))
        // Above the view, it comes back into sight first.
        #expect(up.canScroll(from: 500, maxOffset: 1000, stuck: 300...360))
    }

    @Test func aStuckDragScrollsDownOnlyUntilItClearsTheZone() {
        let down = dragged(to: height - 10)
        #expect(down.canScroll(from: 100, maxOffset: 1000, stuck: 600...680))
        #expect(!down.canScroll(from: 100, maxOffset: 1000, stuck: 600...640))
        // Below the view, it comes back into sight first.
        #expect(down.canScroll(from: 100, maxOffset: 1000, stuck: 900...960))
    }

    @Test func aStuckDragStillStopsAtTheContentsEnds() {
        #expect(!dragged(to: 0).canScroll(from: 0, maxOffset: 1000, stuck: -100...0))
        #expect(!dragged(to: height).canScroll(from: 1000, maxOffset: 1000, stuck: 2000...2100))
    }

    // MARK: A backlog drag

    /// A backlog drag first seen at visible y `y`, with the view's top at
    /// `offset`, given as the drop reports it: in content y.
    func backlog(at y: CGFloat, offset: CGFloat = 300) -> Scroll {
        Scroll.backlogDrag(atContentY: offset + y, offset: offset, visibleHeight: height)
    }

    @Test func aBacklogDragScrollsUpFromItsFirstSample() {
        // It came from outside the timeline, so no waiting for the edge, as
        // a block lifted there would.
        #expect(backlog(at: 10).velocity == dragged(to: 10).velocity)
        #expect(backlog(at: 10).velocity < 0)
        #expect(backlog(at: 300).velocity == 0)
    }

    /// The Mac's own drag and drop scrolls there, so doing it too would
    /// scroll twice.
    @Test(arguments: [580.0, 600.0, 680.0])
    func aBacklogDragNeverScrollsDown(y: Double) {
        let drag = backlog(at: CGFloat(y))
        #expect(drag.velocity == 0)
        #expect(!drag.canScroll(from: 300, maxOffset: 1000))
        #expect(drag.offset(after: 0.1, from: 300, maxOffset: 1000) == 300)
    }

    @Test func aBacklogDragsZoneFollowsTheVisibleArea() {
        // The same content y: in the top zone, or far below it.
        #expect(Scroll.backlogDrag(atContentY: 310, offset: 300, visibleHeight: height).velocity < 0)
        #expect(Scroll.backlogDrag(atContentY: 310, offset: 0, visibleHeight: height).velocity == 0)
    }

    @Test func aBacklogDragStopsAtTheTopOfTheContent() {
        let drag = backlog(at: 10, offset: 0)
        #expect(!drag.canScroll(from: 0, maxOffset: 1000))
        #expect(drag.offset(after: 0.1, from: 0, maxOffset: 1000) == 0)
    }

    @Test func aStillBacklogDragMovesThroughTheContentAsTheViewScrolls() {
        let drag = backlog(at: 10, offset: 300)
        #expect(drag.contentY(atOffset: 300) == 310)
        #expect(drag.contentY(atOffset: 240) == 250)
        // Not held inside the visible area, unlike a block's travel: a
        // release above it would land there.
        #expect(backlog(at: -8, offset: 300).contentY(atOffset: 240) == 232)
    }

    /// SwiftUI sends one more drop update after a drop, while the task is
    /// still set as dragged.
    @Test func anUpdateAfterTheDropDoesNotStartItScrollingAgain() {
        var drag = BacklogDragScroll()
        drag.move(toContentY: 310, offset: 300, visibleHeight: height)
        #expect(drag.edge == backlog(at: 10))
        drag.drop()
        drag.move(toContentY: 310, offset: 300, visibleHeight: height)
        #expect(drag.edge == nil)
        // The next drag to enter scrolls as usual.
        drag.enter()
        drag.move(toContentY: 310, offset: 300, visibleHeight: height)
        #expect(drag.edge == backlog(at: 10))
    }

    @Test func aDragThatLeftScrollsAgainOnItsNextUpdate() {
        var drag = BacklogDragScroll()
        drag.move(toContentY: 310, offset: 300, visibleHeight: height)
        // It left, or an update was refused.
        drag.leave()
        #expect(drag.edge == nil)
        drag.move(toContentY: 310, offset: 300, visibleHeight: height)
        #expect(drag.edge == backlog(at: 10))
    }

    /// A drag cancelled over the grid may never say it left.
    @Test func aNewDragStartsWithoutTheLastOnesPointer() {
        var drag = BacklogDragScroll()
        drag.move(toContentY: 310, offset: 300, visibleHeight: height)
        drag.enter()
        #expect(drag.edge == nil)
    }

    // MARK: Frames

    @Test func framesBuildOnTheRequestedOffset() {
        #expect(Scroll.frameBase(requested: 100, actual: 103) == 100)
        #expect(Scroll.frameBase(requested: 100, actual: 100 - Scroll.resyncDistance) == 100)
    }

    @Test func framesResyncWhenSomethingElseMovedTheView() {
        // A new start hour moved the view by an hour while auto-scrolling.
        #expect(Scroll.frameBase(requested: 400, actual: 340) == 340)
        #expect(Scroll.frameBase(requested: 400, actual: 460) == 460)
    }

    @Test func aHitchOrBackwardsClockDoesNotThrowTheView() {
        let scroll = dragged(to: height)
        let capped = 100 + Scroll.maxSpeed * CGFloat(Scroll.maxElapsed)
        #expect(scroll.offset(after: 5, from: 100, maxOffset: 10_000) == capped)
        #expect(scroll.offset(after: -1, from: 100, maxOffset: 10_000) == 100)
    }
}
