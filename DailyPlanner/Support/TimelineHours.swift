import Foundation

/// The visible hour range of a day timeline, in wall-clock hours.
///
/// Stored per device in `UserDefaults` under `startKey`/`endKey`; the Settings
/// screen will edit it. It's deliberately not in SwiftData, so it adds no
/// field to the synced schema.
///
/// `nonisolated` so drawing code that isn't on the main actor (`Shape`,
/// `Canvas`) can use it despite the project's MainActor default.
nonisolated struct TimelineHours: Equatable, Sendable {
    static let startKey = "timelineStartHour"
    static let endKey = "timelineEndHour"
    static let defaultStart = 6
    static let defaultEnd = 24
    static let `default` = TimelineHours(start: defaultStart, end: defaultEnd)

    /// First visible hour, 0...23.
    let start: Int
    /// Last visible hour, 1...24, always greater than `start`. 24 is the end of the day.
    let end: Int

    /// Falls back to the default range as a whole when the pair is invalid
    /// (out of bounds, or `end <= start`), rather than clamping one field,
    /// which could yield a surprising 1-hour range. This is a safety net for
    /// hand-edited or corrupt stored values; the Settings UI must only write
    /// valid pairs.
    init(start: Int, end: Int) {
        if (0...23).contains(start), (1...24).contains(end), end > start {
            self.start = start
            self.end = end
        } else {
            self.start = Self.defaultStart
            self.end = Self.defaultEnd
        }
    }

    var startMinute: Int { start * 60 }
    var endMinute: Int { end * 60 }

    /// Hours that get a labelled line, both ends included (6...24 → 19 lines).
    var hourMarks: ClosedRange<Int> { start...end }

    /// The hour in the locale's short time style, e.g. "6:00" (de_DE) or
    /// "6:00 AM" (en_US); 24 reads as midnight ("0:00" / "12:00 AM").
    ///
    /// Formatted from a fixed GMT reference instead of setting the hour on
    /// today's date: on a DST day some hours don't exist locally (02:00 on
    /// 2026-03-29 in the EU), and `Calendar.date(bySettingHour:)` would skip them.
    static func label(forHour hour: Int, locale: Locale = .current) -> String {
        let date = Date(timeIntervalSinceReferenceDate: TimeInterval(hour) * 3600)
        return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: .gmt))
    }
}
