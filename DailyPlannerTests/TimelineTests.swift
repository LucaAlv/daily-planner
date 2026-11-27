import Foundation
import Testing

struct TimelineHoursTests {
    @Test func theDefaultDayRunsFromSixToSixTheNextMorning() {
        #expect(TimelineHours.default.start == 6)
        #expect(TimelineHours.default.end == 30)
    }

    /// Every day is a full 24 hours from the hour it starts at: 12:00 runs
    /// to noon the next day, 0:00 to midnight.
    @Test(arguments: [(0, 24), (6, 30), (12, 36), (23, 47)])
    func aDayRunsTwentyFourHoursFromItsStart(start: Int, end: Int) {
        #expect(TimelineHours.day(startingAt: start) == TimelineHours(start: start, end: end))
    }

    @Test(arguments: [-1, 24, 99])
    func anInvalidDayStartFallsBackToTheDefault(start: Int) {
        #expect(TimelineHours.day(startingAt: start) == .default)
    }

    @Test func settingsOffersEveryHourAsTheDayStart() {
        #expect(TimelineHours.dayStartChoices == 0...23)
    }

    @Test(arguments: [(0, 24), (23, 24), (6, 7), (9, 17), (6, 30), (23, 47), (0, 48)])
    func validPairsAreKept(start: Int, end: Int) {
        let hours = TimelineHours(start: start, end: end)
        #expect(hours.start == start)
        #expect(hours.end == end)
    }

    @Test(arguments: [(10, 10), (12, 8), (-1, 10), (5, 49), (48, 48), (0, 0)])
    func invalidPairsFallBackToDefault(start: Int, end: Int) {
        #expect(TimelineHours(start: start, end: end) == .default)
    }

    @Test func hourMarksIncludeBothEnds() {
        let marks = TimelineHours.default.hourMarks
        #expect(marks.count == 25)
        #expect(marks.first == 6)
        #expect(marks.last == 30)
    }

    @Test func minuteBounds() {
        #expect(TimelineHours.default.startMinute == 360)
        #expect(TimelineHours.default.endMinute == 1800)
    }

    @Test func labelsFollowTwentyFourHourLocale() {
        let de = Locale(identifier: "de_DE")
        #expect(TimelineHours.label(forHour: 6, locale: de) == "6:00")
        // 02:00 doesn't exist locally on 2026-03-29 in the EU; the label must not care.
        #expect(TimelineHours.label(forHour: 2, locale: de) == "2:00")
        #expect(TimelineHours.label(forHour: 24, locale: de) == "0:00")
    }

    @Test func endLabelNamesMidnight() {
        let de = Locale(identifier: "de_DE")
        #expect(TimelineHours.endLabel(forHour: 24, locale: de) == "Midnight")
        #expect(TimelineHours.endLabel(forHour: 17, locale: de) == TimelineHours.label(forHour: 17, locale: de))
    }

    /// Hours past midnight read as the next morning's clock time.
    @Test func hoursPastMidnightReadAsTheNextMorning() {
        let de = Locale(identifier: "de_DE")
        #expect(TimelineHours.label(forHour: 26, locale: de) == "2:00")
        #expect(TimelineHours.label(forMinute: 24 * 60 + 30, locale: de) == "0:30")
    }

    @Test func labelsFollowTwelveHourLocale() {
        // en_US puts U+202F (narrow no-break space) before "PM", so compare loosely.
        let label = TimelineHours.label(forHour: 13, locale: Locale(identifier: "en_US"))
        #expect(label.contains("1:00"))
        #expect(label.contains("PM"))
    }
}

struct TimelineGeometryTests {
    let geometry = TimelineGeometry(hours: TimelineHours(start: 6, end: 24), pointsPerHour: 60)

    @Test func contentHeightSpansTheRange() {
        #expect(geometry.contentHeight == 1080)
        #expect(TimelineGeometry(hours: TimelineHours(start: 9, end: 17), pointsPerHour: 50).contentHeight == 400)
    }

    @Test func offsetsAreRelativeToTheStartHour() {
        #expect(geometry.y(forMinute: 360) == 0)
        #expect(geometry.y(forMinute: 570) == 210)
        #expect(geometry.y(forMinute: 1440) == 1080)
    }

    @Test func offsetsAreUnclamped() {
        #expect(geometry.y(forMinute: 300) < 0)
        #expect(geometry.y(forMinute: 1440 + 30) > geometry.contentHeight)
    }

    @Test func scalesWithPointsPerHour() {
        let half = TimelineGeometry(hours: .default, pointsPerHour: 30)
        #expect(half.y(forMinute: 420) == 30)
    }

    @Test(arguments: [60.0, 75.5])
    func minutesInvertHeight(pointsPerHour: Double) {
        let scaled = TimelineGeometry(hours: .default, pointsPerHour: pointsPerHour)
        #expect(scaled.minutes(forHeight: scaled.height(forMinutes: 90)) == 90)
        #expect(scaled.minutes(forHeight: -scaled.height(forMinutes: 15)) == -15)
    }

    @Test(arguments: [60.0, 75.5])
    func minuteForYInvertsYForMinute(pointsPerHour: Double) {
        let scaled = TimelineGeometry(hours: .default, pointsPerHour: pointsPerHour)
        for minute in [360, 547, 840, 1440] {
            #expect(abs(scaled.minute(forY: scaled.y(forMinute: minute)) - Double(minute)) < 1e-9)
        }
    }

    @Test func minuteForYIsUnroundedAndUnclamped() {
        #expect(geometry.minute(forY: 187.5) == 547.5)
        // Above the first hour line: before the range start.
        #expect(geometry.minute(forY: -30) == 330)
        #expect(TimelineGeometry(hours: TimelineHours(start: 9, end: 17)).minute(forY: 0) == 540)
    }
}

struct TimelineRangeTests {
    let workday = TimelineHours(start: 9, end: 17)

    @Test func spansInsideTheRangeLeaveItUnchanged() {
        #expect(workday.widened(toFit: [540..<570, 960..<1020]) == workday)
        #expect(workday.widened(toFit: []) == workday)
    }

    @Test func rangeWidensToTheFloorAndCeilingHours() {
        // 8:30–9:00 and 16:45–17:15.
        #expect(workday.widened(toFit: [510..<540, 1005..<1035]) == TimelineHours(start: 8, end: 18))
    }

    /// A block past midnight widens the range into the next morning.
    @Test func rangeWidensPastMidnight() {
        #expect(workday.widened(toFit: [1410..<1470]) == TimelineHours(start: 9, end: 25))
        #expect(workday.widened(toFit: [0..<15]) == TimelineHours(start: 0, end: 17))
    }

    /// Two days at most: a corrupt start far past it can't reset the range
    /// to the default.
    @Test func rangeStopsAtTheEndOfTheNextDay() {
        #expect(workday.widened(toFit: [3000..<3100]) == TimelineHours(start: 9, end: 48))
    }

    @Test func minuteLabelsFollowTheLocale() {
        let de = Locale(identifier: "de_DE")
        #expect(TimelineHours.label(forMinute: 14 * 60 + 10, locale: de) == "14:10")
        #expect(TimelineHours.label(forMinute: 9 * 60 + 5, locale: de) == "9:05")
    }
}

struct TimelineNowTests {
    let geometry = TimelineGeometry(hours: .default, pointsPerHour: 60)

    /// The minute must come from wall-clock components. On 2026-03-29 in Berlin
    /// the clock jumps from 02:00 to 03:00, so 03:00 is only 2 hours after
    /// midnight, and `now - startOfDay` would give 120 instead of 180.
    @Test func minuteOfDayIsWallClockAcrossDST() {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let threeAM = berlin.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 3))!
        // The fixture really crosses the change.
        #expect(threeAM.timeIntervalSince(berlin.startOfDay(for: threeAM)) == 2 * 3600)
        #expect(TimelineGeometry.minute(of: threeAM, calendar: berlin) == 180)
    }

    /// After midnight now is still on the day before, in the next morning's
    /// hours: 00:01 is minute 1441 of the 28th.
    @Test func nowsMinuteCountsOnIntoTheNextMorning() {
        let calendar = Calendar.localGregorian
        let today = CalendarDay(year: 2026, month: 3, day: 28)
        let sameDay = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 14, minute: 10))!
        let nextDay = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 0, minute: 1))!
        let twoDaysOn = calendar.date(from: DateComponents(year: 2026, month: 3, day: 30, hour: 0, minute: 1))!
        let dayBefore = calendar.date(from: DateComponents(year: 2026, month: 3, day: 27, hour: 23, minute: 59))!
        #expect(TimelineGeometry.minute(of: sameDay, on: today) == 850)
        #expect(TimelineGeometry.minute(of: nextDay, on: today) == 1441)
        #expect(TimelineGeometry.minute(of: twoDaysOn, on: today) == nil)
        #expect(TimelineGeometry.minute(of: dayBefore, on: today) == nil)
    }

    /// E22: a plan on today needs now to be on today, or in the night after it.
    @Test func clockIsBehindWhenNowIsntOnTodayOrTheNightAfter() {
        let calendar = Calendar.localGregorian
        let today = CalendarDay(year: 2026, month: 3, day: 28)
        let tomorrow = today.next
        let nextDay = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 0, minute: 1))!
        let twoDaysOn = calendar.date(from: DateComponents(year: 2026, month: 3, day: 30, hour: 0, minute: 1))!
        let dayBefore = calendar.date(from: DateComponents(year: 2026, month: 3, day: 27, hour: 23, minute: 59))!
        let midnight = today.start(in: calendar)
        #expect(TimelineGeometry.clockIsBehind(day: today, today: today, now: twoDaysOn))
        #expect(TimelineGeometry.clockIsBehind(day: today, today: today, now: dayBefore))
        #expect(!TimelineGeometry.clockIsBehind(day: today, today: today, now: midnight))
        #expect(!TimelineGeometry.clockIsBehind(day: today, today: today, now: nextDay))
        #expect(!TimelineGeometry.clockIsBehind(day: tomorrow, today: today, now: nextDay))
    }

    /// The day whose window holds now: until the day start, the night still
    /// belongs to the day before.
    @Test(arguments: [(6, 0, 30, 28), (6, 5, 59, 28), (6, 6, 0, 29), (0, 0, 30, 29), (12, 11, 0, 28), (12, 12, 0, 29)])
    func theDayHoldingNowRollsOverAtTheDayStart(dayStart: Int, hour: Int, minute: Int, expectedDay: Int) {
        let calendar = Calendar.localGregorian
        let now = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: hour, minute: minute))!
        #expect(TimelineHours.day(startingAt: dayStart).day(containing: now, calendar: calendar)
            == CalendarDay(year: 2026, month: 3, day: expectedDay))
    }

    @Test func visibleSpanClipsToTheRange() {
        let workday = TimelineGeometry(hours: TimelineHours(start: 9, end: 17))
        #expect(workday.visibleSpan(start: 510, minutes: 60) == 540..<570)
        #expect(workday.visibleSpan(start: 1005, minutes: 30) == 1005..<1020)
        #expect(workday.visibleSpan(start: 600, minutes: 30) == 600..<630)
    }

    @Test func visibleSpanIsNilWhenFullyOutside() {
        let workday = TimelineGeometry(hours: TimelineHours(start: 9, end: 17))
        #expect(workday.visibleSpan(start: 480, minutes: 60) == nil)
        #expect(workday.visibleSpan(start: 1020, minutes: 30) == nil)
    }

    /// The default day runs on past midnight, so a late block isn't cut there.
    @Test func visibleSpanRunsOnPastMidnight() {
        #expect(geometry.visibleSpan(start: 1410, minutes: 60) == 1410..<1470)
        #expect(geometry.visibleSpan(start: 1770, minutes: 60) == 1770..<1800)
    }

    @Test func visibleSpanCountsNonPositiveDurationsAsOneMinute() {
        #expect(geometry.visibleSpan(start: 600, minutes: 0) == 600..<601)
        #expect(geometry.visibleSpan(start: 600, minutes: -15) == 600..<601)
    }

    @Test func heightScalesWithPointsPerHour() {
        #expect(geometry.height(forMinutes: 15) == 15)
        #expect(TimelineGeometry(hours: .default, pointsPerHour: 90).height(forMinutes: 40) == 60)
    }
}
