import Foundation
import Testing

/// R9: Settings say 6–24, and an early block widened the range to 5–24 or
/// 3–24. 60 pt per hour.
struct TimelineHoldTests {
    let settings = TimelineHours(start: 6, end: 24)

    func drawn(
        _ wanted: TimelineHours, from drawn: TimelineHours, offset: CGFloat, isSettingsChange: Bool = false
    ) -> TimelineHours {
        TimelineHold.drawn(wanted, from: drawn, isSettingsChange: isSettingsChange, offset: offset, pointsPerHour: 60)
    }

    @Test func shrinkWithTheLostHourOnScreenKeepsTheOldStart() {
        // At the top, as after dragging the 5:00 block down.
        #expect(drawn(settings, from: TimelineHours(start: 5, end: 24), offset: 0) == TimelineHours(start: 5, end: 24))
        // Part of the hour still shows.
        #expect(drawn(settings, from: TimelineHours(start: 5, end: 24), offset: 59) == TimelineHours(start: 5, end: 24))
    }

    @Test func shrinkWithTheLostHourScrolledOffDrawsTheNewStart() {
        #expect(drawn(settings, from: TimelineHours(start: 5, end: 24), offset: 60) == settings)
        #expect(drawn(settings, from: TimelineHours(start: 5, end: 24), offset: 59.6) == settings)  // within half a point
        #expect(drawn(settings, from: TimelineHours(start: 5, end: 24), offset: 400) == settings)
    }

    @Test func onlyTheHoursStillOnScreenAreKept() {
        // 3:00–6:00 lost, scrolled 1.5 hours down: 3:00–4:00 is gone, 4:00–6:00 stays.
        #expect(drawn(settings, from: TimelineHours(start: 3, end: 24), offset: 90) == TimelineHours(start: 4, end: 24))
    }

    @Test func aSettingsChangeIsDrawnAtOnce() {
        #expect(drawn(settings, from: TimelineHours(start: 5, end: 24), offset: 0, isSettingsChange: true) == settings)
    }

    @Test func anEarlierOrUnchangedStartIsDrawnAsItComes() {
        let wider = TimelineHours(start: 4, end: 24)
        #expect(drawn(wider, from: TimelineHours(start: 5, end: 24), offset: 0) == wider)
        // A block placed below a held start: the held hours are back in the range.
        #expect(drawn(TimelineHours(start: 5, end: 24), from: TimelineHours(start: 5, end: 24), offset: 0) == TimelineHours(start: 5, end: 24))
    }

    @Test func aHeldStartTakesTheNewEnd() {
        #expect(drawn(TimelineHours(start: 6, end: 22), from: TimelineHours(start: 5, end: 24), offset: 0) == TimelineHours(start: 5, end: 22))
    }

    /// Asked again when scrolling stops, with the same range wanted.
    @Test func aHeldStartLetsGoOnceScrolledAway() {
        let held = TimelineHours(start: 5, end: 24)
        #expect(drawn(settings, from: held, offset: 30) == held)
        #expect(drawn(settings, from: held, offset: 75) == settings)
    }

    @Test func settingsChangesAreTheStartsOfTheSettingsRange() {
        #expect(TimelineHold.isSettingsChange(from: settings, to: TimelineHours(start: 5, end: 24)))
        // A new end doesn't move the start.
        #expect(!TimelineHold.isSettingsChange(from: settings, to: TimelineHours(start: 6, end: 22)))
        #expect(!TimelineHold.isSettingsChange(from: settings, to: settings))
        // No Settings range to tell by: never hold.
        #expect(TimelineHold.isSettingsChange(from: nil, to: nil))
    }
}
