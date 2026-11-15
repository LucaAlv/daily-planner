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

    func height(forMinutes minutes: Int) -> CGFloat {
        CGFloat(minutes) * pointsPerHour / 60
    }

    /// The inverse of `height(forMinutes:)`, unrounded, e.g. for a drag's
    /// translation. Snapping is up to `BlockDrag`.
    func minutes(forHeight height: CGFloat) -> Double {
        Double(height * 60 / pointsPerHour)
    }

    /// The inverse of `y(forMinute:)`, unrounded and unclamped, e.g. for a
    /// drop location in the timeline's coordinate space. A y above the first
    /// hour line gives a minute before the range start.
    func minute(forY y: CGFloat) -> Double {
        Double(hours.startMinute) + minutes(forHeight: y)
    }

    /// The part of a block inside the hour range, in wall-clock minutes, or nil
    /// when none of it is. The end is `BlockLength.end`, so a corrupt block
    /// below one minute stays visible and a huge length or start can't
    /// overflow.
    func visibleSpan(start: Int, minutes: Int) -> Range<Int>? {
        let lower = max(start, hours.startMinute)
        let upper = min(BlockLength.end(start: start, minutes: minutes), hours.endMinute)
        return lower < upper ? lower..<upper : nil
    }

    /// Wall-clock minutes after midnight, from the calendar's hour and minute.
    static func minute(of date: Date, calendar: Calendar = .current) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    /// `minute(of: now)` when `now` falls on `today`, else nil. Just after
    /// midnight `now` is already tomorrow while `DayClock.today` waits for its
    /// refresh, and the now-line must not draw tomorrow's time on today.
    static func minuteIfToday(now: Date, today: Date, calendar: Calendar = .current) -> Int? {
        guard calendar.startOfDay(for: now) == calendar.startOfDay(for: today) else { return nil }
        return minute(of: now, calendar: calendar)
    }

    /// True when `day` is `today` but `now` isn't on it: after midnight,
    /// until `DayClock.refresh` runs, `today` is still yesterday (or `now`
    /// is before it, after a time-zone change). A plan or a move on that day
    /// is refused then, since it can't be placed against now.
    static func clockIsBehind(day: Date, today: Date, now: Date, calendar: Calendar = .current) -> Bool {
        calendar.startOfDay(for: day) == calendar.startOfDay(for: today)
            && minuteIfToday(now: now, today: today, calendar: calendar) == nil
    }
}
