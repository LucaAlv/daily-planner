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
/// - When the top moves down the screen under a still pointer (the Anytime
///   strip sliding in above content held in place), the top zone and the
///   held pointer start again from where the pointer then is, as for a drag
///   starting in a zone: a still pointer neither scrolls nor moves what it
///   drags, even past the new top.
/// - Nothing scrolls while a lifted block's pointer is over the Anytime strip
///   above the timeline (`isPaused`).
/// - Scrolling stops at the content's ends, and once what's dragged can't
///   follow (`canScroll(from:maxOffset:stuck:)`).
///
/// Those are a block drag's rules. A backlog task's system drag
/// (`backlogDrag(atContentY:offset:visibleHeight:)`) differs on the Mac,
/// where the system scrolls a drag at the bottom edge but not at the top
/// (spike S6, docs/plans/plan-tomorrow.md):
///
/// - It never scrolls down, so the bottom edge doesn't scroll twice.
/// - It starts in the backlog, not with a lift on the grid, so its top zone
///   is at full depth from the first sample, even where the Timeline's backlog
///   bubble lay over that zone. With no history, each drop update makes a new
///   one.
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
    /// How far back inside the timeline a lifted block's pointer leaves the
    /// Anytime strip above it (`LiftToAnytime`).
    static let leaveInset: CGFloat = 8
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
    /// How far above the visible top the pointer is held: 0, unless the top
    /// moved down past it (`topMoved(by:)`). Then where it was, rising back
    /// to 0 as it moves down, like the top zone's boundary.
    private var topFloor: CGFloat = 0
    /// Off for a backlog drag, whose bottom edge the system scrolls.
    private var scrollsDown = true
    /// Set while the pointer is over the Anytime strip, which reaches a little
    /// into the top zone (`leaveInset`): the grid would race under a block on
    /// its way off it. The zones still follow the pointer.
    var isPaused = false

    /// Starts tracking a drag at `pointerY`.
    init(pointerY: CGFloat, visibleHeight: CGFloat) {
        self.pointerY = pointerY
        self.visibleHeight = visibleHeight
        recordReach()
    }

    /// A backlog task's system drag, over the grid at content y `y` (as a
    /// drop reports it) with the view's top at `offset`. Scrolls up only.
    static func backlogDrag(atContentY y: CGFloat, offset: CGFloat, visibleHeight: CGFloat) -> EdgeAutoScroll {
        var scroll = EdgeAutoScroll(pointerY: y - offset, visibleHeight: visibleHeight)
        scroll.topReach = scroll.zone
        scroll.scrollsDown = false
        return scroll
    }

    /// Follows the pointer to `pointerY`; the visible height may have changed too.
    mutating func move(to pointerY: CGFloat, visibleHeight: CGFloat) {
        self.pointerY = pointerY
        self.visibleHeight = visibleHeight
        recordReach()
    }

    /// The visible area's top moved `distance` points down the screen over
    /// content held in place, its bottom staying put. The pointer is that much
    /// nearer the top, or past it, without having moved toward it.
    mutating func topMoved(by distance: CGFloat) {
        pointerY -= distance
        visibleHeight -= distance
        topReach = min(topReach, pointerY)
        topFloor = min(topFloor, pointerY)
    }

    /// The zone depth for this visible height.
    var zone: CGFloat {
        max(0, min(Self.zoneDepth, visibleHeight / 3))
    }

    /// Points per second: negative scrolls up, toward the content's start;
    /// positive scrolls down; 0 outside both zones and while paused.
    var velocity: CGFloat {
        let zone = zone
        guard zone > 0, !isPaused else { return 0 }
        let fromTop = pointerY
        let fromBottom = visibleHeight - pointerY
        if fromTop < topReach {
            return -speed(depth: (topReach - fromTop) / zone)
        }
        if scrollsDown, fromBottom < bottomReach {
            return speed(depth: (bottomReach - fromBottom) / zone)
        }
        return 0
    }

    /// The pointer's y held inside the visible area.
    var heldPointerY: CGFloat {
        min(max(pointerY, topFloor), max(visibleHeight, 0))
    }

    /// The pointer's travel through the content since the drag began at
    /// content y `startY`, with the view's top now at `offset`: the held
    /// pointer, plus however far the view has scrolled under it.
    func travel(from startY: CGFloat, offset: CGFloat) -> CGFloat {
        heldPointerY + offset - startY
    }

    /// Where a still pointer is over the content, in content y, with the
    /// view's top now at `offset`. Not held inside the visible area, unlike
    /// `travel`: a backlog drag lands where the pointer is.
    func contentY(atOffset offset: CGFloat) -> CGFloat {
        pointerY + offset
    }

    /// The same travel for a pointer event at content y `y`, read with the
    /// view's top at `offset`. Matches the instance's travel for that event
    /// while the top hasn't moved under the pointer (`topMoved(by:)`).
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
        topFloor = min(max(topFloor, pointerY), 0)
        bottomReach = min(max(bottomReach, visibleHeight - pointerY), zone)
    }
}

/// Which of a backlog drag's drop callbacks its auto-scroll listens to.
/// SwiftUI sends one more update after a drop, while the task is still set as
/// dragged (macOS 26), and that one mustn't start the grid scrolling again.
nonisolated struct BacklogDragScroll: Equatable {
    /// The pointer and its edge zone while the drag is over the grid.
    private(set) var edge: EdgeAutoScroll?
    private var isDropped = false

    /// A drag came over the grid. An earlier one may never have said it left,
    /// so its pointer is let go.
    mutating func enter() {
        edge = nil
        isDropped = false
    }

    /// The drag is over the grid at content y `y`, with the view's top at `offset`.
    mutating func move(toContentY y: CGFloat, offset: CGFloat, visibleHeight: CGFloat) {
        edge = isDropped ? nil : .backlogDrag(atContentY: y, offset: offset, visibleHeight: visibleHeight)
    }

    /// The drag left the grid, or an update was refused.
    mutating func leave() {
        edge = nil
    }

    /// The task was dropped: nothing moves until the next drag enters.
    mutating func drop() {
        edge = nil
        isDropped = true
    }
}
