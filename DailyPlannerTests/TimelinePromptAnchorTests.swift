import CoreGraphics
import Testing

@Suite("Estimate popover anchor")
struct TimelinePromptAnchorTests {
    /// A slot 400 to 440 pt down the grid, full width.
    static let slot = CGRect(x: 60, y: 400, width: 300, height: 40)

    @Test func aVisibleSlotIsItsOwnAnchor() {
        #expect(TimelinePromptAnchor.inView(Self.slot, visibleTop: 100, visibleHeight: 600) == Self.slot)
    }

    @Test func aSlotCutByAnEdgeAnchorsOnItsVisiblePart() {
        #expect(
            TimelinePromptAnchor.inView(Self.slot, visibleTop: 420, visibleHeight: 600)
                == CGRect(x: 60, y: 420, width: 300, height: 20)
        )
        #expect(
            TimelinePromptAnchor.inView(Self.slot, visibleTop: 0, visibleHeight: 410)
                == CGRect(x: 60, y: 400, width: 300, height: 10)
        )
    }

    /// The popover can't present at a rect out of view, which left the drop
    /// waiting with nothing to dismiss: it points from the nearest edge.
    @Test func aSlotAboveTheViewAnchorsOnTheTopEdge() {
        #expect(
            TimelinePromptAnchor.inView(Self.slot, visibleTop: 800, visibleHeight: 600)
                == CGRect(x: 60, y: 800, width: 300, height: 1)
        )
    }

    @Test func aSlotBelowTheViewAnchorsOnTheBottomEdge() {
        #expect(
            TimelinePromptAnchor.inView(Self.slot, visibleTop: 0, visibleHeight: 300)
                == CGRect(x: 60, y: 299, width: 300, height: 1)
        )
    }

    /// The whole grid, the anchor when there's no slot, is taller than the
    /// view: it's cut to the visible part, so the popover points into view.
    @Test func aRectTallerThanTheViewAnchorsOnTheVisiblePart() {
        let grid = CGRect(x: 60, y: 0, width: 300, height: 2000)
        #expect(
            TimelinePromptAnchor.inView(grid, visibleTop: 500, visibleHeight: 600)
                == CGRect(x: 60, y: 500, width: 300, height: 600)
        )
    }

    /// Before the scroll view is measured there's no view to clamp to.
    @Test func anUnmeasuredViewLeavesTheSlot() {
        #expect(TimelinePromptAnchor.inView(Self.slot, visibleTop: 0, visibleHeight: 0) == Self.slot)
    }
}
