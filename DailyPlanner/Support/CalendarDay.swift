import Foundation

/// A calendar date ("Tuesday 24 November 2026"), apart from any time zone:
/// the day a block is planned on, the day a review covers, the first day of
/// a goal's week. It reads the same in every zone, so a block planned for
/// Tuesday stays on Tuesday after a flight or on a device in another zone.
///
/// Stored as a day number: days since Monday 1 January 2001 in the proleptic
/// Gregorian calendar. Instants (`Date`) come in through `init(_:calendar:)`
/// and go out through `start(in:)`; everything between is arithmetic on the
/// number, so a DST change can't shift a day. Models store the number as an
/// `Int`, which predicates compare directly (`ADR 0003`).
nonisolated struct CalendarDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    /// Days since 2001-01-01, negative before it.
    let number: Int

    init(number: Int) {
        self.number = number
    }

    /// The date `date` falls on in `calendar`'s time zone. Only the zone is
    /// taken from `calendar`: the date is read in the Gregorian calendar, so
    /// a device set to the Japanese or Buddhist calendar gets the same day.
    init(_ date: Date, calendar: Calendar = .current) {
        let parts = Self.gregorian(in: calendar.timeZone).dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 2001, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// A Gregorian date. Out-of-range parts roll over as `Calendar` does
    /// (month 13 is January of the next year).
    init(year: Int, month: Int, day: Int) {
        let date = Self.utc.date(from: DateComponents(year: year, month: month, day: day)) ?? Self.epoch
        number = Int((date.timeIntervalSinceReferenceDate / Self.secondsPerDay).rounded(.down))
    }

    /// Its midnight in `calendar`'s time zone (the zone's first instant of the
    /// day, if a DST change skips midnight): for EventKit, `Date` formatting
    /// and the wall-clock times of timed blocks. The one way out.
    func start(in calendar: Calendar = .current) -> Date {
        let parts = components
        return Self.gregorian(in: calendar.timeZone)
            .date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day))
            ?? utcStart
    }

    /// The day `days` later (earlier when negative).
    func adding(days: Int) -> CalendarDay {
        CalendarDay(number: number + days)
    }

    /// Days from `self` to `other`: positive when `other` is later.
    func distance(to other: CalendarDay) -> Int {
        other.number - number
    }

    /// The day before and after, the most common steps.
    var previous: CalendarDay { adding(days: -1) }
    var next: CalendarDay { adding(days: 1) }

    /// `Calendar`'s numbering: 1 is Sunday, 7 Saturday. Day 0 was a Monday.
    var weekday: Int {
        ((number + 1) % 7 + 7) % 7 + 1
    }

    /// The Gregorian year, month (1–12) and day of the month (1–31). For
    /// logic only: what the user reads goes through `start(in:)` and a
    /// formatter, in their own calendar.
    var year: Int { components.year ?? 2001 }
    var month: Int { components.month ?? 1 }
    var day: Int { components.day ?? 1 }

    /// The first day of its Gregorian month.
    var firstOfMonth: CalendarDay {
        adding(days: 1 - day)
    }

    /// The first day of the Gregorian month `months` after its own.
    func firstOfMonth(adding months: Int) -> CalendarDay {
        let parts = components
        return CalendarDay(year: parts.year ?? 2001, month: (parts.month ?? 1) + months, day: 1)
    }

    static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
        lhs.number < rhs.number
    }

    /// `2026-11-24`, for logs and test failures.
    var description: String {
        let parts = components
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // MARK: Conversion

    private static let secondsPerDay: TimeInterval = 86_400
    private static let epoch = Date(timeIntervalSinceReferenceDate: 0)

    private static let utc: Calendar = gregorian(in: .gmt)

    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Midnight UTC of the day: exact, since UTC has no DST.
    private var utcStart: Date {
        Date(timeIntervalSinceReferenceDate: TimeInterval(number) * Self.secondsPerDay)
    }

    private var components: DateComponents {
        Self.utc.dateComponents([.year, .month, .day], from: utcStart)
    }
}

extension CalendarDay {
    /// Today in `calendar`'s time zone.
    static func today(now: Date = .now, calendar: Calendar = .current) -> CalendarDay {
        CalendarDay(now, calendar: calendar)
    }
}

extension CalendarDay {
    /// The day as `style` writes its local midnight in `calendar`: the date
    /// in the user's own calendar.
    func formatted(_ style: Date.FormatStyle, calendar: Calendar = .current) -> String {
        start(in: calendar).formatted(style)
    }
}
