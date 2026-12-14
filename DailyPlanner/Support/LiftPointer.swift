import CoreGraphics

/// A lifted timeline block's pointer since its lift began, in the timeline's
/// scroll view: the travel its drop takes and whether it's over the Anytime
/// strip. The view keeps it past the lift's end, so the Mac's release can
/// rebuild a drop its cancel cleared first with the numbers the preview used.
///
/// y is scroll-content y; `offset` is the visible top's.
nonisolated struct LiftPointer<ID: Hashable>: Equatable {
    let id: ID
    /// Where the pointer was when the lift began.
    let startY: CGFloat
    /// The pointer from the visible top, and its edge zones.
    private(set) var edge: EdgeAutoScroll
    /// How far the visible top had moved down since the lift began when the
    /// pointer last heard (`ScrollOffset.held`).
    private var held: CGFloat = 0
    /// The lowest the pointer has been on screen since the lift began, from
    /// the visible top then (`LiftToAnytime`).
    private var lowestY: CGFloat
    /// The visible top's offset and the visible height when the pointer last
    /// heard, as the preview had them: a release its cancel came before
    /// lands by these, not by the view's, which the cancel can have moved.
    private var offset: CGFloat
    private var visibleHeight: CGFloat

    init(id: ID, contentY: CGFloat, offset: CGFloat, visibleHeight: CGFloat) {
        self.id = id
        startY = contentY
        lowestY = contentY - offset
        edge = EdgeAutoScroll(pointerY: contentY - offset, visibleHeight: visibleHeight)
        self.offset = offset
        self.visibleHeight = visibleHeight
    }

    /// The visible top has moved `held` points down since the lift began, all
    /// told, over content held in place (the strip sliding in): a still
    /// pointer neither scrolls nor moves the block (`EdgeAutoScroll.topMoved(by:)`).
    mutating func topHeld(_ held: CGFloat) {
        let distance = held - self.held
        guard distance != 0 else { return }
        self.held = held
        edge.topMoved(by: distance)
    }

    mutating func move(to contentY: CGFloat, offset: CGFloat, visibleHeight: CGFloat) {
        edge.move(to: contentY - offset, visibleHeight: visibleHeight)
        lowestY = max(lowestY, contentY - offset + held)
        self.offset = offset
        self.visibleHeight = visibleHeight
    }

    /// Edge auto-scroll moved the visible top to `offset` under the still pointer.
    mutating func scrolled(to offset: CGFloat) {
        self.offset = offset
    }

    /// The travel since the lift began for a pointer at `contentY`, held
    /// inside the visible area as auto-scroll holds it.
    func travel(to contentY: CGFloat, offset: CGFloat, visibleHeight: CGFloat) -> CGFloat {
        var edge = edge
        edge.move(to: contentY - offset, visibleHeight: visibleHeight)
        return edge.travel(from: startY, offset: offset)
    }

    /// Whether a pointer at `contentY` is over the strip above the timeline
    /// (`LiftToAnytime`).
    func isOverStrip(at contentY: CGFloat, offset: CGFloat, reach: CGFloat) -> Bool {
        let pointerY = contentY - offset
        return LiftToAnytime.isOverStrip(
            pointerY: pointerY, lowestY: max(lowestY, pointerY + held), held: held, reach: reach
        )
    }

    /// Where a release lands: on the strip, or moved through the content.
    enum Release: Equatable {
        case anytime
        case moved(by: CGFloat)
    }

    /// Where a drag released at `contentY` lands once its lift was cancelled
    /// first (the Mac's release can find it so): by the release's own
    /// location, like a release that still finds its lift, in the frame the
    /// pointer last heard (the cancel hides an empty strip, and the grid
    /// scrolls back). On the strip when it takes the drag (`stripReach`, nil
    /// when it doesn't) and the pointer is over it; else moved by the travel.
    /// Nil for a drag that began anywhere but `startY`: this pointer is an
    /// earlier lift's.
    func release(began startY: CGFloat, at contentY: CGFloat, stripReach: CGFloat?) -> Release? {
        guard startY == self.startY else { return nil }
        if let stripReach, isOverStrip(at: contentY, offset: offset, reach: stripReach) { return .anytime }
        return .moved(by: travel(to: contentY, offset: offset, visibleHeight: visibleHeight))
    }
}
