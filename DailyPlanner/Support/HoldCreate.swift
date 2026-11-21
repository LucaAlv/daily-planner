import Foundation

/// Where a hold on empty timeline space puts a new task, as Calendar puts a
/// new event: on the grid line at or above the finger, as long as the
/// default length, then following the finger while it drags. The length is
/// picked afterwards, with the title.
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

    /// The start while the finger drags, now at `minute`, after a hold that
    /// put the block's start `grab` minutes above where the finger touched:
    /// the block keeps its place under the finger and steps on the grid.
    static func start(
        draggedTo minute: Double, grab: Double, minutes: Int = defaultMinutes, hours: TimelineHours
    ) -> Int {
        BlockDrag.placedStart(atMinute: minute - grab, minutes: minutes, hours: hours)
    }
}
