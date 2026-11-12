import Foundation

/// Scrolling a vertical scroll view while a drag holds near its top or bottom
/// edge, kept apart from the view so the rules are testable. Positions are in
/// the visible area's own coordinates: y = 0 is its top edge and
/// `visibleHeight` its bottom one. A pointer past an edge (over a bar, or
/// outside the window on the Mac) counts as at that edge.
///
/// - Each edge has a zone `zoneDepth` points deep, at most a third of the
///   visible height, so the two never meet.
/// - Speed grows with depth into a zone, quadratically, from 0 at its inner
///   boundary to `maxSpeed` at the edge: fine control near the boundary, and
///   the rest of the day a push away.
/// - A drag that starts inside a zone doesn't scroll until the pointer moves
///   toward that edge: the zone's boundary starts at the pointer and backs off
///   to its full depth as the pointer moves away from the edge. So a block
///   lifted near an edge stays put, and speed never jumps.
/// - Scrolling stops at the content's ends.
nonisolated struct EdgeAutoScroll: Equatable {
    /// How far each zone reaches in from its edge, in points: a touch target.
    static let zoneDepth: CGFloat = 44
    /// Speed with the pointer at or past an edge, in points per second: 10
    /// hours a second at the default 60 pt per hour.
    static let maxSpeed: CGFloat = 600
    /// The longest frame `offset(after:from:maxOffset:)` scrolls for, so a
    /// hitch doesn't throw the view.
    static let maxElapsed: TimeInterval = 0.1

    /// The pointer's y in the visible area.
    private(set) var pointerY: CGFloat
    private(set) var visibleHeight: CGFloat
    /// The farthest the pointer has been from each edge during this drag,
    /// capped at the zone depth: where that zone's boundary is for now.
    private var topReach: CGFloat = 0
    private var bottomReach: CGFloat = 0

    /// Starts tracking a drag at `pointerY`.
    init(pointerY: CGFloat, visibleHeight: CGFloat) {
        self.pointerY = pointerY
        self.visibleHeight = visibleHeight
        recordReach()
    }

    /// Follows the pointer to `pointerY`; the visible height may have changed too.
    mutating func move(to pointerY: CGFloat, visibleHeight: CGFloat) {
        self.pointerY = pointerY
        self.visibleHeight = visibleHeight
        recordReach()
    }

    /// The zone depth for this visible height.
    var zone: CGFloat {
        max(0, min(Self.zoneDepth, visibleHeight / 3))
    }

    /// Points per second: negative scrolls up, toward the content's start;
    /// positive scrolls down; 0 outside both zones.
    var velocity: CGFloat {
        let zone = zone
        guard zone > 0 else { return 0 }
        let fromTop = pointerY
        let fromBottom = visibleHeight - pointerY
        if fromTop < topReach {
            return -speed(depth: (topReach - fromTop) / zone)
        }
        if fromBottom < bottomReach {
            return speed(depth: (bottomReach - fromBottom) / zone)
        }
        return 0
    }

    /// Whether scrolling now would move a view at `offset`: the pointer is in
    /// a zone, and the view isn't already at that end.
    func canScroll(from offset: CGFloat, maxOffset: CGFloat) -> Bool {
        let velocity = velocity
        if velocity < 0 { return offset > 0 }
        if velocity > 0 { return offset < maxOffset }
        return false
    }

    /// The offset `elapsed` seconds of scrolling on from `offset`, clamped
    /// to `0...maxOffset`. Elapsed time is capped at `maxElapsed`.
    func offset(after elapsed: TimeInterval, from offset: CGFloat, maxOffset: CGFloat) -> CGFloat {
        let seconds = CGFloat(min(max(elapsed, 0), Self.maxElapsed))
        let target = offset + velocity * seconds
        return min(max(target, 0), max(maxOffset, 0))
    }

    private func speed(depth: CGFloat) -> CGFloat {
        let depth = min(max(depth, 0), 1)
        return Self.maxSpeed * depth * depth
    }

    private mutating func recordReach() {
        let zone = zone
        topReach = min(max(topReach, pointerY), zone)
        bottomReach = min(max(bottomReach, visibleHeight - pointerY), zone)
    }
}
