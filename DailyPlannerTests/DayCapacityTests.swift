import Foundation
import Testing

@Suite("Day capacity")
struct DayCapacityTests {
    let hours = TimelineHours.default  // 6–24: 1080 minutes

    @Test func noBlocksReadsNothingPlanned() {
        let capacity = DayCapacity(planned: [], hours: hours)
        #expect(capacity.label == "Nothing planned · 18h free")
        #expect(capacity.plannedMinutes == 0)
        #expect(capacity.freeMinutes == 18 * 60)
        #expect(!capacity.isOver)
        #expect(capacity.fraction == 0)
    }

    @Test func plannedAndFreeMatchTheSpecExample() {
        // 9h busy: 9:00–12:00 and 14:00–20:00.
        let busy = [9 * 60..<12 * 60, 14 * 60..<20 * 60]
        let capacity = DayCapacity(planned: [120, 60, 210], hours: hours, busy: busy)
        #expect(capacity.plannedMinutes == 390)
        #expect(capacity.freeMinutes == 9 * 60)
        #expect(capacity.label == "6h 30m planned · 9h free")
    }

    @Test func overlappingPlannedBlocksCountInFull() {
        #expect(DayCapacity(planned: [60, 60], hours: hours).plannedMinutes == 120)
    }

    /// As in `Block.clampedPlannedMinutes`, which the day summary uses.
    @Test func lengthsBelowAMinuteCountAsOne() {
        #expect(DayCapacity(planned: [60, -30, 0], hours: hours).plannedMinutes == 62)
    }

    @Test func aBlockCountsForAtMostADay() {
        #expect(DayCapacity(planned: [24 * 60], hours: hours).plannedMinutes == 24 * 60)
        #expect(DayCapacity(planned: [24 * 60 + 1], hours: hours).plannedMinutes == 24 * 60)
    }

    /// A corrupt synced `plannedMinutes` used to overflow the sum and trap the
    /// Plan tab on every launch.
    @Test func hugeLengthsDontOverflow() {
        let capacity = DayCapacity(planned: [Int.max, Int.max, Int.min, 30], hours: TimelineHours(start: 9, end: 17))
        #expect(capacity.plannedMinutes == 2 * 24 * 60 + 1 + 30)
        #expect(capacity.overMinutes == 2 * 24 * 60 + 1 + 30 - 480)
        #expect(capacity.label == "48h 31m planned · 8h free")
    }

    @Test func manyHugeBlocksDontOverflow() {
        let planned = Array(repeating: Int.max, count: 100_000)
        #expect(DayCapacity(planned: planned, hours: hours).plannedMinutes == 100_000 * 24 * 60)
    }

    /// Unreachable through `init` (the per-block clamp would need about 6×10¹⁵
    /// blocks), so the sum is tested on its own.
    @Test func saturatingSumHoldsAtTheLimits() {
        #expect([1, 2, 3].saturatingSum() == 6)
        #expect([Int]().saturatingSum() == 0)
        #expect([Int.max, 1].saturatingSum() == .max)
        #expect([Int.max, 1, -1].saturatingSum() == .max - 1)
        #expect([Int.min, -1].saturatingSum() == .min)
    }

    @Test func overlappingBusySpansAreMerged() {
        let busy = [9 * 60..<11 * 60, 10 * 60..<12 * 60, 12 * 60..<13 * 60, 9 * 60..<9 * 60 + 30]
        // 9:00–13:00 once.
        #expect(DayCapacity(planned: [], hours: hours, busy: busy).freeMinutes == 18 * 60 - 4 * 60)
    }

    @Test func busySpansAreClippedToTheRange() {
        // 5:00–7:00 keeps 6:00–7:00; 23:00–25:00 keeps 23:00–24:00.
        let busy = [5 * 60..<7 * 60, 23 * 60..<25 * 60]
        #expect(DayCapacity(planned: [], hours: hours, busy: busy).freeMinutes == 18 * 60 - 2 * 60)
    }

    @Test func busySpansOutsideTheRangeAreIgnored() {
        let busy = [0..<5 * 60, 24 * 60..<26 * 60, 3 * 60..<6 * 60]
        #expect(DayCapacity(planned: [], hours: hours, busy: busy).freeMinutes == 18 * 60)
    }

    @Test func freeIsNeverNegative() {
        let capacity = DayCapacity(planned: [], hours: TimelineHours(start: 9, end: 10), busy: [0..<1440, 0..<1440])
        #expect(capacity.freeMinutes == 0)
        #expect(capacity.label == "Nothing planned · 0m free")
    }

    @Test func isOverAndFraction() {
        let free = DayCapacity(planned: [], hours: TimelineHours(start: 9, end: 17)).freeMinutes
        #expect(free == 480)

        let half = DayCapacity(planned: [240], hours: TimelineHours(start: 9, end: 17))
        #expect(half.fraction == 0.5)
        #expect(!half.isOver)

        let exact = DayCapacity(planned: [480], hours: TimelineHours(start: 9, end: 17))
        #expect(exact.fraction == 1)
        #expect(!exact.isOver)

        let over = DayCapacity(planned: [600], hours: TimelineHours(start: 9, end: 17))
        #expect(over.fraction == 1.25)
        #expect(over.isOver)
        #expect(over.overMinutes == 120)
    }

    @Test func fractionWithNoFreeTime() {
        let none = DayCapacity(planned: [], hours: hours, busy: [0..<1440])
        #expect(none.freeMinutes == 0)
        #expect(none.fraction == 0)
        #expect(!none.isOver)

        let some = DayCapacity(planned: [30], hours: hours, busy: [0..<1440])
        #expect(some.fraction == 1)
        #expect(some.isOver)
        #expect(some.label == "30m planned · 0m free")
    }

    /// Free comes from the range it's given, so the caller passes the Settings
    /// range and not the one widened around blocks.
    @Test func freeFollowsTheGivenRange() {
        #expect(DayCapacity(planned: [], hours: TimelineHours(start: 9, end: 17)).freeMinutes == 480)
        #expect(DayCapacity(planned: [], hours: TimelineHours(start: 8, end: 17)).freeMinutes == 540)
    }

    @Test func spokenLabel() {
        #expect(DayCapacity(planned: [], hours: hours).spokenLabel == "Nothing planned, 18 hours free")
        let busy = [9 * 60..<12 * 60, 14 * 60..<20 * 60]
        #expect(
            DayCapacity(planned: [390], hours: hours, busy: busy).spokenLabel
                == "6 hours 30 minutes planned, 9 hours free"
        )
    }

    @Test func spokenLabelNamesTheOverrun() {
        let capacity = DayCapacity(planned: [570], hours: TimelineHours(start: 9, end: 17))
        #expect(capacity.spokenLabel == "9 hours 30 minutes planned, 8 hours free, 1 hour 30 minutes over")
        #expect(capacity.label == "9h 30m planned · 8h free")
    }

    // MARK: Counting from now (D10)

    @Test func fromInsideTheRangeCountsFreeTimeFromThere() {
        #expect(DayCapacity(planned: [], hours: hours, from: 14 * 60).freeMinutes == 10 * 60)
    }

    @Test func fromBeforeTheRangeCountsTheWholeRange() {
        #expect(DayCapacity(planned: [], hours: hours, from: 5 * 60).freeMinutes == 18 * 60)
    }

    @Test func fromPastTheRangeLeavesNoFreeTime() {
        let capacity = DayCapacity(planned: [30], hours: TimelineHours(start: 6, end: 17), from: 18 * 60)
        #expect(capacity.freeMinutes == 0)
        #expect(capacity.label == "30m planned · 0m free")
    }

    @Test func busyTimeBeforeFromDoesntCount() {
        let capacity = DayCapacity(planned: [], hours: hours, busy: [9 * 60..<11 * 60, 13 * 60..<15 * 60], from: 14 * 60)
        #expect(capacity.freeMinutes == 9 * 60)
    }
}
