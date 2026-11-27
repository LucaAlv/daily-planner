import Foundation
import Testing

@Suite("Working hours")
struct WorkingHoursTests {
    @Test func defaultIsNineToSix() {
        #expect(WorkingHours.default.start == 9)
        #expect(WorkingHours.default.end == 18)
    }

    @Test(arguments: [(10, 10), (12, 8), (-1, 10), (5, 25), (24, 24)])
    func invalidPairsFallBackToTheDefault(start: Int, end: Int) {
        #expect(WorkingHours(start: start, end: end) == .default)
    }

    @Test func choicesKeepThePairValid() {
        #expect(WorkingHours.default.startChoices == 0...17)
        #expect(WorkingHours.default.endChoices == 10...24)
        #expect(WorkingHours(start: 0, end: 24).startChoices == 0...23)
        #expect(WorkingHours(start: 23, end: 24).endChoices == 24...24)
    }

    @Test func withClampsToTheChoices() {
        #expect(WorkingHours.default.with(start: 8) == WorkingHours(start: 8, end: 18))
        #expect(WorkingHours.default.with(start: 20) == WorkingHours(start: 17, end: 18))
        #expect(WorkingHours.default.with(end: 24) == WorkingHours(start: 9, end: 24))
        #expect(WorkingHours.default.with(end: 3) == WorkingHours(start: 9, end: 10))
    }

    @Test func countsTheHoursInsideTheTimeline() {
        #expect(WorkingHours.default.counted(within: .default) == 9 * 60..<18 * 60)
    }

    @Test func countsOnlyThePartTheTimelineShows() {
        let timeline = TimelineHours(start: 10, end: 16)
        #expect(WorkingHours.default.counted(within: timeline) == 10 * 60..<16 * 60)
        #expect(WorkingHours(start: 8, end: 12).counted(within: timeline) == 10 * 60..<12 * 60)
        #expect(WorkingHours(start: 14, end: 20).counted(within: timeline) == 14 * 60..<16 * 60)
    }

    /// On a day that starts after work ends, the working hours fall in the
    /// next morning, which the day runs on into.
    @Test func countsTheNextMorningOnADayThatStartsAfterWork() {
        #expect(WorkingHours.default.counted(within: .day(startingAt: 19)) == (24 + 9) * 60..<(24 + 18) * 60)
    }

    /// A day starting at noon holds 12–18 today and 9–12 tomorrow; one range
    /// counts, the longer.
    @Test func countsTheLongerPartWhenTheDayStartsDuringWork() {
        #expect(WorkingHours.default.counted(within: .day(startingAt: 12)) == 12 * 60..<18 * 60)
        #expect(WorkingHours.default.counted(within: .day(startingAt: 16)) == (24 + 9) * 60..<(24 + 16) * 60)
    }

    /// Building the overlap naively would trap on a backwards range.
    @Test(arguments: [(6, 9), (18, 24), (16, 20)])
    func hoursTheTimelineDoesntShowCountNothing(start: Int, end: Int) {
        let counted = WorkingHours(start: start, end: end).counted(within: TimelineHours(start: 10, end: 16))
        #expect(counted.isEmpty)
    }

}

/// The one-time copy at launch: a timeline someone narrowed to their working
/// day (R8's old advice) keeps counting the same free time.
@Suite("Working hours migration")
struct WorkingHoursMigrationTests {
    let defaults = UserDefaults(suiteName: "WorkingHoursMigrationTests.\(UUID().uuidString)")!

    private var stored: (start: Any?, end: Any?) {
        (defaults.object(forKey: WorkingHours.startKey), defaults.object(forKey: WorkingHours.endKey))
    }

    private func setTimeline(_ start: Int, _ end: Int) {
        defaults.set(start, forKey: TimelineHours.startKey)
        defaults.set(end, forKey: TimelineHours.legacyEndKey)
    }

    @Test func aNewInstallGetsTheDefault() {
        WorkingHours.migrate(defaults)
        #expect(stored.start as? Int == 9)
        #expect(stored.end as? Int == 18)
    }

    @Test func aTimelineLeftAtTheDefaultGetsTheDefault() {
        setTimeline(6, 24)
        WorkingHours.migrate(defaults)
        #expect(stored.start as? Int == 9)
        #expect(stored.end as? Int == 18)
    }

    @Test func aCorruptTimelineReadsAsTheDefault() {
        setTimeline(20, 8)
        WorkingHours.migrate(defaults)
        #expect(stored.start as? Int == 9)
        #expect(stored.end as? Int == 18)
    }

    @Test func aCustomTimelineIsCopied() {
        setTimeline(8, 20)
        WorkingHours.migrate(defaults)
        #expect(stored.start as? Int == 8)
        #expect(stored.end as? Int == 20)
    }

    @Test func storedWorkingHoursAreKept() {
        defaults.set(10, forKey: WorkingHours.startKey)
        defaults.set(16, forKey: WorkingHours.endKey)
        setTimeline(8, 20)
        WorkingHours.migrate(defaults)
        #expect(stored.start as? Int == 10)
        #expect(stored.end as? Int == 16)
    }

    /// The first launch writes the default, so it doesn't copy a timeline
    /// customized later.
    @Test func itRunsOnce() {
        WorkingHours.migrate(defaults)
        setTimeline(8, 20)
        WorkingHours.migrate(defaults)
        #expect(stored.start as? Int == 9)
        #expect(stored.end as? Int == 18)
    }
}
