import Foundation
import Testing

/// What `RootView` does to the Plan tab's state on each event. The #37 tests
/// of `activate()` (the tab follows the standard day only when it changed)
/// live here since the logic moved out of the view, plus the evening start
/// from Settings.
@Suite("Plan activation")
struct PlanActivationTests {
    /// Fixed, so the DST cases don't depend on the machine's time zone.
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    /// Saturday 14 November 2026 at `hour:minute`, shifted by `days`.
    func date(days: Int = 0, _ hour: Int, _ minute: Int = 0) -> Date {
        let base = calendar.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: hour, minute: minute))!
        return calendar.date(byAdding: .day, value: days, to: base)!
    }

    /// Saturday 14 November 2026, shifted by `days`.
    func day(_ days: Int) -> CalendarDay {
        CalendarDay(year: 2026, month: 11, day: 14).adding(days: days)
    }

    let eighteen = EveningTime.default
    let twentyOne = EveningTime(minuteOfDay: 21 * 60)

    /// A state already applied once: P and the standard day as given, under
    /// `evening`.
    func applied(_ planDay: CalendarDay, standard: CalendarDay, evening: EveningTime = .default) -> PlanActivation {
        PlanActivation(planDay: planDay, appliedStandard: standard, appliedEvening: evening, appliedWeekly: .default)
    }

    func apply(
        _ event: PlanActivation.Event, to state: PlanActivation, stored: EveningTime = .default,
        weekly: WeeklyPlanning = .default, now: Date
    ) -> PlanActivation {
        state.applying(event, stored: stored, weekly: weekly, now: now, calendar: calendar)
    }

    // MARK: activate: the #37 contract under the default start

    @Test func theFirstActivationTakesTheStandardDay() {
        let first = PlanActivation(planDay: day(-3))
        let morning = apply(.activate, to: first, now: date(9))
        #expect(morning == applied(day(0), standard: day(0)))
        let evening = apply(.activate, to: first, now: date(19))
        #expect(evening == applied(day(1), standard: day(1)))
    }

    @Test func aHandPickSurvivesAnActivationThatKeepsTheStandardDay() {
        // Today picked at 19:00 (standard: tomorrow), active again at 19:05.
        let state = applied(day(0), standard: day(1))
        #expect(apply(.activate, to: state, now: date(19, 5)) == state)
    }

    @Test func aChangedStandardDayReplacesAHandPick() {
        // Applied at 08:00 (today), active again at 19:00.
        let state = applied(day(1), standard: day(0))
        #expect(apply(.activate, to: state, now: date(19)) == applied(day(1), standard: day(1)))
        // A pick of today at 08:00, standard unchanged by 17:59: stays.
        let picked = applied(day(0), standard: day(0))
        #expect(apply(.activate, to: picked, now: date(17, 59)) == picked)
    }

    @Test func thePlannedDayStaysOnTodayOrTomorrow() {
        // Sunday applied at 23:59 Saturday is still Sunday at 00:40, now today.
        let state = applied(day(1), standard: day(1))
        #expect(apply(.activate, to: state, now: date(days: 1, 0, 40)).planDay == day(1))
        // A day left behind by days away comes up to today.
        let stale = applied(day(-2), standard: day(-2))
        #expect(apply(.activate, to: stale, now: date(9)).planDay == day(0))
    }

    @Test func activatingTwiceChangesNothing() {
        // The Mac runs `activate()` twice on launch.
        let once = apply(.activate, to: PlanActivation(planDay: day(0)), now: date(19))
        #expect(apply(.activate, to: once, now: date(19)) == once)
    }

    // MARK: activate: another start

    @Test func activationAppliesTheStoredStart() {
        let state = applied(day(1), standard: day(1))
        let result = apply(.activate, to: state, stored: twentyOne, now: date(19, 5))
        #expect(result == applied(day(0), standard: day(0), evening: twentyOne))
    }

    // MARK: settingsClosed

    @Test func closingSettingsAppliesANewStart() {
        // Tomorrow applied at 19:00 under 18:00; the start moved to 21:00.
        let state = applied(day(1), standard: day(1))
        let result = apply(.settingsClosed, to: state, stored: twentyOne, now: date(19, 5))
        #expect(result == applied(day(0), standard: day(0), evening: twentyOne))
    }

    @Test func aNewStartThatKeepsTheStandardDayKeepsAHandPick() {
        // Today picked by hand at 19:00 under 18:00; 18:30 is still evening.
        let state = applied(day(0), standard: day(1))
        let result = apply(.settingsClosed, to: state, stored: EveningTime(minuteOfDay: 18 * 60 + 30), now: date(19, 5))
        #expect(result.planDay == day(0))
        #expect(result.appliedStandard == day(1))
        #expect(result.appliedEvening == EveningTime(minuteOfDay: 18 * 60 + 30))
    }

    @Test func anUnchangedStartChangesNothing() {
        // A hand pick, the start untouched: closing Settings leaves it.
        let state = applied(day(0), standard: day(1))
        #expect(apply(.settingsClosed, to: state, now: date(19, 5)) == state)
    }

    /// Opened at 17:55, closed at 18:05 with no change: P doesn't flip
    /// mid-use. The next activation does that, as it always has.
    @Test func anUnchangedStartIgnoresTheEveningPassingWhileSettingsWasOpen() {
        let state = applied(day(0), standard: day(0))
        #expect(apply(.settingsClosed, to: state, now: date(18, 5)) == state)
        #expect(apply(.activate, to: state, now: date(18, 5)) == applied(day(1), standard: day(1)))
    }

    @Test func closingSettingsBeforeTheFirstActivationChangesNothing() {
        let first = PlanActivation(planDay: day(0))
        #expect(apply(.settingsClosed, to: first, stored: twentyOne, now: date(19)) == first)
    }

    // MARK: tap

    @Test func aTapPutsPOnTheStandardDayAndStampsTheSession() {
        // Today picked by hand at 21:15 (standard: today under a 21:30 start);
        // the reminder tapped at 21:30.
        let twentyOneThirty = EveningTime(minuteOfDay: 21 * 60 + 30)
        let state = applied(day(0), standard: day(0), evening: twentyOneThirty)
        let result = apply(.tap, to: state, stored: twentyOneThirty, now: date(21, 30))
        #expect(result.planDay == day(1))
        #expect(result.appliedStandard == day(1))
        #expect(result.appliedEvening == twentyOneThirty)
        #expect(result.sessionOpenedAt == date(21, 30))
    }

    /// D3: a tap moves P off a side picked by hand.
    @Test func aTapMovesPOffAHandPickedToday() {
        // Tomorrow applied at 19:00, today picked by hand, tapped at 21:30.
        let state = applied(day(0), standard: day(1))
        let result = apply(.tap, to: state, now: date(21, 30))
        #expect(result.planDay == day(1))
    }

    /// A reminder left in Notification Center and tapped the next morning
    /// gets that morning's standard day.
    @Test func aStaleTapTheNextMorningGetsTodayNotTheDayAfter() {
        let state = applied(day(1), standard: day(1))
        let result = apply(.tap, to: state, now: date(days: 1, 8))
        #expect(result.planDay == day(1))
        #expect(result.appliedStandard == day(1))
    }

    @Test func activationAndSettingsClosingNeverTouchTheSession() {
        let tapped = PlanActivation(
            planDay: day(1), appliedStandard: day(1), appliedEvening: .default, sessionOpenedAt: date(21, 30)
        )
        #expect(apply(.activate, to: tapped, now: date(21, 31)).sessionOpenedAt == date(21, 30))
        #expect(apply(.settingsClosed, to: tapped, stored: twentyOne, now: date(21, 31)).sessionOpenedAt == date(21, 30))
    }

    /// R3: a tap and an activation (or Settings closing) in every order give
    /// the same P, applied standard day and applied evening start.
    @Test func tapActivationAndSettingsClosingCommute() {
        let state = applied(day(0), standard: day(1))
        let tapNow = date(21, 30)
        let laterNow = date(21, 31)

        func settled(_ events: [PlanActivation.Event]) -> PlanActivation {
            var current = state
            for event in events {
                current = apply(event, to: current, stored: twentyOne, now: event == .tap ? tapNow : laterNow)
            }
            return current
        }
        let tapFirst = settled([.tap, .activate, .settingsClosed])
        for order: [PlanActivation.Event] in [
            [.activate, .tap, .settingsClosed], [.settingsClosed, .tap, .activate], [.activate, .settingsClosed, .tap],
            [.settingsClosed, .activate, .tap], [.tap, .settingsClosed, .activate],
        ] {
            let result = settled(order)
            #expect(result.planDay == tapFirst.planDay)
            #expect(result.appliedStandard == tapFirst.appliedStandard)
            #expect(result.appliedEvening == tapFirst.appliedEvening)
        }
        #expect(tapFirst.planDay == day(1))
    }

    // MARK: The Weekly Goals setting

    let wednesday = WeeklyPlanning(planningDay: PlanningDay(weekday: 4), isOn: true)
    let off = WeeklyPlanning(planningDay: .default, isOn: false)

    /// A new planning day alone applies when Settings closes, and leaves P,
    /// the standard day and the evening start as they were, even with the
    /// evening passed meanwhile.
    @Test func settingsClosingAppliesANewPlanningDayWithoutMovingP() {
        let state = applied(day(0), standard: day(0))
        let result = apply(.settingsClosed, to: state, weekly: wednesday, now: date(19))
        #expect(result.appliedWeekly == wednesday)
        var expected = state
        expected.appliedWeekly = wednesday
        #expect(result == expected)
    }

    @Test func everyEventAppliesTheWeeklySetting() {
        let state = applied(day(0), standard: day(0))
        #expect(apply(.activate, to: state, weekly: off, now: date(9)).appliedWeekly == off)
        #expect(apply(.tap, to: state, weekly: off, now: date(19)).appliedWeekly == off)
        #expect(apply(.settingsClosed, to: state, stored: twentyOne, weekly: off, now: date(19)).appliedWeekly == off)
    }

    /// Before the first activation Settings closing applies nothing, the
    /// weekly setting included: the activation does it all.
    @Test func settingsClosingBeforeTheFirstActivationAppliesNoWeeklySetting() {
        let first = PlanActivation(planDay: day(0))
        #expect(apply(.settingsClosed, to: first, weekly: off, now: date(9)) == first)
        #expect(apply(.activate, to: first, weekly: off, now: date(9)).appliedWeekly == off)
    }

    // MARK: Order

    /// Activation and Settings closing, in either order and alone, leave the
    /// same P, standard day and evening start for the same time and stored
    /// start (the start moved to 21:00 at 19:05).
    @Test func activationAndSettingsClosingCommute() {
        let state = applied(day(1), standard: day(1))
        let now = date(19, 5)
        let activate = apply(.activate, to: state, stored: twentyOne, now: now)
        let activateThenClose = apply(.settingsClosed, to: activate, stored: twentyOne, now: now)
        let close = apply(.settingsClosed, to: state, stored: twentyOne, now: now)
        let closeThenActivate = apply(.activate, to: close, stored: twentyOne, now: now)
        #expect(activate == activateThenClose)
        #expect(activate == closeThenActivate)
        #expect(activate == close)
    }
}
