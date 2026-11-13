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

    // MARK: standard

    @Test func standardIsTodayBeforeTheEveningHourAndTomorrowFromIt() {
        #expect(PlanDay.standard(now: date(17, 59), calendar: calendar) == day(0))
        #expect(PlanDay.standard(now: date(18, 0), calendar: calendar) == day(1))
        #expect(PlanDay.standard(now: date(23, 59), calendar: calendar) == day(1))
        #expect(PlanDay.standard(now: date(days: 1, 0, 40), calendar: calendar) == day(1))
    }

    /// 29 March 2026 is 23 hours long in Berlin.
    @Test func standardAddsCalendarDaysAcrossDST() {
        let march28 = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 18))!
        let march29 = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 18))!
        let expected28 = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29))!
        let expected29 = calendar.date(from: DateComponents(year: 2026, month: 3, day: 30))!
        #expect(PlanDay.standard(now: march28, calendar: calendar) == expected28)
        #expect(PlanDay.standard(now: march29, calendar: calendar) == expected29)
    }

    // MARK: resolved

    @Test func resolvedWithNoPreviousValueIsTheStandardDay() {
        #expect(PlanDay.resolved(current: nil, lastStandard: nil, now: date(9), calendar: calendar) == day(0))
        #expect(PlanDay.resolved(current: nil, lastStandard: nil, now: date(19), calendar: calendar) == day(1))
    }

    @Test func resolvedFollowsAChangedStandardDay() {
        // Applied today at 08:00, active again at 19:00.
        let resolved = PlanDay.resolved(current: day(0), lastStandard: day(0), now: date(19), calendar: calendar)
        #expect(resolved == day(1))
    }

    @Test func resolvedKeepsAManualPickWhileTheStandardDayHolds() {
        // Today picked at 19:00, active again at 19:05.
        let resolved = PlanDay.resolved(current: day(0), lastStandard: day(1), now: date(19, 5), calendar: calendar)
        #expect(resolved == day(0))
    }

    /// D4: Sunday applied at 23:59 Saturday is still Sunday at 00:40, now today.
    @Test func midnightKeepsThePlannedDay() {
        let resolved = PlanDay.resolved(
            current: day(1), lastStandard: day(1), now: date(days: 1, 0, 40), calendar: calendar
        )
        #expect(resolved == day(1))
    }

    @Test func theNextMorningFollowsTheNewStandardDay() {
        // Last applied Saturday (today), active at 08:00 Sunday.
        let resolved = PlanDay.resolved(current: day(0), lastStandard: day(0), now: date(days: 1, 8), calendar: calendar)
        #expect(resolved == day(1))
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
