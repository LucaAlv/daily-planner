import Foundation

/// Scrolling a vertical scroll view while a drag holds near its top or bottom
/// edge, and where the drag then is over the content, kept apart from the view
/// so the rules are testable. Two coordinate systems:
///
/// - The pointer is in the visible area's own coordinates: y = 0 is its top
///   edge and `visibleHeight` its bottom one.
/// - Offsets and content positions are scroll-content y, with the visible
///   area's top at `offset`. A content y is a visible y plus the offset.
///
/// The rules:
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
/// - The drag follows the pointer held inside the visible area: a pointer past
///   an edge (over a bar, or outside the window on the Mac) scrolls at full
///   speed but counts as at that edge, so what it drags stays in view.
/// - Scrolling stops at the content's ends, and once what's dragged can't
///   follow (`canScroll(from:maxOffset:stuck:)`).
nonisolated struct EdgeAutoScroll: Equatable {
    /// How far each zone reaches in from its edge, in points: a touch target.
    static let zoneDepth: CGFloat = 44
    /// Speed with the pointer at or past an edge, in points per second: 10
    /// hours a second at the default 60 pt per hour.
    static let maxSpeed: CGFloat = 600
    /// The longest frame `offset(after:from:maxOffset:)` scrolls for, so a
    /// hitch doesn't throw the view.
    static let maxElapsed: TimeInterval = 0.1
    /// How close to an end of the content counts as there. A scroll view
    /// settles on whole pixels, so its offset can stop a fraction short of a
    /// fractional end.
    static let endTolerance: CGFloat = 0.5
    /// A gap between the offset asked for and the real one wider than this
    /// means something else moved the view: half the longest frame's travel.
    static var resyncDistance: CGFloat { maxSpeed * CGFloat(maxElapsed) / 2 }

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

    /// The pointer's y held inside the visible area.
    var heldPointerY: CGFloat {
        Self.held(pointerY, visibleHeight: visibleHeight)
    }

    /// The pointer's travel through the content since the drag began at
    /// content y `startY`, with the view's top now at `offset`: the held
    /// pointer, plus however far the view has scrolled under it.
    func travel(from startY: CGFloat, offset: CGFloat) -> CGFloat {
        heldPointerY + offset - startY
    }

    /// The same travel for a pointer event at content y `y`, read with the
    /// view's top at `offset`. Matches the instance's travel for that event.
    static func travel(from startY: CGFloat, to y: CGFloat, offset: CGFloat, visibleHeight: CGFloat) -> CGFloat {
        held(y - offset, visibleHeight: visibleHeight) + offset - startY
    }

    /// Whether scrolling now would move a view at `offset`: the pointer is in
    /// a zone, the view isn't already at that end, and whatever is dragged
    /// can still follow. `stuck` is the content span of what's dragged once
    /// it can't go any further (it reached a bound or its shortest length):
    /// the view then scrolls only until that span is clear of the zone, so it
    /// never leaves the drag behind.
    func canScroll(from offset: CGFloat, maxOffset: CGFloat, stuck: ClosedRange<CGFloat>? = nil) -> Bool {
        let velocity = velocity
        if velocity < 0 {
            guard offset > Self.endTolerance else { return false }
            return stuck.map { $0.lowerBound - offset < zone } ?? true
        }
        if velocity > 0 {
            guard offset < maxOffset - Self.endTolerance else { return false }
            return stuck.map { $0.upperBound - offset > visibleHeight - zone } ?? true
        }
        return false
    }

    /// The offset `elapsed` seconds of scrolling on from `offset`, clamped
    /// to `0...maxOffset`. Elapsed time is capped at `maxElapsed`.
    func offset(after elapsed: TimeInterval, from offset: CGFloat, maxOffset: CGFloat) -> CGFloat {
        let seconds = CGFloat(min(max(elapsed, 0), Self.maxElapsed))
        let target = offset + velocity * seconds
        return min(max(target, 0), max(maxOffset, 0))
    }

    /// What a frame scrolls on from: the offset last asked for, which the
    /// view may not have reached yet, unless the real `actual` offset is far
    /// from it (a new start hour, a scroll to now). Then it's `actual`.
    static func frameBase(requested: CGFloat, actual: CGFloat) -> CGFloat {
        abs(actual - requested) > resyncDistance ? actual : requested
    }

    private static func held(_ y: CGFloat, visibleHeight: CGFloat) -> CGFloat {
        min(max(y, 0), max(visibleHeight, 0))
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
