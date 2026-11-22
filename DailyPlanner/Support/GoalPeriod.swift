import Foundation

/// How far ahead a goal looks: a week, a month, or a project with no period.
/// A goal can sit under one of a longer horizon only (`outranks`).
nonisolated enum Horizon: String, CaseIterable, Sendable {
    case week, month, project

    private var rank: Int {
        switch self {
        case .week: 0
        case .month: 1
        case .project: 2
        }
    }

    /// Longer than `other`, so a goal of this horizon can be its parent.
    func outranks(_ other: Horizon) -> Bool { rank > other.rank }

    /// "Week", "Month", "Project".
    var title: String {
        switch self {
        case .week: "Week"
        case .month: "Month"
        case .project: "Project"
        }
    }
}

/// The weekday the evening session also sets the week's goals on, as
/// `Calendar`'s weekday (1 is Sunday). The **goal week** starts the day after
/// it: Monday to Sunday by default. Per device, like the evening start.
nonisolated struct PlanningDay: Equatable, Sendable {
    static let key = "goalPlanningWeekday"
    static let `default` = PlanningDay(weekday: 1)

    /// 1...7; anything else reads as Sunday.
    let weekday: Int

    init(weekday: Int) {
        self.weekday = (1...7).contains(weekday) ? weekday : 1
    }

    static func stored(in defaults: UserDefaults = .standard) -> PlanningDay {
        // `integer(forKey:)` is 0 when unset, which the init reads as Sunday.
        PlanningDay(weekday: defaults.integer(forKey: key))
    }

    /// The goal week's first weekday.
    var firstWeekday: Int { weekday % 7 + 1 }
}

/// The Weekly Goals setting: the planning day, and whether the evening session
/// sets the week's goals at all. Off keeps the planning day, since the goal
/// week still runs from it. Per device, like the evening start, and applied
/// to Plan with it (`PlanActivation`).
nonisolated struct WeeklyPlanning: Equatable, Sendable {
    /// True when the weekly session is off. Stored this way round so no
    /// stored value reads as on.
    static let offKey = "goalPlanningOff"
    static let `default` = WeeklyPlanning(planningDay: .default, isOn: true)

    var planningDay: PlanningDay
    var isOn: Bool

    static func stored(in defaults: UserDefaults = .standard) -> WeeklyPlanning {
        WeeklyPlanning(planningDay: .stored(in: defaults), isOn: !defaults.bool(forKey: offKey))
    }
}

/// A calendar day kept apart from any time zone: how a goal's period start is
/// stored. A start kept as local midnight is an instant, and it lands on the
/// day before once the device moves far enough west (Monday 00:00 in Tokyo
/// is Sunday 10:00 in New York). So the date itself is stored, as noon UTC on
/// that Gregorian date, and read back as the start of the same date wherever
/// the device is now.
nonisolated enum PeriodDay {
    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// The stored form of the date `day` falls on in `calendar`'s time zone.
    static func stored(_ day: Date, calendar: Calendar = .current) -> Date {
        let parts = gregorian(in: calendar.timeZone).dateComponents([.year, .month, .day], from: day)
        return utc.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 12)) ?? day
    }

    /// The start of a stored date in `calendar`'s time zone.
    static func local(_ stored: Date, calendar: Calendar = .current) -> Date {
        let parts = utc.dateComponents([.year, .month, .day], from: stored)
        return gregorian(in: calendar.timeZone)
            .date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day)) ?? stored
    }
}

/// Goal weeks and months as half-open day ranges: which one holds a day, the
/// one after it, and which month a week counts towards. Pure.
nonisolated enum GoalPeriod {
    /// The goal week holding `day`: from the day after the planning day
    /// through the planning day.
    static func week(containing day: Date, planningDay: PlanningDay, calendar: Calendar = .current) -> Range<Date> {
        let start = calendar.startOfDay(for: day)
        let weekday = calendar.component(.weekday, from: start)
        let back = (weekday - planningDay.firstWeekday + 7) % 7
        let first = calendar.date(byAdding: .day, value: -back, to: start) ?? start
        // By calendar day, never `+ 7 * 86400`, which is wrong across DST.
        let end = calendar.date(byAdding: .day, value: 7, to: first) ?? first
        return first..<end
    }

    /// The calendar month holding `day`.
    static func month(containing day: Date, calendar: Calendar = .current) -> Range<Date> {
        guard let interval = calendar.dateInterval(of: .month, for: day) else {
            let start = calendar.startOfDay(for: day)
            return start..<start
        }
        return interval.start..<interval.end
    }

    /// The period of `horizon` holding `day`; nil for a project, which has none.
    static func period(
        of horizon: Horizon, containing day: Date, planningDay: PlanningDay, calendar: Calendar = .current
    ) -> Range<Date>? {
        switch horizon {
        case .week: week(containing: day, planningDay: planningDay, calendar: calendar)
        case .month: month(containing: day, calendar: calendar)
        case .project: nil
        }
    }

    /// The period right after `period`: the one holding its end.
    static func next(
        after period: Range<Date>, horizon: Horizon, planningDay: PlanningDay, calendar: Calendar = .current
    ) -> Range<Date>? {
        self.period(of: horizon, containing: period.upperBound, planningDay: planningDay, calendar: calendar)
    }

    /// The month a goal week counts towards: the one holding most of its
    /// days, which is the month of its fourth day. The week of Monday 30
    /// November belongs to December; the week of Monday 26 October stays
    /// October's.
    static func month(ofWeek week: Range<Date>, calendar: Calendar = .current) -> Range<Date> {
        let fourth = calendar.date(byAdding: .day, value: 3, to: week.lowerBound) ?? week.lowerBound
        return month(containing: fourth, calendar: calendar)
    }

    /// "16 – 22 Nov", "30 Nov – 6 Dec" for a week; "November 2026" for a month.
    static func label(
        for period: Range<Date>, horizon: Horizon, calendar: Calendar = .current,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        switch horizon {
        case .project:
            return ""
        case .month:
            style = style.month(.wide).year()
            return period.lowerBound.formatted(style)
        case .week:
            let last = calendar.date(byAdding: .day, value: -1, to: period.upperBound) ?? period.lowerBound
            let sameMonth = calendar.isDate(period.lowerBound, equalTo: last, toGranularity: .month)
            let dayMonth = style.day().month(.abbreviated)
            let first = sameMonth ? period.lowerBound.formatted(style.day()) : period.lowerBound.formatted(dayMonth)
            return "\(first) – \(last.formatted(dayMonth))"
        }
    }
}
