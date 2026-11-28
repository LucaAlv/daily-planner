import Testing

/// What a timeline aims at when its scroll view's geometry changes: as the
/// layout settles, and when the Evening session card comes or goes.
struct TimelineAimTests {
    func aim(
        heightChanged: Bool = false, contentChanged: Bool = false, landed: Bool = false, isDragging: Bool = false
    ) -> TimelineAim? {
        TimelineAim.afterGeometryChange(
            heightChanged: heightChanged, contentChanged: contentChanged, landed: landed, isDragging: isDragging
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
}
