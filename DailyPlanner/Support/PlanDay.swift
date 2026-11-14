import Foundation

/// Which day the Plan tab plans: today or tomorrow, held as a date.
///
/// The *standard day* is today before the evening start (`EveningTime`, from
/// Settings) and tomorrow from then. The tab follows it at launch and on each
/// activation, but only when it changed since it was last applied, so a side
/// picked by hand survives a trip to another app. The day is a date, never "the
/// day after today": tomorrow picked at 23:50 is still the same date at 00:10,
/// now today. `clamped` keeps it on today or tomorrow whatever happened
/// meanwhile.
nonisolated enum PlanDay {
    /// Today before `evening`, else tomorrow, as a start of day. There's no
    /// default for `evening`, so no caller keeps 18:00 by accident.
    static func standard(now: Date, evening: EveningTime, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        guard evening.isEvening(now: now, calendar: calendar) else { return today }
        return day(after: today, calendar: calendar)
    }

    /// The planned day after an activation: the standard day when there's no
    /// day yet or the standard day changed since `lastStandard` was applied,
    /// else `current`, clamped. The caller stores `standard(now:evening:)` as
    /// the new `lastStandard`.
    static func resolved(
        current: Date?, lastStandard: Date?, now: Date, evening: EveningTime, calendar: Calendar = .current
    ) -> Date {
        let standard = standard(now: now, evening: evening, calendar: calendar)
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
