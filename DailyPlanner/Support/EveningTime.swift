import Foundation

/// When the evening starts, as a wall-clock minute after midnight: from then
/// Plan's standard day is tomorrow and today can be reviewed (and, with the
/// reminder, the notification fires). Any minute from 12:00 to 23:59, 18:00 by
/// default.
///
/// Stored in `UserDefaults` under `key`, edited in Settings and kept the same on
/// every device by `SettingsSync`. Like `TimelineHours` it's deliberately not in
/// SwiftData, so it adds no field to the synced schema.
///
/// The range keeps the start inside one calendar day: it's also the instant
/// Plan turns to tomorrow, and a start after midnight would make Plan open on
/// tomorrow all day. Noon keeps it clear of the morning gate, and of the DST
/// gaps, which fall at night.
///
/// `nonisolated` so the pure date rules are usable off the main actor, as
/// `TimelineHours` is.
nonisolated struct EveningTime: Equatable, Sendable {
    static let key = "eveningStartMinute"
    static let defaultMinute = 18 * 60
    /// 12:00 to 23:59, in minutes after midnight.
    static let range = (12 * 60)...(24 * 60 - 1)
    static let `default` = EveningTime(minuteOfDay: defaultMinute)

    /// Minutes after midnight, always inside `range`.
    let minuteOfDay: Int

    /// Falls back to the default when `minuteOfDay` is outside `range`, as
    /// `TimelineHours` does for a corrupt pair. This is the safety net for a
    /// stored value that's corrupt or hand-edited; what the picker writes goes
    /// through `init(date:calendar:)`, which clamps instead.
    init(minuteOfDay: Int) {
        self.minuteOfDay = Self.range.contains(minuteOfDay) ? minuteOfDay : Self.defaultMinute
    }

    /// The time of day of `date`, clamped into `range`: the picker's setter. A
    /// half-typed Mac segment ("2" on the way to "21") then lands on 12:00
    /// rather than falling back to 18:00, so it never snaps the start away.
    init(date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        minuteOfDay = min(max(minute, Self.range.lowerBound), Self.range.upperBound)
    }

    /// The stored start, or the default when nothing valid is stored.
    static func stored(in defaults: UserDefaults = .standard) -> EveningTime {
        // `integer(forKey:)` reads a missing or non-numeric value as 0, which
        // is outside the range and so falls back to the default.
        EveningTime(minuteOfDay: defaults.integer(forKey: key))
    }

    var hour: Int { minuteOfDay / 60 }
    var minute: Int { minuteOfDay % 60 }

    /// Whether `now` is at or after the start, from its hour and minute as the
    /// calendar reads them. Never elapsed seconds since midnight, which is an
    /// hour off on a DST day.
    func isEvening(now: Date, calendar: Calendar = .current) -> Bool {
        let components = calendar.dateComponents([.hour, .minute], from: now)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0) >= minuteOfDay
    }

    /// The start on `day`, as the `Date` a `DatePicker` binds to.
    func date(on day: Date, calendar: Calendar = .current) -> Date {
        calendar.date(
            bySettingHour: hour, minute: minute, second: 0, of: calendar.startOfDay(for: day),
            matchingPolicy: .nextTime
        )!
    }
}
