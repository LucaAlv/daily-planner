import Foundation

/// Snapping and clamping for moving, resizing and placing a block on a day timeline,
/// in wall-clock minutes after midnight.
///
/// Drags snap to the grid (`TimeGrid`), not by the delta: the moved edge lands
/// on the nearest 15-minute line, so a block at 9:10 dragged a little lands on 9:15,
/// like the hour lines and Calendar. A zero delta changes nothing, so an
/// off-grid or out-of-range block that's lifted and dropped in place stays put.
/// Neither does a NaN or infinite one, so corrupt drag math can't move or
/// shrink a block.
///
/// `bounds` is the timeline's drawn hour range, so a block can't be dropped
/// where it isn't drawn; the one exception is a new block longer than the
/// range (`endingByMidnight`). It's capped at `0..<1440`, so a block never
/// crosses midnight. Pass `block.startMinute` and `block.plannedMinutes`, never the
/// clipped span a timeline draws.
nonisolated enum BlockDrag {
    /// The shortest a resize makes a block.
    static let minimumMinutes = TimeGrid.step

    /// New start for a move: start + delta, rounded to the nearest grid line,
    /// clamped so the whole block stays inside `bounds`. A block longer than
    /// the range starts at its lower bound.
    static func movedStart(start: Int, minutes: Int, deltaMinutes: Double, bounds: Range<Int>) -> Int {
        guard deltaMinutes != 0, deltaMinutes.isFinite else { return start }
        return clampedStart(nearestLine(to: Double(start) + deltaMinutes), minutes: minutes, bounds: bounds)
    }

    /// New duration for a resize: the end (start + minutes + delta) rounded to
    /// the nearest grid line, at least `minimumMinutes` after start (even if
    /// that end is off-grid), and never past `bounds`. The bound wins over the
    /// minimum.
    static func resizedMinutes(start: Int, minutes: Int, deltaMinutes: Double, bounds: Range<Int>) -> Int {
        guard deltaMinutes != 0, deltaMinutes.isFinite else { return minutes }
        let end = BlockLength.end(start: start, minutes: minutes)
        return clampedMinutes(end: nearestLine(to: Double(end) + deltaMinutes), start: start, minutes: minutes, bounds: bounds)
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
        let end = BlockLength.end(start: start, minutes: minutes)
        let stepped = clampedMinutes(end: nextLine(from: end, direction: direction), start: start, minutes: minutes, bounds: bounds)
        return direction > 0 ? max(stepped, minutes) : min(stepped, minutes)
    }

    /// Start for a new block of `minutes` dropped at `minute` (unsnapped):
    /// the nearest grid line, clamped like a move so the whole block fits
    /// `bounds`, then kept before midnight (`endingByMidnight`). Unlike
    /// `movedStart`, there's no origin, so even a drop right on an off-grid
    /// minute snaps.
    static func placedStart(atMinute minute: Double, minutes: Int, bounds: Range<Int>) -> Int {
        endingByMidnight(clampedStart(nearestLine(to: minute), minutes: minutes, bounds: bounds), minutes: minutes)
    }

    /// Start for a new block of `minutes` added without a drop: the first grid
    /// line at or after the latest end among `spans` (the day's timed blocks),
    /// or the lower bound when there are none, clamped like a placement.
    ///
    /// plan-calendar-events D7: if that slot overlaps a span in `busy` (the
    /// day's busy events), the block moves past it, to the first grid line at
    /// or after its end, until it fits before the end of `bounds`. When
    /// nothing fits, it keeps the plain placement after the last block,
    /// overlapping the event. It never reaches back into an earlier gap, so
    /// blocks added in a row stay in order. `busy` has no default, so a call
    /// site that forgets it fails to compile.
    static func appendedStart(
        after spans: [Range<Int>], avoiding busy: [Range<Int>], minutes: Int, bounds: Range<Int>
    ) -> Int {
        let (lower, upper) = dayBounds(bounds)
        let length = BlockLength.clamped(minutes)
        let afterBlocks = spans.map(\.upperBound).max().map { max(firstLine(atOrAfter: $0), lower) } ?? lower
        var candidate = afterBlocks
        // Each move lands past the span's end, so the candidate only grows.
        while candidate + length <= upper,
              let span = busy.first(where: { !$0.isEmpty && $0.lowerBound < candidate + length && $0.upperBound > candidate }) {
            candidate = firstLine(atOrAfter: span.upperBound)
        }
        if candidate + length <= upper { return candidate }
        return endingByMidnight(clampedStart(afterBlocks, minutes: minutes, bounds: bounds), minutes: minutes)
    }

    /// `placedStart` into `placementBounds(hours:earliest:)`, the bounds a
    /// view places a new block into: its drawn hours, from `earliest` (the
    /// first grid line after now on today, else nil). A dropped task passes
    /// none: it lands where it's put, before now too (plan-today D7).
    static func placedStart(atMinute minute: Double, minutes: Int, hours: TimelineHours, earliest: Int? = nil) -> Int {
        placedStart(atMinute: minute, minutes: minutes, bounds: placementBounds(hours: hours, earliest: earliest))
    }

    /// `appendedStart` into `placementBounds(hours:earliest:)`, stepping over
    /// `busy` as every placement without a drag does (plan-calendar-events
    /// D7). No default for `busy`, so a call site can't skip it.
    static func appendedStart(
        after spans: [Range<Int>], avoiding busy: [Range<Int>], minutes: Int, hours: TimelineHours, earliest: Int?
    ) -> Int {
        appendedStart(after: spans, avoiding: busy, minutes: minutes, bounds: placementBounds(hours: hours, earliest: earliest))
    }

    /// `placedStart(atMinute:minutes:hours:earliest:)`, or nil when the block
    /// would start before `earliest`: an anytime block given a time never
    /// starts missed, so one that doesn't fit before midnight stays anytime.
    static func placedStartIfFits(atMinute minute: Double, minutes: Int, hours: TimelineHours, earliest: Int?) -> Int? {
        let start = placedStart(atMinute: minute, minutes: minutes, hours: hours, earliest: earliest)
        return start >= (earliest ?? .min) ? start : nil
    }

    /// `appendedStart(after:minutes:hours:earliest:)`, or nil when the block
    /// would start before `earliest` or before the end of the last of
    /// `spans`: `appendedStart` clamps back to fit, onto that block. A range
    /// ending before midnight stands in for midnight here.
    static func appendedStartIfFits(
        after spans: [Range<Int>], avoiding busy: [Range<Int>], minutes: Int, hours: TimelineHours, earliest: Int?
    ) -> Int? {
        let start = appendedStart(after: spans, avoiding: busy, minutes: minutes, hours: hours, earliest: earliest)
        let after = max(earliest ?? .min, spans.map(\.upperBound).max() ?? .min)
        return start >= after ? start : nil
    }

    /// The first grid line at or after `minute`, e.g. now on today's timeline.
    static func firstLine(atOrAfter minute: Int) -> Int {
        let step = TimeGrid.step
        return Int((Double(minute) / Double(step)).rounded(.up)) * step
    }

    /// The bounds a new block is placed into (`placedStart`, `appendedStart`)
    /// on `hours`, starting no earlier than `earliest` (a grid line, e.g. the
    /// first one after now on today). Never empty or backwards: an earliest
    /// start past the range end widens it to one grid step past that start,
    /// and one at midnight is kept a step before it. A block that can't fit
    /// before midnight still ends there (`endingByMidnight`), even if it then
    /// starts before `earliest`.
    static func placementBounds(hours: TimelineHours, earliest: Int?) -> Range<Int> {
        let lower = hours.startMinute, upper = hours.endMinute
        guard let earliest else { return lower..<upper }
        let step = TimeGrid.step
        let start = min(max(earliest, lower), 24 * 60 - step)
        return start..<max(upper, start + step)
    }

    /// A new block longer than `bounds` starts at the lower bound and can then
    /// run past midnight, which `Todo.plan` refuses, so the drop would create
    /// nothing (a 6h task on a 20:00–24:00 range). Moved earlier instead, to
    /// end at midnight; the timeline widens to show it. Not for moves: a
    /// drawn range always fits the blocks already on it.
    private static func endingByMidnight(_ start: Int, minutes: Int) -> Int {
        max(min(start, 24 * 60 - BlockLength.clamped(minutes)), 0)
    }

    private static func nearestLine(to minute: Double) -> Int {
        TimeGrid.snapped(minute)
    }

    /// The grid line strictly after (`direction` > 0) or before `minute`.
    private static func nextLine(from minute: Int, direction: Int) -> Int {
        let step = TimeGrid.step
        let line = Int((Double(minute) / Double(step)).rounded(direction > 0 ? .down : .up)) * step
        return line + (direction > 0 ? step : -step)
    }

    private static func dayBounds(_ bounds: Range<Int>) -> (lower: Int, upper: Int) {
        (max(bounds.lowerBound, 0), min(bounds.upperBound, 24 * 60))
    }

    /// The length counts as `BlockLength.clamped`, as on the timeline, so a
    /// corrupt block below one minute can't start at the upper bound.
    private static func clampedStart(_ start: Int, minutes: Int, bounds: Range<Int>) -> Int {
        let (lower, upper) = dayBounds(bounds)
        return max(min(start, upper - BlockLength.clamped(minutes)), lower)
    }

    private static func clampedMinutes(end: Int, start: Int, minutes: Int, bounds: Range<Int>) -> Int {
        let upper = dayBounds(bounds).upper
        guard start < upper else { return minutes }
        return min(max(end, start + minimumMinutes), upper) - start
    }
}
