import Foundation
import Testing

@Suite("Plan day")
struct PlanDayTests {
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

    func day(_ days: Int) -> Date {
        calendar.startOfDay(for: date(days: days, 12))
    }

    /// The standard day at `now`, with the default 18:00 start unless given.
    func standard(_ now: Date, evening: EveningTime = .default) -> Date {
        PlanDay.standard(now: now, evening: evening, calendar: calendar)
    }

    func resolved(
        current: Date?, lastStandard: Date?, now: Date, evening: EveningTime = .default
    ) -> Date {
        PlanDay.resolved(current: current, lastStandard: lastStandard, now: now, evening: evening, calendar: calendar)
    }

    /// 21:30, as the Settings example in the plan.
    let lateEvening = EveningTime(minuteOfDay: 21 * 60 + 30)

    // MARK: standard

    @Test func standardIsTodayBeforeTheEveningHourAndTomorrowFromIt() {
        #expect(standard(date(17, 59)) == day(0))
        #expect(standard(date(18, 0)) == day(1))
        #expect(standard(date(23, 59)) == day(1))
        #expect(standard(date(days: 1, 0, 40)) == day(1))
    }

    @Test func standardTurnsToTomorrowAtTheEveningStart() {
        #expect(standard(date(21, 29), evening: lateEvening) == day(0))
        #expect(standard(date(21, 30), evening: lateEvening) == day(1))
        #expect(standard(date(23, 59), evening: lateEvening) == day(1))
        // 00:10 the next day is today again, not the day after.
        #expect(standard(date(days: 1, 0, 10), evening: lateEvening) == day(1))
    }

    /// 29 March and 25 October 2026 are 23 and 25 hours long in Berlin: the
    /// start is the wall-clock minute either way.
    @Test(arguments: [(3, 28), (3, 29), (10, 24), (10, 25)] as [(Int, Int)])
    func standardTurnsAtTheEveningStartOnDSTDays(month: Int, dayOfMonth: Int) {
        func at(_ hour: Int, _ minute: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: dayOfMonth, hour: hour, minute: minute))!
        }
        let today = calendar.startOfDay(for: at(12, 0))
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        #expect(standard(at(21, 29), evening: lateEvening) == today)
        #expect(standard(at(21, 30), evening: lateEvening) == tomorrow)
    }

    /// 29 March 2026 is 23 hours long in Berlin.
    @Test func standardAddsCalendarDaysAcrossDST() {
        let march28 = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 18))!
        let march29 = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 18))!
        let expected28 = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29))!
        let expected29 = calendar.date(from: DateComponents(year: 2026, month: 3, day: 30))!
        #expect(standard(march28) == expected28)
        #expect(standard(march29) == expected29)
    }

    // MARK: resolved

    @Test func resolvedWithNoPreviousValueIsTheStandardDay() {
        #expect(resolved(current: nil, lastStandard: nil, now: date(9)) == day(0))
        #expect(resolved(current: nil, lastStandard: nil, now: date(19)) == day(1))
    }

    @Test func resolvedFollowsAChangedStandardDay() {
        // Applied today at 08:00, active again at 19:00.
        #expect(resolved(current: day(0), lastStandard: day(0), now: date(19)) == day(1))
    }

    @Test func resolvedKeepsAManualPickWhileTheStandardDayHolds() {
        // Today picked at 19:00, active again at 19:05.
        #expect(resolved(current: day(0), lastStandard: day(1), now: date(19, 5)) == day(0))
    }

    /// D4: Sunday applied at 23:59 Saturday is still Sunday at 00:40, now today.
    @Test func midnightKeepsThePlannedDay() {
        #expect(resolved(current: day(1), lastStandard: day(1), now: date(days: 1, 0, 40)) == day(1))
    }

    @Test func theNextMorningFollowsTheNewStandardDay() {
        // Last applied Saturday (today), active at 08:00 Sunday.
        #expect(resolved(current: day(0), lastStandard: day(0), now: date(days: 1, 8)) == day(1))
    }

    // MARK: resolved, with another evening start

    /// D4: tomorrow applied at 19:00 under 18:00; the start moved to 21:00 and
    /// the next activation (19:05) puts the tab back on today.
    @Test func aLaterStartTakesEffectAtTheNextActivation() {
        let later = EveningTime(minuteOfDay: 21 * 60)
        #expect(resolved(current: day(1), lastStandard: day(1), now: date(19, 5), evening: later) == day(0))
    }

    /// Today picked by hand at 19:00 under 18:00; a start moved to 18:30 leaves
    /// the standard day (tomorrow) as it was, so the pick stays.
    @Test func aHandPickSurvivesAStartThatKeepsTheStandardDay() {
        let moved = EveningTime(minuteOfDay: 18 * 60 + 30)
        #expect(resolved(current: day(0), lastStandard: day(1), now: date(19, 5), evening: moved) == day(0))
    }

    /// Today applied at 17:00 under 18:00; a start moved to 16:00 makes the
    /// standard day tomorrow, so the tab follows.
    @Test func anEarlierStartTurnsTheTabToTomorrow() {
        let earlier = EveningTime(minuteOfDay: 16 * 60)
        #expect(resolved(current: day(0), lastStandard: day(0), now: date(17, 5), evening: earlier) == day(1))
    }

    // MARK: The tap's day (D3)

    /// A reminder tap puts P on the standard day for that moment: tomorrow at
    /// the reminder minute, and today for a tap left until the next morning
    /// (never "the day after the reminder").
    @Test func theTapsDayIsTheStandardDayAtTheMomentOfTheTap() {
        #expect(standard(date(21, 30), evening: lateEvening) == day(1))
        #expect(standard(date(days: 1, 8), evening: lateEvening) == day(1))
    }

    /// R3: a tap and an activation a minute later agree, in either order.
    @Test func aTapAndAnActivationCommute() {
        let tapNow = date(21, 30)
        let activationNow = date(21, 31)
        // The tap sets P and the applied standard day to the standard day, so
        // the activation resolves to the same day.
        let tapDay = standard(tapNow, evening: lateEvening)
        #expect(resolved(current: tapDay, lastStandard: tapDay, now: activationNow, evening: lateEvening) == tapDay)
        // An activation first (hand-picked today, standard tomorrow), then the
        // tap: the tap's day is the day the activation resolved to.
        let activated = resolved(current: day(0), lastStandard: day(1), now: tapNow, evening: lateEvening)
        #expect(activated == day(0))
        #expect(tapDay == day(1))
    }

    // MARK: clamped

    @Test func clampedKeepsTodayAndTomorrow() {
        #expect(PlanDay.clamped(day(0), today: day(0), calendar: calendar) == day(0))
        #expect(PlanDay.clamped(day(1), today: day(0), calendar: calendar) == day(1))
        #expect(PlanDay.clamped(date(15), today: day(0), calendar: calendar) == day(0))
    }

    @Test func clampedMovesAPastDayUpToToday() {
        #expect(PlanDay.clamped(day(-1), today: day(0), calendar: calendar) == day(0))
    }

    @Test func clampedBringsADayFurtherAheadBackToTomorrow() {
        #expect(PlanDay.clamped(day(2), today: day(0), calendar: calendar) == day(1))
    }
}
