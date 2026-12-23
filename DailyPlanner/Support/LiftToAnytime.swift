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
nonisolated enum LiftToAnytime {
    /// Whether the pointer is over the strip. It enters above the timeline's
    /// visible top by `reach` (past a finger's overshoot while it holds the
    /// top edge to scroll earlier), after moving up at least `reach` on
    /// screen, and leaves once it's back inside by `EdgeAutoScroll.leaveInset`.
    ///
    /// - Parameters:
    ///   - pointerY: The pointer now, from the visible top (negative above it).
    ///   - lowestY: The lowest the pointer has been on screen since the lift
    ///     began, from the visible top then.
    ///   - held: How far the visible top has moved down since, as the strip
    ///     slid in with the grid held in place.
    ///   - wasOver: Whether it was over the strip until now.
    static func isOverStrip(pointerY: CGFloat, lowestY: CGFloat, held: CGFloat, reach: CGFloat, wasOver: Bool) -> Bool {
        if wasOver { return pointerY <= EdgeAutoScroll.leaveInset }
        let movedUp = lowestY - (pointerY + held)
        return pointerY < -reach && movedUp >= reach
    }
}
