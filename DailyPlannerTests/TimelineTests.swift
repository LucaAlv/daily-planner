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
}
