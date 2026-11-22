import Foundation

/// Days kept in UserDefaults, per device: the day the morning gate last fired
/// and the planned day whose evening session ended with Done. Each is stored
/// as its `CalendarDay` number, `none` when there's no day, so a time zone
/// change can't move it to another date.
///
/// Builds before `CalendarDay` kept the day's local midnight as reference-date
/// seconds (a `Double`, 0 for none) under another key. `migrate` reads those
/// once, at launch, in the zone they were most likely written in.
nonisolated enum StoredDay {
    static let morningGateKey = "morningGateDayNumber"
    static let planSessionEndedKey = "planSessionEndedOnDay"

    /// The older keys, with the key each moved to.
    static let legacyKeys = [
        (legacy: "morningGateDay", key: morningGateKey),
        (legacy: "planSessionEndedOn", key: planSessionEndedKey),
    ]

    /// No day stored: the `@AppStorage` default.
    static let none = Int.min

    static func day(_ number: Int) -> CalendarDay? {
        number == none ? nil : CalendarDay(number: number)
    }

    static func number(_ day: CalendarDay?) -> Int {
        day?.number ?? none
    }

    /// Moves each older key's day to its new key, unless the new key is
    /// already set, and removes the older key. Safe to run on every launch.
    static func migrate(in defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        for (legacy, key) in legacyKeys {
            guard defaults.object(forKey: legacy) != nil else { continue }
            let seconds = defaults.double(forKey: legacy)
            if defaults.object(forKey: key) == nil, seconds != 0 {
                let date = Date(timeIntervalSinceReferenceDate: seconds)
                defaults.set(CalendarDay(date, calendar: calendar).number, forKey: key)
            }
            defaults.removeObject(forKey: legacy)
        }
    }
}
