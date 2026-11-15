import Foundation
import Testing

struct TimelineHoursTests {
    @Test func defaultRangeIsSixToTwentyFour() {
        #expect(TimelineHours.default.start == 6)
        #expect(TimelineHours.default.end == 24)
    }

    @Test(arguments: [(0, 24), (23, 24), (6, 7), (9, 17)])
    func validPairsAreKept(start: Int, end: Int) {
        let hours = TimelineHours(start: start, end: end)
        #expect(hours.start == start)
        #expect(hours.end == end)
    }

    @Test(arguments: [(10, 10), (12, 8), (-1, 10), (5, 25), (24, 24), (0, 0)])
    func invalidPairsFallBackToDefault(start: Int, end: Int) {
        #expect(TimelineHours(start: start, end: end) == .default)
    }

    @Test func hourMarksIncludeBothEnds() {
        let marks = TimelineHours.default.hourMarks
        #expect(marks.count == 19)
        #expect(marks.first == 6)
        #expect(marks.last == 24)
    }

    @Test func choicesKeepThePairValid() {
        let workday = TimelineHours(start: 9, end: 17)
        #expect(workday.startChoices == 0...16)
        #expect(workday.endChoices == 10...24)
        #expect(TimelineHours.default.startChoices == 0...23)
        #expect(TimelineHours(start: 23, end: 24).endChoices == 24...24)
        #expect(TimelineHours(start: 0, end: 1).startChoices == 0...0)
    }

    @Test(arguments: TimelineHours.default.startChoices)
    func everyStartChoiceIsKept(start: Int) {
        #expect(TimelineHours.default.with(start: start) == TimelineHours(start: start, end: 24))
        #expect(TimelineHours.default.with(start: start).start == start)
    }

    @Test(arguments: TimelineHours(start: 9, end: 17).endChoices)
    func everyEndChoiceIsKept(end: Int) {
        #expect(TimelineHours(start: 9, end: 17).with(end: end).end == end)
    }

    @Test func outOfRangeEditsClampInsteadOfFallingBack() {
        let workday = TimelineHours(start: 9, end: 17)
        // Past the end: the latest start that still leaves an hour.
        #expect(workday.with(start: 20) == TimelineHours(start: 16, end: 17))
        #expect(workday.with(start: -3) == TimelineHours(start: 0, end: 17))
        #expect(workday.with(end: 5) == TimelineHours(start: 9, end: 10))
        #expect(workday.with(end: 30) == TimelineHours(start: 9, end: 24))
    }

    @Test func minuteBounds() {
        #expect(TimelineHours.default.startMinute == 360)
        #expect(TimelineHours.default.endMinute == 1440)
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
        #expect(TimelineHours.endLabel(forHour: 24, locale: de) != TimelineHours.label(forHour: 0, locale: de))
        #expect(TimelineHours.endLabel(forHour: 17, locale: de) == TimelineHours.label(forHour: 17, locale: de))
    }

    @Test func labelsFollowTwelveHourLocale() {
        // en_US puts U+202F (narrow no-break space) before "PM", so compare loosely.
        let label = TimelineHours.label(forHour: 13, locale: Locale(identifier: "en_US"))
        #expect(label.contains("1:00"))
        #expect(label.contains("PM"))
    }
}

struct TimelineGeometryTests {
    let geometry = TimelineGeometry(hours: .default, pointsPerHour: 60)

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

    /// 23:30 + 60 min ends at 24:30; the range stops at 24 instead of falling
    /// back to the 6–24 default, which an end of 25 would trigger.
    @Test func rangeStopsAtMidnight() {
        #expect(workday.widened(toFit: [1410..<1470]) == TimelineHours(start: 9, end: 24))
        #expect(workday.widened(toFit: [0..<15]) == TimelineHours(start: 0, end: 17))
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

    @Test func minuteIfTodayIsNilOnAnotherDay() {
        let calendar = Calendar.current
        let today = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28))!
        let sameDay = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 14, minute: 10))!
        // Just after midnight, before `DayClock.refresh()` has moved `today`.
        let nextDay = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 0, minute: 1))!
        #expect(TimelineGeometry.minuteIfToday(now: sameDay, today: today) == 850)
        #expect(TimelineGeometry.minuteIfToday(now: nextDay, today: today) == nil)
    }

    /// E22: a plan on today needs now to be on today too.
    @Test func clockIsBehindWhenNowIsntOnToday() {
        let calendar = Calendar.current
        let today = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28))!
        let tomorrow = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29))!
        let nextDay = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 0, minute: 1))!
        let dayBefore = calendar.date(from: DateComponents(year: 2026, month: 3, day: 27, hour: 23, minute: 59))!
        let midnight = today
        let lastMinute = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 23, minute: 59))!
        #expect(TimelineGeometry.clockIsBehind(day: today, today: today, now: nextDay))
        #expect(TimelineGeometry.clockIsBehind(day: today, today: today, now: dayBefore))
        #expect(!TimelineGeometry.clockIsBehind(day: today, today: today, now: midnight))
        #expect(!TimelineGeometry.clockIsBehind(day: today, today: today, now: lastMinute))
        #expect(!TimelineGeometry.clockIsBehind(day: tomorrow, today: today, now: nextDay))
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

    @Test func visibleSpanClipsAtMidnight() {
        #expect(geometry.visibleSpan(start: 1410, minutes: 60) == 1410..<1440)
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
