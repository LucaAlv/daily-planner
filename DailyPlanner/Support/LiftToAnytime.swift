import CoreGraphics

/// When a lifted timeline block drops on the Anytime strip right above the
/// timeline, which makes it an anytime block (`AnytimeMove`).
///
/// On the Timeline tab an empty strip slides in above the timeline once a
/// lift starts moving, and the grid is held in place on screen, so the
/// timeline's visible top moves down past where the finger may be. Being
/// above that top isn't enough then: the finger also has to have moved up on
/// screen from the lowest point it reached since the lift began, so a strip
/// that slid in under it never takes the block by itself, while a lift that
/// went down into the grid and came back up onto the strip does.
///
/// Leaving takes more than entering undone: once over the strip, the pointer
/// stays over it until it's `EdgeAutoScroll.leaveInset` back inside the
/// timeline, so a finger resting at the edge doesn't flicker between the two.
///
/// A pointer beside the timeline, over the backlog pane on iPad or the Mac,
/// is never over the strip, however high it is.
nonisolated struct LiftToAnytime: Equatable {
    /// How far above the timeline's visible top the pointer enters the strip:
    /// past a finger's overshoot while it holds the top edge to scroll earlier.
    var reach: CGFloat
    /// The timeline's width, which the strip above it shares.
    var width: CGFloat

    /// Whether the pointer is over the strip. It enters above the timeline's
    /// visible top by `reach`, after moving up at least `reach` on screen, and
    /// leaves once it's back inside by `EdgeAutoScroll.leaveInset`.
    ///
    /// - Parameters:
    ///   - pointer: The pointer now, from the timeline's leading edge and its
    ///     visible top (negative above it).
    ///   - lowestY: The lowest the pointer has been on screen since the lift
    ///     began, from the visible top then.
    ///   - held: How far the visible top has moved down since, as the strip
    ///     slid in with the grid held in place.
    ///   - wasOver: Whether it was over the strip until now.
    func isOverStrip(_ pointer: CGPoint, lowestY: CGFloat, held: CGFloat, wasOver: Bool) -> Bool {
        guard pointer.x >= 0, pointer.x <= width else { return false }
        if wasOver { return pointer.y <= EdgeAutoScroll.leaveInset }
        let movedUp = lowestY - (pointer.y + held)
        return pointer.y < -reach && movedUp >= reach
    }
}
