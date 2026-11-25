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
/// it: Monday to Sunday by default. The same on every device (`SettingsSync`),
/// since goals are filed by their week.
nonisolated struct PlanningDay: Equatable, Sendable {
    static let key = "goalPlanningWeekday"
    static let range = 1...7
    static let `default` = PlanningDay(weekday: 1)

    /// In `range`; anything else reads as Sunday.
    let weekday: Int

    init(weekday: Int) {
        self.weekday = Self.range.contains(weekday) ? weekday : 1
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
/// week still runs from it. Synced between devices like the evening start
/// (`SettingsSync`), and applied to Plan with it (`PlanActivation`).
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

/// Goal weeks and months as half-open day ranges: which one holds a day, the
/// one after it, and which month a week counts towards. Pure, and apart from
/// any time zone: a week is seven `CalendarDay`s, a month a Gregorian month.
nonisolated enum GoalPeriod {
    /// The goal week holding `day`: from the day after the planning day
    /// through the planning day.
    static func week(containing day: CalendarDay, planningDay: PlanningDay) -> Range<CalendarDay> {
        let back = (day.weekday - planningDay.firstWeekday + 7) % 7
        let first = day.adding(days: -back)
        return first..<first.adding(days: 7)
    }

    /// The Gregorian month holding `day`.
    static func month(containing day: CalendarDay) -> Range<CalendarDay> {
        day.firstOfMonth..<day.firstOfMonth(adding: 1)
    }

    /// The period of `horizon` holding `day`; nil for a project, which has none.
    static func period(
        of horizon: Horizon, containing day: CalendarDay, planningDay: PlanningDay
    ) -> Range<CalendarDay>? {
        switch horizon {
        case .week: week(containing: day, planningDay: planningDay)
        case .month: month(containing: day)
        case .project: nil
        }
    }

    /// The period right after `period`: the one holding its end.
    static func next(
        after period: Range<CalendarDay>, horizon: Horizon, planningDay: PlanningDay
    ) -> Range<CalendarDay>? {
        self.period(of: horizon, containing: period.upperBound, planningDay: planningDay)
    }

    /// The month a goal week counts towards: the one holding most of its
    /// days, which is the month of its fourth day. The week of Monday 30
    /// November belongs to December; the week of Monday 26 October stays
    /// October's.
    static func month(ofWeek week: Range<CalendarDay>) -> Range<CalendarDay> {
        month(containing: week.lowerBound.adding(days: 3))
    }

    /// "16 – 22 Nov", "30 Nov – 6 Dec" for a week; "November 2026" for a month.
    /// A week's days are formatted in `calendar`, the user's own. A month is
    /// a Gregorian month whatever `calendar` is, so its name is the Gregorian
    /// one (in `locale`'s language): the first day's month in a Hebrew or
    /// Islamic calendar would name a month that covers other days.
    static func label(
        for period: Range<CalendarDay>, horizon: Horizon, calendar: Calendar = .current,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        let firstDate = period.lowerBound.start(in: calendar)
        switch horizon {
        case .project:
            return ""
        case .month:
            var gregorian = Calendar(identifier: .gregorian)
            gregorian.timeZone = calendar.timeZone
            return firstDate.formatted(
                Date.FormatStyle(locale: locale, calendar: gregorian, timeZone: calendar.timeZone).month(.wide).year()
            )
        case .week:
            let last = period.upperBound.previous.start(in: calendar)
            let sameMonth = calendar.isDate(firstDate, equalTo: last, toGranularity: .month)
            let dayMonth = style.day().month(.abbreviated)
            let first = sameMonth ? firstDate.formatted(style.day()) : firstDate.formatted(dayMonth)
            return "\(first) – \(last.formatted(dayMonth))"
        }
    }
}
