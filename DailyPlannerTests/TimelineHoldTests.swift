import Foundation
import Testing

/// R9: Settings say 6–24, and an early block widened the range to 5–24 or
/// 3–24. 60 pt per hour, the first hour line 12 pt below the content's top.
struct TimelineHoldTests {
    typealias Request = TimelineHold.Request
    typealias Shown = TimelineHold.Shown

    let day = Date(timeIntervalSinceReferenceDate: 0)
    let nextDay = Date(timeIntervalSinceReferenceDate: 86_400)

    func request(_ start: Int, _ end: Int = 24, settings: Int? = 6, on day: Date? = nil) -> Request {
        Request(day: day ?? self.day, hours: TimelineHours(start: start, end: end), settingsStart: settings)
    }

    func settled(_ request: Request, from shown: Shown?, offset: CGFloat) -> TimelineHours {
        TimelineHold.settled(request, shown: shown, offset: offset, verticalInset: 12, pointsPerHour: 60).hours
    }

    // MARK: drawn: what the update that brings the request draws

    @Test func aBlockChangeThatMovesTheStartLaterKeepsTheStartOnScreen() {
        let shown = Shown(request(5))
        #expect(TimelineHold.drawn(request(6), shown: shown) == TimelineHours(start: 5, end: 24))
    }

    @Test func aWiderRangeANewEndASettingsChangeAndANewDayAreDrawnAtOnce() {
        let shown = Shown(request(5))
        #expect(TimelineHold.drawn(request(4), shown: shown) == TimelineHours(start: 4, end: 24))
        #expect(TimelineHold.drawn(request(5, 22), shown: shown) == TimelineHours(start: 5, end: 22))
        #expect(TimelineHold.drawn(request(6, settings: 7), shown: shown) == TimelineHours(start: 6, end: 24))
        #expect(TimelineHold.drawn(request(6, on: nextDay), shown: shown) == TimelineHours(start: 6, end: 24))
    }

    @Test func aHeldStartTakesTheNewEnd() {
        let held = Shown(request: request(6), hours: TimelineHours(start: 5, end: 24))
        #expect(TimelineHold.drawn(request(6, 22), shown: held) == TimelineHours(start: 5, end: 22))
    }

    @Test func nothingShownOrNoSettingsRangeDrawsTheRequest() {
        #expect(TimelineHold.drawn(request(6), shown: nil) == TimelineHours(start: 6, end: 24))
        #expect(TimelineHold.drawn(request(6, settings: nil), shown: Shown(request(5, settings: nil))) == TimelineHours(start: 6, end: 24))
    }

    // MARK: settled: what stays once the request changed or scrolling stopped

    @Test func aLostHourStillOnScreenIsKept() {
        let shown = Shown(request(5))
        // At the top, as after dragging the 5:00 block down.
        #expect(settled(request(6), from: shown, offset: 0) == TimelineHours(start: 5, end: 24))
        // The hour's line is above the top, but 11 pt of the hour still shows.
        #expect(settled(request(6), from: shown, offset: 60) == TimelineHours(start: 5, end: 24))
    }

    @Test func aLostHourWhollyAboveTheTopGoes() {
        let shown = Shown(request(5))
        #expect(settled(request(6), from: shown, offset: 72) == TimelineHours(start: 6, end: 24))
        #expect(settled(request(6), from: shown, offset: 71.6) == TimelineHours(start: 6, end: 24))  // within half a point
        #expect(settled(request(6), from: shown, offset: 400) == TimelineHours(start: 6, end: 24))
    }

    @Test func onlyTheHoursStillOnScreenAreKept() {
        // 3:00–6:00 lost, scrolled 1.5 hours past the first line: 3:00–4:00 is gone, 4:00–6:00 stays.
        #expect(settled(request(6), from: Shown(request(3)), offset: 102) == TimelineHours(start: 4, end: 24))
    }

    @Test func aHeldStartLetsGoOnceScrolledAway() {
        let held = TimelineHold.settled(request(6), shown: Shown(request(5)), offset: 0, verticalInset: 12, pointsPerHour: 60)
        #expect(held.hours == TimelineHours(start: 5, end: 24))
        // Scrolling stops: asked again with the same request.
        #expect(settled(request(6), from: held, offset: 30) == TimelineHours(start: 5, end: 24))
        #expect(settled(request(6), from: held, offset: 90) == TimelineHours(start: 6, end: 24))
    }

    @Test func aSecondShrinkKeepsTheHeldStart() {
        let held = Shown(request: request(5), hours: TimelineHours(start: 4, end: 24))
        #expect(settled(request(6), from: held, offset: 0) == TimelineHours(start: 4, end: 24))
    }

    @Test func aBlockBackInTheHeldHoursEndsTheHold() {
        let held = Shown(request: request(6), hours: TimelineHours(start: 5, end: 24))
        #expect(settled(request(5), from: held, offset: 0) == TimelineHours(start: 5, end: 24))
        #expect(TimelineHold.settled(request(5), shown: held, offset: 0, verticalInset: 12, pointsPerHour: 60) == Shown(request(5)))
    }

    @Test func aSettingsChangeOrANewDayIsNeverHeld() {
        let shown = Shown(request(5))
        #expect(settled(request(6, settings: 7), from: shown, offset: 0) == TimelineHours(start: 6, end: 24))
        #expect(settled(request(6, on: nextDay), from: shown, offset: 0) == TimelineHours(start: 6, end: 24))
    }

    @Test func blockChangesKeepTheDayAndTheSettingsStart() {
        #expect(TimelineHold.isBlockChange(from: request(5), to: request(6)))
        // A new Settings end isn't a new start.
        #expect(TimelineHold.isBlockChange(from: request(5), to: request(5, 22)))
        #expect(!TimelineHold.isBlockChange(from: request(5), to: request(6, settings: 7)))
        #expect(!TimelineHold.isBlockChange(from: request(5), to: request(6, on: nextDay)))
        #expect(!TimelineHold.isBlockChange(from: request(5, settings: nil), to: request(6, settings: nil)))
    }
}
