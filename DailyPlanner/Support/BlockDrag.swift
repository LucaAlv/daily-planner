import Foundation

/// Snapping and clamping for moving and resizing a block on a day timeline,
/// in wall-clock minutes after midnight.
///
/// Drags snap to the grid, not by the delta: the moved edge lands on the
/// nearest 15-minute line, so a block at 9:10 dragged a little lands on 9:15,
/// like the hour lines and Calendar. A zero delta changes nothing, so an
/// off-grid or out-of-range block that's lifted and dropped in place stays put.
///
/// `bounds` is the timeline's drawn hour range, so a block can't be dropped
/// where it isn't drawn. It's capped at `0..<1440`, so a block never crosses
/// midnight. Pass `block.startMinute` and `block.plannedMinutes`, never the
/// clipped span a timeline draws.
nonisolated enum BlockDrag {
    static let snapMinutes = 15
    /// The shortest a resize makes a block.
    static let minimumMinutes = 15

    /// New start for a move: start + delta, rounded to the nearest grid line,
    /// clamped so the whole block stays inside `bounds`. A block longer than
    /// the range starts at its lower bound.
    static func movedStart(start: Int, minutes: Int, deltaMinutes: Double, bounds: Range<Int>) -> Int {
        guard deltaMinutes != 0 else { return start }
        return clampedStart(nearestLine(to: Double(start) + deltaMinutes), minutes: minutes, bounds: bounds)
    }

    /// New duration for a resize: the end (start + minutes + delta) rounded to
    /// the nearest grid line, at least `minimumMinutes` after start (even if
    /// that end is off-grid), and never past `bounds`. The bound wins over the
    /// minimum.
    static func resizedMinutes(start: Int, minutes: Int, deltaMinutes: Double, bounds: Range<Int>) -> Int {
        guard deltaMinutes != 0 else { return minutes }
        return clampedMinutes(end: nearestLine(to: Double(start + minutes) + deltaMinutes), start: start, minutes: minutes, bounds: bounds)
    }

    /// One accessibility step of the start: the next grid line strictly
    /// earlier (`direction` < 0) or later (> 0), clamped like a move. Never
    /// moves against `direction`, so it returns `start` when the step would
    /// change nothing.
    static func steppedStart(start: Int, minutes: Int, by direction: Int, bounds: Range<Int>) -> Int {
        guard direction != 0 else { return start }
        let stepped = clampedStart(nextLine(from: start, direction: direction), minutes: minutes, bounds: bounds)
        return direction > 0 ? max(stepped, start) : min(stepped, start)
    }

    /// One accessibility step of the end: the next grid line strictly
    /// earlier (shorter) or later (longer), clamped like a resize. Never
    /// changes the length against `direction`, so it returns `minutes` when
    /// the step would change nothing.
    static func steppedMinutes(start: Int, minutes: Int, by direction: Int, bounds: Range<Int>) -> Int {
        guard direction != 0 else { return minutes }
        let stepped = clampedMinutes(end: nextLine(from: start + minutes, direction: direction), start: start, minutes: minutes, bounds: bounds)
        return direction > 0 ? max(stepped, minutes) : min(stepped, minutes)
    }

    private static func nearestLine(to minute: Double) -> Int {
        Int((minute / Double(snapMinutes)).rounded()) * snapMinutes
    }

    /// The grid line strictly after (`direction` > 0) or before `minute`.
    private static func nextLine(from minute: Int, direction: Int) -> Int {
        let line = Int((Double(minute) / Double(snapMinutes)).rounded(direction > 0 ? .down : .up)) * snapMinutes
        return line + (direction > 0 ? snapMinutes : -snapMinutes)
    }

    private static func dayBounds(_ bounds: Range<Int>) -> (lower: Int, upper: Int) {
        (max(bounds.lowerBound, 0), min(bounds.upperBound, 24 * 60))
    }

    /// A duration below one minute counts as one, as on the timeline, so a
    /// corrupt block can't start at the upper bound.
    private static func clampedStart(_ start: Int, minutes: Int, bounds: Range<Int>) -> Int {
        let (lower, upper) = dayBounds(bounds)
        return max(min(start, upper - max(minutes, 1)), lower)
    }

    private static func clampedMinutes(end: Int, start: Int, minutes: Int, bounds: Range<Int>) -> Int {
        let upper = dayBounds(bounds).upper
        guard start < upper else { return minutes }
        return min(max(end, start + minimumMinutes), upper) - start
    }
}
