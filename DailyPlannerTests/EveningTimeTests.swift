import Foundation
import Testing

@Suite("Evening time")
struct EveningTimeTests {
    /// Fixed, so the DST cases don't depend on the machine's time zone.
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    /// `hour:minute` on 14 November 2026 by default; 29 March and 25 October
    /// 2026 are the DST days in Berlin.
    func date(_ hour: Int, _ minute: Int = 0, month: Int = 11, day: Int = 14) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    /// An ordinary day and both DST days of 2026.
    nonisolated static let days: [(month: Int, day: Int)] = [(11, 14), (3, 29), (10, 25)]

    // MARK: Range

    @Test func theDefaultIs1800() {
        #expect(EveningTime.default.minuteOfDay == 18 * 60)
        #expect(EveningTime.default.hour == 18)
        #expect(EveningTime.default.minute == 0)
    }

    @Test func theEdgesOfTheRangeAreKept() {
        #expect(EveningTime(minuteOfDay: 12 * 60).minuteOfDay == 12 * 60)
        #expect(EveningTime(minuteOfDay: 23 * 60 + 59).minuteOfDay == 23 * 60 + 59)
    }

    @Test(arguments: [11 * 60 + 59, 24 * 60, 0, -1, Int.max, Int.min])
    func aStoredValueOutsideTheRangeReadsAsTheDefault(minute: Int) {
        #expect(EveningTime(minuteOfDay: minute) == .default)
    }

    @Test func aTimeGivesItsHourAndMinuteForATrigger() {
        let time = EveningTime(minuteOfDay: 21 * 60 + 30)
        #expect(time.hour == 21)
        #expect(time.minute == 30)
    }

    // MARK: isEvening

    /// From the hour and minute the calendar reads, so DST days (23 and 25
    /// hours long) agree with the others. Elapsed seconds since midnight would
    /// be an hour off on both.
    @Test(arguments: days)
    func theEveningStartsAtItsMinute(day: (month: Int, day: Int)) {
        let evening = EveningTime(minuteOfDay: 21 * 60 + 30)
        func isEvening(_ hour: Int, _ minute: Int) -> Bool {
            evening.isEvening(now: date(hour, minute, month: day.month, day: day.day), calendar: calendar)
        }
        #expect(!isEvening(21, 29))
        #expect(isEvening(21, 30))
        #expect(isEvening(23, 59))
        #expect(!isEvening(0, 0))
        #expect(!isEvening(0, 10))
    }

    // MARK: The picker's Date

    /// 02:30 is what a half-typed Mac segment can read: it clamps up to noon
    /// and never falls back to 18:00, which would snap the start away.
    @Test func theSetterClampsIntoTheRange() {
        #expect(EveningTime(date: date(2, 30), calendar: calendar).minuteOfDay == 12 * 60)
        #expect(EveningTime(date: date(11, 59), calendar: calendar).minuteOfDay == 12 * 60)
        #expect(EveningTime(date: date(12), calendar: calendar).minuteOfDay == 12 * 60)
        #expect(EveningTime(date: date(23, 59), calendar: calendar).minuteOfDay == 23 * 60 + 59)
        #expect(EveningTime(date: date(0, 0), calendar: calendar).minuteOfDay == 12 * 60)
    }

    @Test(arguments: days)
    func theTimeRoundTripsThroughADate(day: (month: Int, day: Int)) {
        let dayStart = calendar.startOfDay(for: date(12, month: day.month, day: day.day))
        for minute in [12 * 60, 18 * 60, 21 * 60 + 30, 23 * 60 + 59] {
            let time = EveningTime(minuteOfDay: minute)
            let picked = time.date(on: dayStart, calendar: calendar)
            #expect(calendar.startOfDay(for: picked) == dayStart)
            #expect(EveningTime(date: picked, calendar: calendar) == time)
        }
    }

    // MARK: Storage

    @Test func theStoredStartIsReadFromDefaults() throws {
        let name = "EveningTimeTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }

        #expect(EveningTime.stored(in: defaults) == .default)

        defaults.set(21 * 60 + 30, forKey: EveningTime.key)
        #expect(EveningTime.stored(in: defaults) == EveningTime(minuteOfDay: 21 * 60 + 30))

        defaults.set(3 * 60, forKey: EveningTime.key)
        #expect(EveningTime.stored(in: defaults) == .default)

        defaults.set("late", forKey: EveningTime.key)
        #expect(EveningTime.stored(in: defaults) == .default)
    }
}
