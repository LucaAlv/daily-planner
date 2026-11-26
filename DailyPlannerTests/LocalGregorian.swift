import Foundation

nonisolated extension Calendar {
    /// The Gregorian calendar in the machine's time zone: how the app reads
    /// an instant's date, since `CalendarDay` takes only the zone from
    /// `Calendar.current`. Fixtures build their dates with it, not with
    /// `Calendar.current`, so the tests also pass on a Mac set to the
    /// Buddhist or Japanese calendar, where year 2026 isn't 2026 CE.
    static var localGregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }
}
