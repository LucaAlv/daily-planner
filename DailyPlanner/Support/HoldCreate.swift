import Foundation

/// Where a hold on empty timeline space puts a new task. The hold drops a
/// ghost on the grid line at or above the finger, as long as the default
/// length; let go there, and the length is picked afterwards, with the
/// title. Drag on instead, and the hold's cell anchors the task while the
/// finger sizes it, up or down, so one gesture picks the start and the end
/// (`range`). The Mac's drag on empty grid sizes the same way from where it
/// began.
nonisolated enum HoldCreate {
    /// The new block's length until another is picked.
    static let defaultMinutes = 30

    /// The start for a hold at `minute` (unsnapped): the grid line at or
    /// before it, so the ghost appears under the finger, kept inside `hours`
    /// and before midnight for a block of `minutes`.
    static func start(atMinute minute: Double, minutes: Int = defaultMinutes, hours: TimelineHours) -> Int {
        let line = (minute / Double(TimeGrid.step)).rounded(.down) * Double(TimeGrid.step)
        return BlockDrag.placedStart(atMinute: line.isFinite ? line : 0, minutes: minutes, hours: hours)
    }

    /// The task a drag sizes, from the hold at `anchor` to the finger at
    /// `finger` (both unsnapped minutes): every grid cell from the one the
    /// hold touched to the one under the finger, in either direction, so
    /// crossing the anchor moves the other edge. A finger on a line is in
    /// the cell below it. At least one step long, inside `hours` and never
    /// past `TimelineHours.latestMinute`. A NaN finger stays at the anchor,
    /// and a NaN anchor is the first line.
    static func range(anchor: Double, to finger: Double, hours: TimelineHours) -> (start: Int, minutes: Int) {
        let step = Double(TimeGrid.step)
        let lower = Double(max(hours.startMinute, 0))
        let upper = Double(min(hours.endMinute, TimelineHours.latestMinute))
        // The start of the cell holding `minute`, its last one held inside.
        func cell(_ minute: Double) -> Double {
            (min(max(minute, lower), max(lower, upper - step)) / step).rounded(.down) * step
        }
        let anchor = anchor.isNaN ? lower : anchor
        let finger = finger.isNaN ? anchor : finger
        let start = min(cell(anchor), cell(finger))
        let end = max(cell(anchor), cell(finger)) + step
        return (Int(start), Int(end - start))
    }
}
