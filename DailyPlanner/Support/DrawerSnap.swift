import CoreGraphics

/// Where the Plan tab's iPhone backlog drawer comes to rest when its handle
/// is released.
///
/// Heights are in points from the bottom of the pane. A drag up is a negative
/// translation and makes the drawer taller, as in SwiftUI's `DragGesture`.
nonisolated enum DrawerSnap {
    /// The resting height nearest the drawer's projected height:
    /// `current - predictedEndTranslation`. The predicted end is the
    /// translation plus the release's momentum, so a slow release lands on
    /// the height nearest where the finger let go (past half the gap moves one
    /// height), and a fast flick can skip one. Always one of `heights`, so
    /// the drawer stays between the lowest and the highest; on a tie, the
    /// height nearer `current` wins. Returns `current` when `heights` is empty.
    static func resting(current: CGFloat, predictedEndTranslation: CGFloat, heights: [CGFloat]) -> CGFloat {
        let projected = current - predictedEndTranslation
        return heights.min { a, b in
            let (da, db) = (abs(a - projected), abs(b - projected))
            return da != db ? da < db : abs(a - current) < abs(b - current)
        } ?? current
    }
}
