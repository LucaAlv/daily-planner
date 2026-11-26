import Foundation
import Testing

@Suite("Calendar day")
struct CalendarDayTests {
    func calendar(_ zone: String, _ identifier: Calendar.Identifier = .gregorian) -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    func instant(_ zone: String, _ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) -> Date {
        calendar(zone).date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: Numbering

    @Test func dayZeroIsTheFirstOf2001() {
        let day = CalendarDay(year: 2001, month: 1, day: 1)
        #expect(day.number == 0)
        #expect(day.weekday == 2) // Monday
        #expect(CalendarDay(year: 2000, month: 12, day: 31).number == -1)
        #expect(CalendarDay(year: 2000, month: 12, day: 31).weekday == 1) // Sunday
    }

    @Test func partsRoundTrip() {
        let day = CalendarDay(year: 2026, month: 11, day: 24)
        #expect((day.year, day.month, day.day) == (2026, 11, 24))
        #expect(day.weekday == 3) // Tuesday
        #expect(day.description == "2026-11-24")
        #expect(CalendarDay(number: day.number) == day)
    }

    @Test func leapYears() {
        let feb28 = CalendarDay(year: 2028, month: 2, day: 28)
        #expect(feb28.next == CalendarDay(year: 2028, month: 2, day: 29))
        #expect(feb28.adding(days: 2) == CalendarDay(year: 2028, month: 3, day: 1))
        // 2100 is not a leap year, 2000 was.
        #expect(CalendarDay(year: 2100, month: 2, day: 28).next == CalendarDay(year: 2100, month: 3, day: 1))
        #expect(CalendarDay(year: 2000, month: 2, day: 28).next == CalendarDay(year: 2000, month: 2, day: 29))
    }

    @Test func weekdaysCycleForEveryDayOfAWeek() {
        let monday = CalendarDay(year: 2026, month: 11, day: 23)
        #expect((0..<7).map { monday.adding(days: $0).weekday } == [2, 3, 4, 5, 6, 7, 1])
        // Far before the epoch too.
        let old = CalendarDay(year: 1990, month: 1, day: 1)
        #expect(old.weekday == 2)
        #expect(old.adding(days: -1).weekday == 1)
    }

    @Test func distanceAndOrder() {
        let a = CalendarDay(year: 2026, month: 11, day: 24)
        let b = CalendarDay(year: 2026, month: 12, day: 3)
        #expect(a.distance(to: b) == 9)
        #expect(b.distance(to: a) == -9)
        #expect(a < b)
        #expect(a.previous < a)
    }

    @Test func months() {
        let day = CalendarDay(year: 2026, month: 11, day: 24)
        #expect(day.firstOfMonth == CalendarDay(year: 2026, month: 11, day: 1))
        #expect(day.firstOfMonth(adding: 1) == CalendarDay(year: 2026, month: 12, day: 1))
        #expect(day.firstOfMonth(adding: 2) == CalendarDay(year: 2027, month: 1, day: 1))
        #expect(day.firstOfMonth(adding: -11) == CalendarDay(year: 2025, month: 12, day: 1))
    }

    // MARK: From an instant

    @Test func anInstantIsTheDateItFallsOnInTheZone() {
        // 23:30 in Berlin on Monday is still Monday there, but Tuesday in Tokyo.
        let late = instant("Europe/Berlin", 2026, 11, 23, hour: 23, minute: 30)
        #expect(CalendarDay(late, calendar: calendar("Europe/Berlin")) == CalendarDay(year: 2026, month: 11, day: 23))
        #expect(CalendarDay(late, calendar: calendar("Asia/Tokyo")) == CalendarDay(year: 2026, month: 11, day: 24))
        #expect(CalendarDay(late, calendar: calendar("America/New_York")) == CalendarDay(year: 2026, month: 11, day: 23))
    }

    @Test func zonesAtTheEdgesOfTheDateLine() {
        // Noon UTC is already the next day at UTC+13 and +14.
        let noonUTC = instant("UTC", 2026, 11, 23, hour: 12)
        #expect(CalendarDay(noonUTC, calendar: calendar("Pacific/Auckland")) == CalendarDay(year: 2026, month: 11, day: 24))
        #expect(CalendarDay(noonUTC, calendar: calendar("Pacific/Kiritimati")) == CalendarDay(year: 2026, month: 11, day: 24))
        #expect(CalendarDay(noonUTC, calendar: calendar("Pacific/Pago_Pago")) == CalendarDay(year: 2026, month: 11, day: 23))
    }

    /// The zones at both ends of the clock: 00:30 on the 24th in Kiritimati
    /// (UTC+14) is the 23rd everywhere west of it, and 23:30 on the 24th in
    /// Pago Pago (UTC−11) is the 25th everywhere east of it. Whatever the
    /// machine's zone, one of the two lands on another date there, so a day
    /// read in the machine's zone instead of the calendar's fails.
    nonisolated static let edgeZones = ["Pacific/Kiritimati", "Pacific/Pago_Pago"]

    /// What the app passes is `Calendar.current`, which on a Mac set to the
    /// Buddhist or Japanese calendar isn't Gregorian: only its zone counts,
    /// one way in and the other way out.
    @Test(arguments: [Calendar.Identifier.gregorian, .buddhist, .japanese, .hebrew], edgeZones)
    func otherCalendarsGiveTheSameDay(_ identifier: Calendar.Identifier, zone: String) {
        let local = calendar(zone, identifier)
        let day = CalendarDay(year: 2026, month: 11, day: 24)
        #expect(CalendarDay(instant(zone, 2026, 11, 24, minute: 30), calendar: local) == day)
        #expect(CalendarDay(instant(zone, 2026, 11, 24, hour: 23, minute: 30), calendar: local) == day)
        #expect(day.start(in: local) == instant(zone, 2026, 11, 24))
    }

    // MARK: To an instant

    @Test func startIsLocalMidnight() {
        let day = CalendarDay(year: 2026, month: 11, day: 24)
        for zone in ["Europe/Berlin", "America/New_York", "Pacific/Auckland", "Pacific/Pago_Pago", "Asia/Kolkata"] {
            let start = day.start(in: calendar(zone))
            #expect(start == instant(zone, 2026, 11, 24))
            #expect(CalendarDay(start, calendar: calendar(zone)) == day)
        }
    }

    @Test func daysAcrossADaylightSavingChange() {
        // EU clocks go forward on Sunday 29 March 2026: a 23-hour day.
        let berlin = calendar("Europe/Berlin")
        let saturday = CalendarDay(year: 2026, month: 3, day: 28)
        let sunday = saturday.next
        let monday = sunday.next
        #expect(sunday == CalendarDay(year: 2026, month: 3, day: 29))
        #expect(monday.start(in: berlin).timeIntervalSince(sunday.start(in: berlin)) == 23 * 3600)
        // And back on 25 October: a 25-hour day.
        let october = CalendarDay(year: 2026, month: 10, day: 25)
        #expect(october.next.start(in: berlin).timeIntervalSince(october.start(in: berlin)) == 25 * 3600)
        // The last minute of the short day is still on it.
        let lateSunday = instant("Europe/Berlin", 2026, 3, 29, hour: 23, minute: 59)
        #expect(CalendarDay(lateSunday, calendar: berlin) == sunday)
    }

    @Test func aZoneWhoseMidnightIsSkipped() {
        // Santiago's clocks go from 00:00 to 01:00 on 6 September 2026.
        let santiago = calendar("America/Santiago")
        let day = CalendarDay(year: 2026, month: 9, day: 6)
        let start = day.start(in: santiago)
        #expect(CalendarDay(start, calendar: santiago) == day)
        #expect(start < day.next.start(in: santiago))
    }
}
