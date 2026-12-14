import Foundation

/// The block lifted on a day timeline and where it would land, kept apart
/// from the gestures so the rules are testable:
///
/// - One block lifts at a time: a second `begin` is turned down until the
///   lifted one ends, and only the lifted block's events change anything.
/// - The preview stays on the block's own times until the drag has moved
///   `moveThreshold` points, so a hold that's released in place (with a
///   finger's jitter) shows no jump and drops nothing.
/// - The preview is snapped and clamped by `BlockDrag` inside the drawn hour
///   range, and a drop is reported only when it changes the block.
/// - A held key (`BlockKeyCommand`) lifts a block too, stepping its preview
///   one grid line per repeat (`step`) and dropping on key up (`endSteps`).
///   Drag events leave such a lift alone, and steps leave a drag's alone.
nonisolated struct BlockLift<ID: Hashable>: Equatable {
    enum Kind: Equatable {
        case move
        case resize
    }

    struct Preview: Equatable {
        let id: ID
        let kind: Kind
        let startMinute: Int
        let minutes: Int
        /// The drag pushes past a bound (the range or the 15-minute minimum),
        /// so the preview has stopped.
        let isAtLimit: Bool

        var endMinute: Int { BlockLength.end(start: startMinute, minutes: minutes) }
        /// The edge that follows the drag: the start for a move, the end for a resize.
        var movingEdge: Int { kind == .move ? startMinute : endMinute }
    }

    /// A drop that changes the block: the new start for a move, the new
    /// length for a resize.
    struct Drop: Equatable {
        let id: ID
        let kind: Kind
        let value: Int
    }

    /// Below this vertical travel, in points, a drag hasn't started moving.
    /// The same as the Mac's drag threshold, so a Mac drag starts moving at once.
    static var moveThreshold: CGFloat { 3 }

    private(set) var preview: Preview?
    /// The block's stored start and length, before the drag.
    private var originStart = 0
    private var originMinutes = 0
    private var hasMoved = false
    /// The lift follows a held key's steps rather than a drag.
    private(set) var isStepping = false

    init() {}

    var liftedID: ID? { preview?.id }

    /// A drag's move that has passed `moveThreshold`: not a hold released in
    /// place, a resize, or a held key's steps. The Timeline's empty Anytime
    /// strip waits for one (`AnytimeMove.onCarry`), so it never slides in
    /// under a still finger.
    var isMoving: Bool {
        preview?.kind == .move && hasMoved && !isStepping
    }

    /// Lifts a block at its stored times. Returns false, changing nothing,
    /// while another block (or this one) is lifted.
    mutating func begin(id: ID, kind: Kind, start: Int, minutes: Int) -> Bool {
        guard preview == nil else { return false }
        originStart = start
        originMinutes = minutes
        hasMoved = false
        isStepping = false
        preview = Preview(id: id, kind: kind, startMinute: start, minutes: minutes, isAtLimit: false)
        return true
    }

    /// One step of a held key on `id`: lifts it at its stored times if
    /// nothing is lifted, then moves the preview's start (`.move`) or end
    /// one grid line by `direction`, as `BlockDrag.steppedStart` and
    /// `steppedMinutes` do. At a bound the preview stays and `isAtLimit` is
    /// set. Returns false, changing nothing, while a drag holds the lift,
    /// or another block's steps or this block's of the other kind.
    mutating func step(id: ID, kind: Kind, by direction: Int, start: Int, minutes: Int, bounds: Range<Int>) -> Bool {
        if preview == nil {
            _ = begin(id: id, kind: kind, start: start, minutes: minutes)
            isStepping = true
        }
        guard isStepping, let preview, preview.id == id, preview.kind == kind else { return false }
        let start = preview.startMinute, minutes = preview.minutes
        switch kind {
        case .move:
            let new = BlockDrag.steppedStart(start: start, minutes: minutes, by: direction, bounds: bounds)
            self.preview = Preview(id: id, kind: kind, startMinute: new, minutes: minutes, isAtLimit: new == start)
        case .resize:
            let new = BlockDrag.steppedMinutes(start: start, minutes: minutes, by: direction, bounds: bounds)
            self.preview = Preview(id: id, kind: kind, startMinute: start, minutes: new, isAtLimit: new == minutes)
        }
        return true
    }

    /// Ends a held key's lift on `id`. Returns the drop when the steps
    /// changed the block; nil, changing nothing, for a drag's lift.
    mutating func endSteps(id: ID) -> Drop? {
        guard isStepping, let preview, preview.id == id else { return nil }
        self.preview = nil
        return Self.drop(preview, originStart: originStart, originMinutes: originMinutes)
    }

    /// Follows a drag of `translation` points from where the lift began.
    mutating func update(id: ID, translation: CGFloat, geometry: TimelineGeometry) {
        guard let preview, preview.id == id, !isStepping else { return }
        if abs(translation) >= Self.moveThreshold { hasMoved = true }
        guard hasMoved else { return }
        self.preview = target(id: id, kind: preview.kind, translation: translation, geometry: geometry)
    }

    /// Ends the lift. Returns the drop when the drag moved and the result
    /// differs from the stored times; a cancelled or in-place drag returns nil.
    mutating func end(id: ID, translation: CGFloat, geometry: TimelineGeometry) -> Drop? {
        guard preview?.id == id, !isStepping else { return nil }
        update(id: id, translation: translation, geometry: geometry)
        defer { preview = nil }
        guard hasMoved, let preview else { return nil }
        return Self.drop(preview, originStart: originStart, originMinutes: originMinutes)
    }

    /// Drops a drag's lift without a drop, if `id` is the lifted block.
    mutating func cancel(id: ID) {
        if preview?.id == id, !isStepping { preview = nil }
    }

    /// Drops a drag's lift whatever is lifted; a held key's stays.
    mutating func cancel() {
        if !isStepping { preview = nil }
    }

    /// Drops the lift when its block is no longer among `ids`, e.g. it left
    /// the timeline mid-drag and its gesture went with it.
    mutating func release(unlessAmong ids: some Sequence<ID>) {
        if let id = preview?.id, !ids.contains(id) { preview = nil }
    }

    /// The drop for a whole drag in one go, for a gesture whose end can't
    /// rely on the lift (the Mac's, if its cancel path cleared it first). The
    /// threshold applies to the final translation.
    static func drop(
        id: ID, kind: Kind, start: Int, minutes: Int, translation: CGFloat, geometry: TimelineGeometry
    ) -> Drop? {
        var lift = BlockLift()
        _ = lift.begin(id: id, kind: kind, start: start, minutes: minutes)
        return lift.end(id: id, translation: translation, geometry: geometry)
    }

    private func target(id: ID, kind: Kind, translation: CGFloat, geometry: TimelineGeometry) -> Preview {
        let delta = geometry.minutes(forHeight: translation)
        let bounds = geometry.hours.startMinute..<geometry.hours.endMinute
        switch kind {
        case .move:
            let start = BlockDrag.movedStart(start: originStart, minutes: originMinutes, deltaMinutes: delta, bounds: bounds)
            let wanted = TimeGrid.snapped(Double(originStart) + delta)
            return Preview(id: id, kind: kind, startMinute: start, minutes: originMinutes, isAtLimit: start != wanted)
        case .resize:
            let minutes = BlockDrag.resizedMinutes(start: originStart, minutes: originMinutes, deltaMinutes: delta, bounds: bounds)
            let wanted = TimeGrid.snapped(Double(BlockLength.end(start: originStart, minutes: originMinutes)) + delta)
            let end = BlockLength.end(start: originStart, minutes: minutes)
            return Preview(id: id, kind: kind, startMinute: originStart, minutes: minutes, isAtLimit: end != wanted)
        }
    }

    private static func drop(_ preview: Preview, originStart: Int, originMinutes: Int) -> Drop? {
        switch preview.kind {
        case .move:
            preview.startMinute == originStart ? nil : Drop(id: preview.id, kind: .move, value: preview.startMinute)
        case .resize:
            preview.minutes == originMinutes ? nil : Drop(id: preview.id, kind: .resize, value: preview.minutes)
        }
    }
}

extension BlockLift.Kind {
    /// Which drag a press at `point` (in the block's own coordinates) starts:
    /// a resize in the bottom `zoneHeight` points outside the checkbox column,
    /// else a move. A `zoneHeight` of 0 means the block has no resize zone.
    nonisolated static func at(_ point: CGPoint, in size: CGSize, zoneHeight: CGFloat, checkboxWidth: CGFloat) -> Self {
        zoneHeight > 0 && point.y >= size.height - zoneHeight && point.x >= checkboxWidth ? .resize : .move
    }
}
