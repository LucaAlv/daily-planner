import Testing

/// What a timeline aims at when its scroll view's geometry changes: as the
/// layout settles, and when the Evening session card comes or goes.
struct TimelineAimTests {
    func aim(
        heightChanged: Bool = false, contentChanged: Bool = false, landed: Bool = false, isDragging: Bool = false,
        holdsGrid: Bool = false
    ) -> TimelineAim? {
        TimelineAim.afterGeometryChange(
            heightChanged: heightChanged, contentChanged: contentChanged, landed: landed, isDragging: isDragging,
            holdsGrid: holdsGrid
        )
    }

    @Test func aNewHeightAimsAtNow() {
        #expect(aim(heightChanged: true) == .now)
    }

    @Test func aContentChangeAloneDoesNotMoveTheView() {
        #expect(aim(contentChanged: true) == nil)
    }

    @Test func aLandedPageAimsAtItsEdgeOnAnyChange() {
        #expect(aim(heightChanged: true, landed: true) == .landedEdge)
        #expect(aim(contentChanged: true, landed: true) == .landedEdge)
    }

    @Test func noChangeNoAim() {
        #expect(aim(landed: true) == nil)
    }

    /// The card coming at the evening start shortens the page under a lifted
    /// block: the grid stays put, so the block lands where it was let go.
    @Test func aLiftedBlockKeepsTheViewStill() {
        #expect(aim(heightChanged: true, isDragging: true) == nil)
        #expect(aim(heightChanged: true, landed: true, isDragging: true) == nil)
        #expect(aim(contentChanged: true, landed: true, isDragging: true) == nil)
    }

    // Value: protects=the strip a lift showed hiding after the drop leaves the grid where the block was let go; fails_when=a height change while the grid is still held re-aims at now or a landed edge; why_new=only a lift in progress was covered, not the hold's tail after it; seam=none; no_claim=that DayTimeline passes holdsGridInPlace (view wiring)
    /// The lift is over, but the grid is still held while the strip it showed
    /// goes: that change of height moves nothing either, so a page a flow
    /// landed on doesn't jump back to its edge after a drop.
    @Test func aGridStillHeldAfterALiftKeepsTheViewStill() {
        #expect(aim(heightChanged: true, holdsGrid: true) == nil)
        #expect(aim(heightChanged: true, landed: true, holdsGrid: true) == nil)
        #expect(aim(contentChanged: true, landed: true, holdsGrid: true) == nil)
    }
}
