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

    /// A rect taller than the view is cut at both edges.
    @Test func aRectTallerThanTheViewAnchorsOnTheVisiblePart() {
        let grid = CGRect(x: 60, y: 0, width: 300, height: 2000)
        #expect(
            TimelinePromptAnchor.inView(grid, visibleTop: 500, visibleHeight: 600)
                == CGRect(x: 60, y: 500, width: 300, height: 600)
        )
    }

    /// With no slot to point at, the popover points down at the block
    /// column's visible bottom edge: it sits inside the visible grid, below
    /// the Anytime strip, with its arrow over the column, not the hours.
    @Test func noSlotAnchorsOnTheBlockColumnsVisibleBottomEdge() {
        let column = CGRect(x: 60, y: 0, width: 300, height: 2000)
        #expect(
            TimelinePromptAnchor.withoutSlot(column: column, visibleTop: 500, visibleHeight: 600)
                == CGRect(x: 60, y: 1099, width: 300, height: 1)
        )
    }

    /// A grid shorter than the view: the column's own bottom edge.
    @Test func noSlotOnAShortGridAnchorsOnTheColumnsBottom() {
        let column = CGRect(x: 60, y: 0, width: 300, height: 400)
        #expect(
            TimelinePromptAnchor.withoutSlot(column: column, visibleTop: 0, visibleHeight: 600)
                == CGRect(x: 60, y: 399, width: 300, height: 1)
        )
    }

    /// Before the scroll view is measured there's no view to clamp to.
    @Test func anUnmeasuredViewLeavesTheSlot() {
        #expect(TimelinePromptAnchor.inView(Self.slot, visibleTop: 0, visibleHeight: 0) == Self.slot)
    }
}
