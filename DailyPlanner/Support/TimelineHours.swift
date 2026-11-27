import Foundation

/// The hour range a day timeline draws, in wall-clock hours of its day,
/// where 24 is the next midnight and later hours are the next morning.
///
/// A day is the 24 hours from its **day start** (`day(startingAt:)`), set in
/// Settings: 06:00 to 06:00 the next morning by default, so a block after
/// midnight still belongs to the evening it's part of (its `startMinute` is
/// 1440 or more). Drawn ranges can be wider (`widened(toFit:)`), up to the
/// end of the next day.
///
/// The day start is stored per device in `UserDefaults` under `startKey` and
/// edited in Settings. It's deliberately not in SwiftData, so it adds no
/// field to the synced schema.
///
/// `nonisolated` so drawing code that isn't on the main actor (`Shape`,
/// `Canvas`) can use it despite the project's MainActor default.
nonisolated struct TimelineHours: Equatable, Sendable {
    static let startKey = "timelineStartHour"
    /// Where builds before the 24-hour day kept the range's end hour. Read
    /// only by `WorkingHours.migrate`.
    static let legacyEndKey = "timelineEndHour"
    static let defaultStart = 6
    static let `default` = day(startingAt: defaultStart)

    /// The latest hour any range reaches: the end of the day after.
    static let latestHour = 48
    /// `latestHour` in minutes, the latest a block on a day may end.
    static let latestMinute = latestHour * 60

    /// The day starts Settings offers: any hour.
    static let dayStartChoices = 0...23

    /// First drawn hour, 0...47.
    let start: Int
    /// Last drawn hour, 1...48, always greater than `start`.
    let end: Int

    /// Falls back to the default day as a whole when the pair is invalid
    /// (out of bounds, or `end <= start`), rather than clamping one field.
    /// This is a safety net for corrupt values.
    init(start: Int, end: Int) {
        if (0..<Self.latestHour).contains(start), (1...Self.latestHour).contains(end), end > start {
            self.start = start
            self.end = end
        } else {
            self.start = Self.defaultStart
            self.end = Self.defaultStart + 24
        }
    }

    /// The day that starts at `hour` (0...23) and runs 24 hours, into the next
    /// morning; the default day for any other hour.
    static func day(startingAt hour: Int) -> TimelineHours {
        let start = dayStartChoices.contains(hour) ? hour : defaultStart
        return TimelineHours(start: start, end: start + 24)
    }

    /// The day `defaults` holds the start of.
    static func stored(in defaults: UserDefaults = .standard) -> TimelineHours {
        day(startingAt: defaults.object(forKey: startKey) as? Int ?? defaultStart)
    }

    /// The day whose 24 hours hold `date`: its own date from the day start
    /// on, the day before until then (00:30 on a day starting at 6:00 is
    /// still the evening before).
    func day(containing date: Date, calendar: Calendar = .current) -> CalendarDay {
        let day = CalendarDay(date, calendar: calendar)
        return TimelineGeometry.minute(of: date, calendar: calendar) < startMinute ? day.adding(days: -1) : day
    }

    var startMinute: Int { start * 60 }
    var endMinute: Int { end * 60 }

    /// Hours that get a labelled line, both ends included (6...30 → 25 lines).
    var hourMarks: ClosedRange<Int> { start...end }

    /// This range widened to the whole hours around `spans` (wall-clock
    /// minutes of its day), so no block falls outside the timeline. The
    /// stored Settings day is untouched.
    ///
    /// Clamped to `0...latestHour` before building the range: a corrupt span
    /// past it would otherwise reset the whole range to the default.
    func widened(toFit spans: [Range<Int>]) -> TimelineHours {
        var start = self.start
        var end = self.end
        for span in spans {
            start = min(start, Int((Double(span.lowerBound) / 60).rounded(.down)))
            end = max(end, Int((Double(span.upperBound) / 60).rounded(.up)))
        }
        return TimelineHours(
            start: min(max(start, 0), Self.latestHour - 1), end: min(max(end, 1), Self.latestHour)
        )
    }

    /// The hour in the locale's short time style, e.g. "6:00" (de_DE) or
    /// "6:00 AM" (en_US); 24 reads as midnight ("0:00" / "12:00 AM") and later
    /// hours as the next morning's.
    static func label(forHour hour: Int, locale: Locale = .current) -> String {
        label(forMinute: hour * 60, locale: locale)
    }

    /// An end hour as Settings lists it: like `label(forHour:)`, except 24 is
    /// "Midnight", so a range ending there doesn't read "Ends 0:00".
    static func endLabel(forHour hour: Int, locale: Locale = .current) -> String {
        hour == 24 ? "Midnight" : label(forHour: hour, locale: locale)
    }

    /// A wall-clock minute of the day in the locale's short time style,
    /// e.g. "14:10" (de_DE) or "2:10 PM" (en_US); past midnight it reads as
    /// the next morning's clock ("0:30" for 1470).
    ///
    /// Formatted from a fixed GMT reference instead of setting the time on
    /// today's date: on a DST day some hours don't exist locally (02:00 on
    /// 2026-03-29 in the EU), and `Calendar.date(bySettingHour:)` would skip them.
    static func label(forMinute minute: Int, locale: Locale = .current) -> String {
        let date = Date(timeIntervalSinceReferenceDate: TimeInterval(minute) * 60)
        return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: .gmt))
    }
}
