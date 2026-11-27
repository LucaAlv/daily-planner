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

    let fakeNow = FakeNow(Calendar.localGregorian.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 12))!)
    /// Per-test center, so posting doesn't reach clocks in parallel tests.
    let center = NotificationCenter()
    let clock: DayClock

    init() {
        clock = DayClock(now: { [fakeNow] in fakeNow.date }, notificationCenter: center)
    }

    /// `fakeNow` moved by whole calendar days (crosses the 2026-03-29 DST change).
    func advance(days: Int = 0, hours: Int = 0) {
        let calendar = Calendar.localGregorian
        fakeNow.date = calendar.date(byAdding: DateComponents(day: days, hour: hours), to: fakeNow.date)!
    }

    /// Whether `change` invalidates a view that read `clock.today`.
    func invalidatesToday(_ change: () -> Void) -> Bool {
        let fired = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking { _ = clock.today } onChange: { fired.withLock { $0 = true } }
        change()
        return fired.withLock { $0 }
    }

    @Test func initialTodayIsTheDateOfNow() {
        #expect(clock.today == CalendarDay(year: 2026, month: 3, day: 28))
    }

    /// The Timeline's today holds on to the evening until the day start:
    /// at 00:30 it's still yesterday, while `today` has moved on.
    @Test func theTimelinesTodayRollsOverAtTheDayStart() {
        final class Start { var hour = 6 }
        let start = Start()
        let clock = DayClock(now: { [fakeNow] in fakeNow.date }, dayStartHour: { start.hour }, notificationCenter: center)
        let saturday = CalendarDay(year: 2026, month: 3, day: 28)
        #expect(clock.timelineToday == saturday)
        let calendar = Calendar.localGregorian
        // Wall-clock times set outright: 2026-03-29 has the DST change.
        fakeNow.date = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 0, minute: 30))!
        clock.refresh()
        #expect(clock.today == saturday.next)
        #expect(clock.timelineToday == saturday)
        fakeNow.date = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 6))!
        clock.refresh()
        #expect(clock.timelineToday == saturday.next)
        start.hour = 7
        clock.refresh()
        #expect(clock.timelineToday == saturday)
    }

    @Test func refreshOnSameDayDoesNotInvalidate() {
        let before = clock.today
        advance(hours: 6)
        #expect(!invalidatesToday { clock.refresh() })
        #expect(clock.today == before)
    }

    // Value: protects=a same-date zone change reaches views that turn today into an instant
    // (Recently Completed's window), without invalidating views that read only today;
    // fails_when=refresh ignores the zone, or reassigns today on a zone change; why_new=only
    // date changes were tested; seam=calendar (non-test callers: 0, DailyPlannerApp uses the
    // default, like now); no_claim=SwiftUI rebuilding the Backlog's queries (view, not unit)
    @Test func aZoneChangeOnTheSameDateUpdatesTheZoneOnly() throws {
        final class Zone { var current = TimeZone(identifier: "America/New_York")! }
        let zone = Zone()
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = zone.current
        let noon = try #require(newYork.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: 12)))
        let clock = DayClock(
            now: { noon },
            calendar: {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = zone.current
                return calendar
            },
            notificationCenter: center
        )
        func invalidates(_ read: @escaping () -> Void, _ change: () -> Void) -> Bool {
            let fired = OSAllocatedUnfairLock(initialState: false)
            withObservationTracking { read() } onChange: { fired.withLock { $0 = true } }
            change()
            return fired.withLock { $0 }
        }

        // Same zone: nothing changes.
        #expect(!invalidates({ _ = clock.timeZone }) { clock.refresh() })

        // Noon in New York is 18:00 in Berlin: still Tuesday 24 November.
        zone.current = TimeZone(identifier: "Europe/Berlin")!
        #expect(!invalidates({ _ = clock.today }) { clock.refresh() })
        #expect(clock.today == CalendarDay(year: 2026, month: 11, day: 24))
        #expect(clock.timeZone == zone.current)

        zone.current = TimeZone(identifier: "America/New_York")!
        #expect(invalidates({ _ = clock.timeZone }) { clock.refresh() })
    }

    @Test func refreshAfterMidnightAdvancesToday() {
        advance(days: 1)
        #expect(invalidatesToday { clock.refresh() })
        #expect(clock.today == CalendarDay(fakeNow.date))
    }

    @Test func tomorrowIsTheNextCalendarDay() {
        #expect(clock.tomorrow == CalendarDay(year: 2026, month: 3, day: 29))
    }

    /// 28 → 29 March 2026 is the EU DST change: today and tomorrow step by
    /// date across it, and tomorrow's midnight is still a midnight.
    @Test func tomorrowFollowsRefreshAcrossTheDstChange() {
        let calendar = Calendar.localGregorian
        advance(days: 1)
        clock.refresh()
        #expect(clock.today == CalendarDay(year: 2026, month: 3, day: 29))
        #expect(clock.tomorrow == CalendarDay(year: 2026, month: 3, day: 30))
        #expect(calendar.dateComponents([.hour], from: clock.tomorrow.start(in: calendar)).hour == 0)
    }

    /// A fixed Europe/Berlin calendar, so the DST case means something on any
    /// machine: 29 March 2026 is 23 hours long there. The day after it starts
    /// 23 hours later, where `+ 86400` would give 30 March 01:00, and a late
    /// instant on the 29th still has the 30th as its next day.
    @Test func theNextDayStartsAtMidnightAcrossDSTInBerlin() {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let march29 = CalendarDay(year: 2026, month: 3, day: 29)
        let march30 = berlin.date(from: DateComponents(year: 2026, month: 3, day: 30))!
        #expect(march29.next.start(in: berlin) == march30)
        #expect(march30.timeIntervalSince(march29.start(in: berlin)) == 23 * 3600)
        let lateMarch29 = berlin.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 23, minute: 30))!
        #expect(CalendarDay(lateMarch29, calendar: berlin).next == CalendarDay(year: 2026, month: 3, day: 30))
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
        #expect(clock.today == CalendarDay(fakeNow.date))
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
