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

    /// Now's wall-clock minute on `day`'s timeline: `minute(of: now)` when
    /// `now` falls on `day`, 1440 more when it falls on the day after (the
    /// night after midnight, which still belongs to `day` until the day
    /// start), else nil. Whether it's inside the drawn range is up to the
    /// caller. Just after midnight `now` is already tomorrow while
    /// `DayClock.today` waits for its refresh, and this keeps the now-line
    /// in the night of the day shown instead of drawing tomorrow's time on it.
    static func minute(of now: Date, on day: CalendarDay, calendar: Calendar = .current) -> Int? {
        let nowDay = CalendarDay(now, calendar: calendar)
        if nowDay == day { return minute(of: now, calendar: calendar) }
        if nowDay == day.next { return 24 * 60 + minute(of: now, calendar: calendar) }
        return nil
    }

    /// The instant at wall-clock `minute` of `day` (1440 and over are the
    /// days after): the inverse of `minute(of:on:)`. An hour a DST change
    /// skips moves on to the next that exists.
    static func instant(minute: Int, on day: CalendarDay, calendar: Calendar = .current) -> Date {
        let date = day.adding(days: minute / (24 * 60)).start(in: calendar)
        let rest = minute % (24 * 60)
        guard rest > 0 else { return date }
        return calendar.date(bySettingHour: rest / 60, minute: rest % 60, second: 0, of: date, matchingPolicy: .nextTime)
            ?? date.addingTimeInterval(TimeInterval(rest) * 60)
    }

    /// True when `day` is `today` but `now` is neither on it nor in the
    /// night after it (`minute(of:on:)`): a clock that hasn't caught up for
    /// longer, or `now` before it after a time-zone change. A plan or a move
    /// on that day is refused then, since it can't be placed against now.
    static func clockIsBehind(day: CalendarDay, today: CalendarDay, now: Date, calendar: Calendar = .current) -> Bool {
        day == today && minute(of: now, on: today, calendar: calendar) == nil
    }
}
