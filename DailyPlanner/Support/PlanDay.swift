import Foundation

/// Which day the Plan tab plans: today or tomorrow, held as a date.
///
/// The *standard day* is today before `eveningHour` and tomorrow from then. The
/// tab follows it at launch and on each activation, but only when it changed
/// since it was last applied, so a side picked by hand survives a trip to
/// another app. The day is a date, never "the day after today": tomorrow picked
/// at 23:50 is still the same date at 00:10, now today. `clamped` keeps it on
/// today or tomorrow whatever happened meanwhile.
nonisolated enum PlanDay {
    /// When the standard day turns to tomorrow. A constant until the evening
    /// reminder gives the hour a setting.
    static let eveningHour = 18

    /// Today before `eveningHour`, else tomorrow, as a start of day.
    static func standard(now: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        guard calendar.component(.hour, from: now) >= eveningHour else { return today }
        return day(after: today, calendar: calendar)
    }

    /// The planned day after an activation: the standard day when there's no
    /// day yet or the standard day changed since `lastStandard` was applied,
    /// else `current`, clamped. The caller stores `standard(now:)` as the new
    /// `lastStandard`.
    static func resolved(current: Date?, lastStandard: Date?, now: Date, calendar: Calendar = .current) -> Date {
        let standard = standard(now: now, calendar: calendar)
        guard let current, let lastStandard, calendar.startOfDay(for: lastStandard) == standard else {
            return standard
        }
        return clamped(current, today: calendar.startOfDay(for: now), calendar: calendar)
    }

    /// `day` kept on today or tomorrow: a past day moves up to today, and one
    /// further ahead (after a time zone change) comes back to tomorrow.
    static func clamped(_ day: Date, today: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: day)
        let today = calendar.startOfDay(for: today)
        let tomorrow = Self.day(after: today, calendar: calendar)
        return min(max(start, today), tomorrow)
    }

    /// By calendar day, never `+ 86400`, which is wrong across DST.
    private static func day(after day: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: 1, to: day)!
    }
}
