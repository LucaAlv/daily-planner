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

    /// How many months New Goal offers: its anchor month (the month page's
    /// own, or the calendar month in the Goals tab) and the next two. Three
    /// is the fewest that reaches the month after next on every day: the
    /// Goals tab's third choice always is, and the month page's anchor is
    /// the calendar month or the one after it, except in a late catch-up
    /// for a month already past, where the Goals tab still reaches it. More
    /// would outrun what a monthly goal is for: a near commitment that the
    /// month page brings back when its month comes. An outcome further off
    /// fits a project until its month is near.
    static let monthsOffered = 3

    /// `month` and the `monthsOffered - 1` months after it, earliest first.
    static func monthChoices(from month: Range<CalendarDay>) -> [Range<CalendarDay>] {
        var choices = [month]
        while choices.count < monthsOffered, let last = choices.last {
            choices.append(self.month(containing: last.upperBound))
        }
        return choices
    }

    /// What the Goals tab's New Goal offers for `horizon`: the week holding
    /// `today` and the next, or the calendar month and the next two
    /// (`monthChoices`); nothing for a project.
    static func choices(
        for horizon: Horizon, today: CalendarDay, planningDay: PlanningDay
    ) -> [Range<CalendarDay>] {
        switch horizon {
        case .week:
            let week = week(containing: today, planningDay: planningDay)
            return [week, self.week(containing: week.upperBound, planningDay: planningDay)]
        case .month:
            return monthChoices(from: month(containing: today))
        case .project:
            return []
        }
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
            return firstDate.formatted(gregorianMonthStyle(calendar: calendar, locale: locale).month(.wide).year())
        case .week:
            let last = period.upperBound.previous.start(in: calendar)
            let sameMonth = calendar.isDate(firstDate, equalTo: last, toGranularity: .month)
            let dayMonth = style.day().month(.abbreviated)
            let first = sameMonth ? firstDate.formatted(style.day()) : firstDate.formatted(dayMonth)
            return "\(first) – \(last.formatted(dayMonth))"
        }
    }

    /// "December": a month's Gregorian name without the year, for copy that
    /// names the month page's month.
    static func monthName(
        of month: Range<CalendarDay>, calendar: Calendar = .current, locale: Locale = .autoupdatingCurrent
    ) -> String {
        month.lowerBound.start(in: calendar)
            .formatted(gregorianMonthStyle(calendar: calendar, locale: locale).month(.wide))
    }

    /// "a December goal", "an October goal": the month page's name for a new
    /// goal of its month. "an" before a vowel in any case or accent, since a
    /// month's name is lowercase in many languages ("an août goal").
    static func monthGoalPhrase(
        of month: Range<CalendarDay>, calendar: Calendar = .current, locale: Locale = .autoupdatingCurrent
    ) -> String {
        let name = monthName(of: month, calendar: calendar, locale: locale)
        let first = name.prefix(1).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale)
        return "\("aeiou".contains(first) && !first.isEmpty ? "an" : "a") \(name) goal"
    }

    /// One of New Goal's For entries, the choice at `index` of its list. With
    /// `relative` (the Goals tab and a goal's detail, counting from today)
    /// the first two say so: "This Month · November 2026", "Next Week ·
    /// 30 Nov – 6 Dec"; every other entry, and every entry on the month page,
    /// whose month often isn't the calendar month, is the label alone.
    static func choiceLabel(
        for period: Range<CalendarDay>, at index: Int, horizon: Horizon, relative: Bool,
        calendar: Calendar = .current, locale: Locale = .autoupdatingCurrent
    ) -> String {
        let label = label(for: period, horizon: horizon, calendar: calendar, locale: locale)
        guard relative, index < 2 else { return label }
        return "\(index == 0 ? "This" : "Next") \(horizon.title) · \(label)"
    }

    /// Formats in the Gregorian calendar, in `calendar`'s time zone: a goal
    /// month is a Gregorian month whatever the user's calendar is.
    private static func gregorianMonthStyle(calendar: Calendar, locale: Locale) -> Date.FormatStyle {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return Date.FormatStyle(locale: locale, calendar: gregorian, timeZone: calendar.timeZone)
    }
}
