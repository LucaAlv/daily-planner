import Foundation

/// Maps wall-clock minutes after midnight (as in `Block.startMinute`) to
/// vertical offsets in a day timeline, where 0 is the line of the first hour.
///
/// Feed it wall-clock minutes only. For "now", use the calendar's `hour` and
/// `minute` components, never `now - startOfDay`: on a DST day that's off by an hour.
nonisolated struct TimelineGeometry: Equatable, Sendable {
    let hours: TimelineHours
    let pointsPerHour: CGFloat

    init(hours: TimelineHours, pointsPerHour: CGFloat = 60) {
        self.hours = hours
        self.pointsPerHour = pointsPerHour
    }

    /// Height from the first to the last hour line.
    var contentHeight: CGFloat {
        CGFloat(hours.end - hours.start) * pointsPerHour
    }

    /// Unclamped: minutes outside the hour range give offsets outside
    /// `0...contentHeight`. Clipping or hiding is up to the caller.
    func y(forMinute minute: Int) -> CGFloat {
        CGFloat(minute - hours.startMinute) * pointsPerHour / 60
    }
}
