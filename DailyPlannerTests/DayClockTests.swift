import Foundation
import Observation
import os
import Testing

@Suite("Day clock")
struct DayClockTests {
    /// Stand-in for the system clock, moved by each test.
    final class FakeNow {
        var date: Date
        init(_ date: Date) { self.date = date }
    }

    let fakeNow = FakeNow(Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 12))!)
    /// Per-test center, so posting doesn't reach clocks in parallel tests.
    let center = NotificationCenter()
    let clock: DayClock

    init() {
        clock = DayClock(now: { [fakeNow] in fakeNow.date }, notificationCenter: center)
    }

    /// `fakeNow` moved by whole calendar days (crosses the 2026-03-29 DST change).
    func advance(days: Int = 0, hours: Int = 0) {
        let calendar = Calendar.current
        fakeNow.date = calendar.date(byAdding: DateComponents(day: days, hour: hours), to: fakeNow.date)!
    }

    /// Whether `change` invalidates a view that read `clock.today`.
    func invalidatesToday(_ change: () -> Void) -> Bool {
        let fired = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking { _ = clock.today } onChange: { fired.withLock { $0 = true } }
        change()
        return fired.withLock { $0 }
    }

    @Test func initialTodayIsStartOfDay() {
        #expect(clock.today == Calendar.current.startOfDay(for: fakeNow.date))
    }

    @Test func refreshOnSameDayDoesNotInvalidate() {
        let before = clock.today
        advance(hours: 6)
        #expect(!invalidatesToday { clock.refresh() })
        #expect(clock.today == before)
    }

    @Test func refreshAfterMidnightAdvancesToday() {
        advance(days: 1)
        #expect(invalidatesToday { clock.refresh() })
        #expect(clock.today == Calendar.current.startOfDay(for: fakeNow.date))
    }

    @Test func tomorrowIsTheNextCalendarDay() {
        let calendar = Calendar.current
        #expect(clock.tomorrow == calendar.date(from: DateComponents(year: 2026, month: 3, day: 29)))
    }

    /// 28 → 29 March 2026 is the EU DST change: the day after the 29th starts
    /// 23 hours after it, and 24 hours would land on the wrong instant.
    @Test func tomorrowFollowsRefreshAcrossTheDstChange() {
        let calendar = Calendar.current
        advance(days: 1)
        clock.refresh()
        #expect(clock.today == calendar.date(from: DateComponents(year: 2026, month: 3, day: 29)))
        #expect(clock.tomorrow == calendar.date(from: DateComponents(year: 2026, month: 3, day: 30)))
        #expect(calendar.dateComponents([.day, .hour], from: clock.tomorrow).hour == 0)
    }

    /// A fixed Europe/Berlin calendar, so the DST case means something on any
    /// machine: 29 March 2026 is 23 hours long there.
    @Test func dayAfterAddsACalendarDayInBerlin() {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let march28 = berlin.date(from: DateComponents(year: 2026, month: 3, day: 28))!
        let march29 = berlin.date(from: DateComponents(year: 2026, month: 3, day: 29))!
        let march30 = berlin.date(from: DateComponents(year: 2026, month: 3, day: 30))!
        // The fixture really crosses the change; `+ 86400` would give 30 March 01:00.
        #expect(march30.timeIntervalSince(march29) == 23 * 3600)
        #expect(DayClock.day(after: march28, calendar: berlin) == march29)
        #expect(DayClock.day(after: march29, calendar: berlin) == march30)
        // Any instant in the day maps to the start of the next one.
        let lateMarch29 = berlin.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 23, minute: 30))!
        #expect(DayClock.day(after: lateMarch29, calendar: berlin) == march30)
    }

    @Test func tomorrowInvalidatesWithToday() {
        let fired = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking { _ = clock.tomorrow } onChange: { fired.withLock { $0 = true } }
        advance(days: 1)
        clock.refresh()
        #expect(fired.withLock { $0 })
    }

    @Test(arguments: [Notification.Name.NSCalendarDayChanged, .NSSystemTimeZoneDidChange])
    func notificationsRefresh(name: Notification.Name) {
        advance(days: 1)
        center.post(name: name, object: nil)
        #expect(clock.today == Calendar.current.startOfDay(for: fakeNow.date))
    }

    // MARK: -clockTime (DEBUG launch argument)

    @Test func clockTimeParsesTwoDigitHoursAndMinutes() {
        #expect(DayClock.clockTime(parsing: "08:00") == 480)
        #expect(DayClock.clockTime(parsing: "23:59") == 23 * 60 + 59)
        #expect(DayClock.clockTime(parsing: "00:00") == 0)
        for refused in ["25:99", "8", "8:00", "24:00", "12:60", "", "12:3a", "12:00:00", "-1:00"] {
            #expect(DayClock.clockTime(parsing: refused) == nil, "\(refused)")
        }
    }

    /// A fixed zone, so the DST case doesn't depend on the machine's.
    func berlin() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }

    /// Reads `date` as "HH:mm:ss" on its day in `calendar`.
    func wallClock(_ date: Date, _ calendar: Calendar) -> (day: Int, hour: Int, minute: Int, second: Int) {
        let parts = calendar.dateComponents([.day, .hour, .minute, .second], from: date)
        return (parts.day!, parts.hour!, parts.minute!, parts.second!)
    }

    @Test func clockTimeKeepsTheRealSecondsAndRunsOn() {
        let calendar = berlin()
        let launch = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 12, second: 30))!
        let shift = DayClock.minutes(toClockTime: 8 * 60, from: launch, calendar: calendar)
        #expect(shift == -4 * 60)
        let atLaunch = DayClock.shifted(launch, days: 0, minutes: shift, calendar: calendar)
        #expect(wallClock(atLaunch, calendar) == (28, 8, 0, 30))
        let later = DayClock.shifted(launch.addingTimeInterval(90), days: 0, minutes: shift, calendar: calendar)
        #expect(wallClock(later, calendar) == (28, 8, 2, 0))
    }

    /// 29 March 2026 skips 02:00–03:00 in Berlin: from 01:30 to 08:00 is
    /// five and a half real hours, and the clock still reads 08:00.
    @Test func clockTimeHoldsOnADSTDay() {
        let calendar = berlin()
        let launch = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 1, minute: 30, second: 15))!
        let shift = DayClock.minutes(toClockTime: 8 * 60, from: launch, calendar: calendar)
        #expect(shift == 5 * 60 + 30)
        #expect(wallClock(DayClock.shifted(launch, days: 0, minutes: shift, calendar: calendar), calendar) == (29, 8, 0, 15))
    }

    @Test func clockTimeAddsToTheDayOffset() {
        let calendar = berlin()
        let real = calendar.date(from: DateComponents(year: 2026, month: 3, day: 27, hour: 12, second: 5))!
        let launch = DayClock.shifted(real, days: 2, minutes: 0, calendar: calendar)
        let shift = DayClock.minutes(toClockTime: 23 * 60 + 30, from: launch, calendar: calendar)
        #expect(wallClock(DayClock.shifted(real, days: 2, minutes: shift, calendar: calendar), calendar) == (29, 23, 30, 5))
    }
}
