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
    /// The visible top's offset when the pointer last heard, as the preview
    /// had it, with `edge`'s visible height: a release its cancel came before
    /// lands by these, not by the view's, which the cancel can have moved.
    private var offset: CGFloat
    /// Whether the pointer is over the Anytime strip, so the strip is lit and
    /// a release drops there. As last judged (`hover(stripReach:)`): where the
    /// pointer is doesn't say it alone, since leaving takes more than entering
    /// (`LiftToAnytime`).
    private(set) var isOverStrip = false
    /// The reach it was judged by; nil while no strip takes the block.
    private var stripReach: CGFloat?

    init(id: ID, contentY: CGFloat, offset: CGFloat, visibleHeight: CGFloat) {
        self.id = id
        startY = contentY
        lowestY = contentY - offset
        edge = EdgeAutoScroll(pointerY: contentY - offset, visibleHeight: visibleHeight)
        self.offset = offset
    }

    /// The visible top has moved `held` points down since the lift began, all
    /// told, over content held in place (the strip sliding in): a still
    /// pointer neither scrolls nor moves the block (`EdgeAutoScroll.topMoved(by:)`).
    /// The grid hold scrolls the content by as much, so the offset moves too.
    /// The strip can come to lie under a pointer that had moved up there
    /// before it slid in, which is then over it without another sample.
    mutating func topHeld(_ held: CGFloat) {
        let distance = held - self.held
        guard distance != 0 else { return }
        self.held = held
        edge.topMoved(by: distance)
        offset += distance
        hover(stripReach: stripReach)
    }

    mutating func move(to contentY: CGFloat, offset: CGFloat, visibleHeight: CGFloat) {
        edge.move(to: contentY - offset, visibleHeight: visibleHeight)
        lowestY = max(lowestY, contentY - offset + held)
        self.offset = offset
    }

    /// Judges whether the pointer, where it last moved to, is over the strip.
    /// `stripReach` is how far above the visible top it enters; nil when the
    /// strip doesn't take its block.
    mutating func hover(stripReach: CGFloat?) {
        self.stripReach = stripReach
        isOverStrip = stripReach.map { isOver(pointerY: edge.pointerY, reach: $0) } ?? false
        edge.isPaused = isOverStrip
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

    /// Whether a release at `contentY` drops on the strip: only while it's
    /// lit, so a block never goes there unannounced, and not when the release
    /// itself is back inside the timeline.
    func dropsOnStrip(at contentY: CGFloat, offset: CGFloat) -> Bool {
        guard isOverStrip, let stripReach else { return false }
        return isOver(pointerY: contentY - offset, reach: stripReach)
    }

    private func isOver(pointerY: CGFloat, reach: CGFloat) -> Bool {
        LiftToAnytime.isOverStrip(
            pointerY: pointerY, lowestY: lowestY, held: held, reach: reach, wasOver: isOverStrip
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
    /// scrolls back). On the strip if that was lit when the lift went
    /// (`dropsOnStrip(at:offset:)`); else moved by the travel. Nil for a drag
    /// that began anywhere but `startY`: this pointer is an earlier lift's.
    func release(began startY: CGFloat, at contentY: CGFloat) -> Release? {
        guard startY == self.startY else { return nil }
        if dropsOnStrip(at: contentY, offset: offset) { return .anytime }
        return .moved(by: travel(to: contentY, offset: offset, visibleHeight: edge.visibleHeight))
    }
}
