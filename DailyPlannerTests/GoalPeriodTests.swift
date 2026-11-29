import Foundation
import Testing

@Suite("Goal periods")
struct GoalPeriodTests {
    /// Fixed for the labels, which format in it. Deliberately not Monday
    /// first: the goal week follows the planning day, not the locale's first
    /// weekday.
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.firstWeekday = 1
        return calendar
    }()

    func day(_ month: Int, _ day: Int, year: Int = 2026) -> CalendarDay {
        CalendarDay(year: year, month: month, day: day)
    }

    func week(_ day: CalendarDay, planningDay: PlanningDay = .default) -> Range<CalendarDay> {
        GoalPeriod.week(containing: day, planningDay: planningDay)
    }

    // MARK: Planning day

    @Test func theGoalWeekStartsTheDayAfterThePlanningDay() {
        #expect(PlanningDay.default.weekday == 1)
        #expect(PlanningDay.default.firstWeekday == 2)
        #expect(PlanningDay(weekday: 7).firstWeekday == 1)
        #expect(PlanningDay(weekday: 6).firstWeekday == 7)
    }

    @Test func anOutOfRangePlanningDayReadsAsSunday() {
        #expect(PlanningDay(weekday: 0) == .default)
        #expect(PlanningDay(weekday: 8) == .default)
    }

    @Test func anUnsetPlanningDayIsSunday() throws {
        let defaults = try #require(UserDefaults(suiteName: "GoalPeriodTests.\(UUID().uuidString)"))
        #expect(PlanningDay.stored(in: defaults) == .default)
        defaults.set(5, forKey: PlanningDay.key)
        #expect(PlanningDay.stored(in: defaults) == PlanningDay(weekday: 5))
    }

    // MARK: Weeks

    @Test func aSundayPlanningDayGivesMondayToSunday() {
        // Saturday 21 November 2026.
        let range = week(day(11, 21))
        #expect(range == day(11, 16)..<day(11, 23))
        // The week's first and last days are in it; the next Monday isn't.
        #expect(week(day(11, 16)) == range)
        #expect(week(day(11, 22)) == range)
        #expect(week(day(11, 23)) == day(11, 23)..<day(11, 30))
    }

    @Test func anotherPlanningDayMovesTheWeek() {
        // Planning on Friday: Saturday to Friday.
        let friday = PlanningDay(weekday: 6)
        #expect(week(day(11, 21), planningDay: friday) == day(11, 21)..<day(11, 28))
        #expect(week(day(11, 20), planningDay: friday) == day(11, 14)..<day(11, 21))
    }

    @Test func aWeekAcrossADaylightSavingChangeIsSevenCalendarDays() {
        // EU clocks go forward on Sunday 29 March 2026. The week holds seven
        // days whatever the clocks do, though in Berlin it lasts 167 hours.
        let range = week(day(3, 25))
        #expect(range == day(3, 23)..<day(3, 30))
        #expect(range.lowerBound.distance(to: range.upperBound) == 7)
        #expect(range.upperBound.start(in: calendar).timeIntervalSince(range.lowerBound.start(in: calendar)) == 167 * 3600)
    }

    @Test func theNextWeekStartsWhereThisOneEnds() {
        let range = week(day(11, 21))
        let next = GoalPeriod.next(after: range, horizon: .week, planningDay: .default)
        #expect(next == day(11, 23)..<day(11, 30))
    }

    // MARK: Months

    @Test func aMonthIsTheCalendarMonth() {
        #expect(GoalPeriod.month(containing: day(11, 21)) == day(11, 1)..<day(12, 1))
        #expect(GoalPeriod.month(containing: day(12, 31)) == day(12, 1)..<day(1, 1, year: 2027))
    }

    @Test func theNextMonthCrossesTheYear() {
        let december = GoalPeriod.month(containing: day(12, 5))
        let next = GoalPeriod.next(after: december, horizon: .month, planningDay: .default)
        #expect(next == day(1, 1, year: 2027)..<day(2, 1, year: 2027))
    }

    // MARK: Month choices

    @Test func theMonthsOfferedAreTheAnchorAndTheNextTwo() {
        let december = GoalPeriod.month(containing: day(12, 5))
        // Crosses the year.
        #expect(GoalPeriod.monthChoices(from: december) == [
            day(12, 1)..<day(1, 1, year: 2027),
            day(1, 1, year: 2027)..<day(2, 1, year: 2027),
            day(2, 1, year: 2027)..<day(3, 1, year: 2027),
        ])
        #expect(GoalPeriod.monthChoices(from: GoalPeriod.month(containing: day(10, 1))) == [
            day(10, 1)..<day(11, 1), day(11, 1)..<day(12, 1), day(12, 1)..<day(1, 1, year: 2027),
        ])
        // Past the short month.
        let january = GoalPeriod.month(containing: day(1, 20, year: 2027))
        #expect(GoalPeriod.monthChoices(from: january) == [
            day(1, 1, year: 2027)..<day(2, 1, year: 2027),
            day(2, 1, year: 2027)..<day(3, 1, year: 2027),
            day(3, 1, year: 2027)..<day(4, 1, year: 2027),
        ])
        #expect(GoalPeriod.monthChoices(from: january).count == GoalPeriod.monthsOffered)
        #expect(GoalPeriod.monthsOffered == 3)
    }

    /// The Goals tab counts from the calendar month, so the month after next
    /// is offered on a month's first and last day alike, and on 1 January
    /// 2027, when the month page may still be December's, it reaches March.
    @Test func theGoalsTabOffersThisMonthAndTheNextTwoAndThisAndNextWeek() {
        let november = day(11, 1)..<day(12, 1)
        let december = day(12, 1)..<day(1, 1, year: 2027)
        let january = day(1, 1, year: 2027)..<day(2, 1, year: 2027)
        for today in [day(11, 1), day(11, 30)] {
            #expect(GoalPeriod.choices(for: .month, today: today, planningDay: .default) == [november, december, january])
        }
        #expect(GoalPeriod.choices(for: .month, today: day(1, 1, year: 2027), planningDay: .default) == [
            january, day(2, 1, year: 2027)..<day(3, 1, year: 2027), day(3, 1, year: 2027)..<day(4, 1, year: 2027),
        ])
        // Sunday 29 November, planning on Sunday.
        #expect(GoalPeriod.choices(for: .week, today: day(11, 29), planningDay: .default) == [
            day(11, 23)..<day(11, 30), day(11, 30)..<day(12, 7),
        ])
        #expect(GoalPeriod.choices(for: .project, today: day(11, 29), planningDay: .default).isEmpty)
    }

    @Test func aProjectHasNoPeriod() {
        #expect(GoalPeriod.period(of: .project, containing: day(11, 21), planningDay: .default) == nil)
    }

    // MARK: A week's month

    @Test func aWeekBelongsToTheMonthHoldingMostOfItsDays() {
        // Monday 30 November to Sunday 6 December: six days of December.
        #expect(GoalPeriod.month(ofWeek: week(day(11, 30))) == day(12, 1)..<day(1, 1, year: 2027))
        // Monday 26 October to Sunday 1 November: six days of October.
        #expect(GoalPeriod.month(ofWeek: week(day(10, 26))) == day(10, 1)..<day(11, 1))
        // Monday 28 September to Sunday 4 October: Thursday is 1 October.
        #expect(GoalPeriod.month(ofWeek: week(day(9, 28))) == day(10, 1)..<day(11, 1))
        // Monday 29 June to Sunday 5 July: Thursday is 2 July.
        #expect(GoalPeriod.month(ofWeek: week(day(6, 29))) == day(7, 1)..<day(8, 1))
    }

    // MARK: Horizons

    @Test func aLongerHorizonOutranksAShorterOne() {
        #expect(Horizon.month.outranks(.week))
        #expect(Horizon.project.outranks(.month))
        #expect(Horizon.project.outranks(.week))
        #expect(!Horizon.week.outranks(.week))
        #expect(!Horizon.week.outranks(.month))
        #expect(!Horizon.month.outranks(.project))
    }

    // MARK: Labels

    @Test func labelsNameTheWeekByItsDaysAndTheMonthByName() {
        let locale = Locale(identifier: "en_GB")
        #expect(GoalPeriod.label(for: week(day(11, 21)), horizon: .week, calendar: calendar, locale: locale) == "16 – 22 Nov")
        #expect(GoalPeriod.label(for: week(day(11, 30)), horizon: .week, calendar: calendar, locale: locale) == "30 Nov – 6 Dec")
        let november = GoalPeriod.month(containing: day(11, 21))
        #expect(GoalPeriod.label(for: november, horizon: .month, calendar: calendar, locale: locale) == "November 2026")
    }

    /// The Goals tab's New Goal says "This" and "Next" where that's true,
    /// then the month's name; the month page names every month.
    @Test func choiceLabelsAreRelativeForTheFirstTwoInTheGoalsTab() {
        let locale = Locale(identifier: "en_GB")
        let months = GoalPeriod.monthChoices(from: GoalPeriod.month(containing: day(11, 21)))
        func label(_ index: Int, _ period: Range<CalendarDay>, _ horizon: Horizon, relative: Bool) -> String {
            GoalPeriod.choiceLabel(
                for: period, at: index, horizon: horizon, relative: relative, calendar: calendar, locale: locale
            )
        }
        #expect(label(0, months[0], .month, relative: true) == "This Month · November 2026")
        #expect(label(1, months[1], .month, relative: true) == "Next Month · December 2026")
        #expect(label(2, months[2], .month, relative: true) == "January 2027")
        #expect(label(1, week(day(11, 30)), .week, relative: true) == "Next Week · 30 Nov – 6 Dec")
        #expect(label(0, months[1], .month, relative: false) == "December 2026")
    }

    /// The month page's copy names its month without the year.
    @Test func monthNameIsTheGregorianMonthWithoutTheYear() {
        let locale = Locale(identifier: "en_GB")
        let december = GoalPeriod.month(containing: day(12, 5))
        #expect(GoalPeriod.monthName(of: december, calendar: calendar, locale: locale) == "December")
        var hebrew = Calendar(identifier: .hebrew)
        hebrew.timeZone = calendar.timeZone
        #expect(GoalPeriod.monthName(of: december, calendar: hebrew, locale: locale) == "December")
    }

    /// The month page's "A tap starts a December goal under it": "an" before
    /// a vowel, whatever the case of the month's name in the user's language.
    @Test func monthGoalPhraseTakesAnBeforeAVowel() {
        func phrase(_ month: Int, _ locale: String) -> String {
            GoalPeriod.monthGoalPhrase(
                of: GoalPeriod.month(containing: day(month, 10)), calendar: calendar, locale: Locale(identifier: locale)
            )
        }
        #expect(phrase(12, "en_GB") == "a December goal")
        #expect(phrase(10, "en_GB") == "an October goal")
        #expect(phrase(4, "en_GB") == "an April goal")
        // Lowercase names.
        #expect(phrase(8, "fr_FR") == "an août goal")
        #expect(phrase(4, "es_ES") == "an abril goal")
        #expect(phrase(12, "es_ES") == "a diciembre goal")
    }

    /// A goal month is a Gregorian month on every device, so it's named as
    /// one even when the user's calendar has months of its own: 1 November
    /// 2026 is in Cheshvan in the Hebrew calendar, but the period is November.
    @Test func aMonthIsNamedAsTheGregorianMonthInEveryCalendar() {
        let locale = Locale(identifier: "en_GB")
        let november = GoalPeriod.month(containing: day(11, 21))
        for identifier in [Calendar.Identifier.hebrew, .islamicUmmAlQura, .japanese, .buddhist] {
            var other = Calendar(identifier: identifier)
            other.timeZone = calendar.timeZone
            #expect(
                GoalPeriod.label(for: november, horizon: .month, calendar: other, locale: locale) == "November 2026",
                "\(identifier)"
            )
        }
    }
}
