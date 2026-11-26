import Foundation
import Testing

@Suite("Day capacity")
struct DayCapacityTests {
    let hours = 6 * 60..<24 * 60  // 1080 minutes

    @Test func noBlocksReadsNothingPlanned() {
        let capacity = DayCapacity(planned: [], counting: hours)
        #expect(capacity.label == "Nothing planned · 18h free")
        #expect(capacity.plannedMinutes == 0)
        #expect(capacity.freeMinutes == 18 * 60)
        #expect(!capacity.isOver)
        #expect(capacity.fraction == 0)
    }

    @Test func plannedAndFreeMatchTheSpecExample() {
        // 9h busy: 9:00–12:00 and 14:00–20:00.
        let busy = [9 * 60..<12 * 60, 14 * 60..<20 * 60]
        let capacity = DayCapacity(planned: [.anytime(120), .anytime(60), .anytime(210)], counting: hours, busy: busy)
        #expect(capacity.plannedMinutes == 390)
        #expect(capacity.freeMinutes == 9 * 60)
        #expect(capacity.label == "6h 30m planned · 9h free")
    }

    @Test func overlappingPlannedBlocksCountInFull() {
        #expect(DayCapacity(planned: [.anytime(60), .anytime(60)], counting: hours).plannedMinutes == 120)
    }

    /// As in `Block.clampedPlannedMinutes`, which the day summary uses.
    @Test func lengthsBelowAMinuteCountAsOne() {
        #expect(DayCapacity(planned: [.anytime(60), .anytime(-30), .anytime(0)], counting: hours).plannedMinutes == 62)
    }

    @Test func aBlockCountsForAtMostADay() {
        #expect(DayCapacity(planned: [.anytime(24 * 60)], counting: hours).plannedMinutes == 24 * 60)
        #expect(DayCapacity(planned: [.anytime(24 * 60 + 1)], counting: hours).plannedMinutes == 24 * 60)
    }

    /// A corrupt synced `plannedMinutes` used to overflow the sum and trap the
    /// Plan tab on every launch.
    @Test func hugeLengthsDontOverflow() {
        let capacity = DayCapacity(planned: [.anytime(Int.max), .anytime(Int.max), .anytime(Int.min), .anytime(30)], counting: 9 * 60..<17 * 60)
        #expect(capacity.plannedMinutes == 2 * 24 * 60 + 1 + 30)
        #expect(capacity.overMinutes == 2 * 24 * 60 + 1 + 30 - 480)
        #expect(capacity.label == "48h 31m planned · 8h free")
    }

    /// A corrupt synced start far outside the day must count nothing, not
    /// overflow clipping the span to the counted range.
    @Test func corruptStartsDontOverflow() {
        let planned: [DayCapacity.Planned] = [
            .timed(Int.min..<(Int.min + 30)), .timed((Int.max - 30)..<Int.max), .timed(Int.min..<Int.max),
        ]
        let capacity = DayCapacity(planned: planned, counting: 9 * 60..<17 * 60)
        #expect(capacity.plannedMinutes == 8 * 60)
    }

    @Test func manyHugeBlocksDontOverflow() {
        let planned = Array(repeating: DayCapacity.Planned.anytime(.max), count: 100_000)
        #expect(DayCapacity(planned: planned, counting: hours).plannedMinutes == 100_000 * 24 * 60)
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
        #expect(DayCapacity(planned: [], counting: hours, busy: busy).freeMinutes == 18 * 60 - 4 * 60)
    }

    @Test func busySpansAreClippedToTheRange() {
        // 5:00–7:00 keeps 6:00–7:00; 23:00–25:00 keeps 23:00–24:00.
        let busy = [5 * 60..<7 * 60, 23 * 60..<25 * 60]
        #expect(DayCapacity(planned: [], counting: hours, busy: busy).freeMinutes == 18 * 60 - 2 * 60)
    }

    @Test func busySpansOutsideTheRangeAreIgnored() {
        let busy = [0..<5 * 60, 24 * 60..<26 * 60, 3 * 60..<6 * 60]
        #expect(DayCapacity(planned: [], counting: hours, busy: busy).freeMinutes == 18 * 60)
    }

    @Test func freeIsNeverNegative() {
        let capacity = DayCapacity(planned: [], counting: 9 * 60..<10 * 60, busy: [0..<1440, 0..<1440])
        #expect(capacity.freeMinutes == 0)
        #expect(capacity.label == "Nothing planned · 0m free")
    }

    @Test func isOverAndFraction() {
        let free = DayCapacity(planned: [], counting: 9 * 60..<17 * 60).freeMinutes
        #expect(free == 480)

        let half = DayCapacity(planned: [.anytime(240)], counting: 9 * 60..<17 * 60)
        #expect(half.fraction == 0.5)
        #expect(!half.isOver)

        let exact = DayCapacity(planned: [.anytime(480)], counting: 9 * 60..<17 * 60)
        #expect(exact.fraction == 1)
        #expect(!exact.isOver)

        let over = DayCapacity(planned: [.anytime(600)], counting: 9 * 60..<17 * 60)
        #expect(over.fraction == 1.25)
        #expect(over.isOver)
        #expect(over.overMinutes == 120)
    }

    @Test func fractionWithNoFreeTime() {
        let none = DayCapacity(planned: [], counting: hours, busy: [0..<1440])
        #expect(none.freeMinutes == 0)
        #expect(none.fraction == 0)
        #expect(!none.isOver)

        let some = DayCapacity(planned: [.anytime(30)], counting: hours, busy: [0..<1440])
        #expect(some.fraction == 1)
        #expect(some.isOver)
        #expect(some.label == "30m planned · 0m free")
    }

    /// Free comes from the range it's given, so the caller passes the Settings
    /// range and not the one widened around blocks.
    @Test func freeFollowsTheGivenRange() {
        #expect(DayCapacity(planned: [], counting: 9 * 60..<17 * 60).freeMinutes == 480)
        #expect(DayCapacity(planned: [], counting: 8 * 60..<17 * 60).freeMinutes == 540)
    }

    @Test func spokenLabel() {
        #expect(DayCapacity(planned: [], counting: hours).spokenLabel == "Nothing planned, 18 hours free")
        let busy = [9 * 60..<12 * 60, 14 * 60..<20 * 60]
        #expect(
            DayCapacity(planned: [.anytime(390)], counting: hours, busy: busy).spokenLabel
                == "6 hours 30 minutes planned, 9 hours free"
        )
    }

    @Test func spokenLabelNamesTheOverrun() {
        let capacity = DayCapacity(planned: [.anytime(570)], counting: 9 * 60..<17 * 60)
        #expect(capacity.spokenLabel == "9 hours 30 minutes planned, 8 hours free, 1 hour 30 minutes over")
        #expect(capacity.label == "9h 30m planned · 8h free")
    }

    // MARK: Counting from now (D10)

    @Test func fromInsideTheRangeCountsFreeTimeFromThere() {
        #expect(DayCapacity(planned: [], counting: hours, from: 14 * 60).freeMinutes == 10 * 60)
    }

    @Test func fromBeforeTheRangeCountsTheWholeRange() {
        #expect(DayCapacity(planned: [], counting: hours, from: 5 * 60).freeMinutes == 18 * 60)
    }

    /// Past the working hours there's nothing left to fill, which isn't
    /// being over capacity: the label says so, and nothing turns amber.
    @Test func fromPastTheRangeSaysTheHoursAreOver() {
        let capacity = DayCapacity(planned: [.anytime(30)], counting: 6 * 60..<17 * 60, from: 18 * 60)
        #expect(capacity.freeMinutes == 0)
        #expect(capacity.hours == .over)
        #expect(capacity.label == "30m planned · working hours are over")
        #expect(capacity.spokenLabel == "30 minutes planned, working hours are over")
        #expect(!capacity.isOver)
        #expect(capacity.overMinutes == 0)
        #expect(capacity.fraction == 0)
    }

    @Test func fromAtTheRangeEndSaysTheHoursAreOver() {
        #expect(DayCapacity(planned: [], counting: 9 * 60..<18 * 60, from: 18 * 60).hours == .over)
        #expect(DayCapacity(planned: [], counting: 9 * 60..<18 * 60, from: 18 * 60 - 1).hours == .open)
    }

    /// The timeline shows none of the working hours (`WorkingHours.counted`).
    @Test func anEmptyRangeSaysTheTimelineHidesTheHours() {
        let capacity = DayCapacity(planned: [.anytime(30)], counting: 10 * 60..<10 * 60, from: 18 * 60)
        #expect(capacity.hours == .hidden)
        #expect(capacity.label == "30m planned · working hours not on the timeline")
        #expect(capacity.spokenLabel == "30 minutes planned, working hours not on the timeline")
        #expect(!capacity.isOver)
    }

    // MARK: Working hours

    /// R8: the default timeline used to read "15h free" here.
    @Test func theDefaultWorkingHoursLeaveSixHoursBesideThreeOfMeetings() {
        let counting = WorkingHours.default.counted(within: .default)
        let capacity = DayCapacity(planned: [], counting: counting, busy: [10 * 60..<13 * 60, 19 * 60..<21 * 60])
        #expect(capacity.label == "Nothing planned · 6h free")
    }

    /// A 19:00 run doesn't use up working time.
    @Test func timedBlocksCountOnlyTheirMinutesInsideTheRange() {
        let counting = 9 * 60..<18 * 60
        #expect(DayCapacity(planned: [.timed(19 * 60..<20 * 60)], counting: counting).plannedMinutes == 0)
        #expect(DayCapacity(planned: [.timed(7 * 60..<8 * 60)], counting: counting).plannedMinutes == 0)
        #expect(DayCapacity(planned: [.timed(17 * 60..<19 * 60)], counting: counting).plannedMinutes == 60)
        #expect(DayCapacity(planned: [.timed(8 * 60..<10 * 60)], counting: counting).plannedMinutes == 60)
        #expect(DayCapacity(planned: [.timed(10 * 60..<11 * 60), .anytime(30)], counting: counting).plannedMinutes == 90)
    }

    /// On today a block under way counts only what's left of it.
    @Test func timedBlocksCountOnlyTheirMinutesAfterFrom() {
        let planned: [DayCapacity.Planned] = [.timed(11 * 60 + 30..<12 * 60 + 30), .timed(9 * 60..<10 * 60), .anytime(20)]
        #expect(DayCapacity(planned: planned, counting: 9 * 60..<18 * 60, from: 12 * 60).plannedMinutes == 50)
    }

    /// Overlapping timed blocks count in full, like anytime ones.
    @Test func overlappingTimedBlocksCountInFull() {
        let planned: [DayCapacity.Planned] = [.timed(10 * 60..<11 * 60), .timed(10 * 60..<11 * 60)]
        #expect(DayCapacity(planned: planned, counting: 9 * 60..<18 * 60).plannedMinutes == 120)
    }

    @Test func busyTimeBeforeFromDoesntCount() {
        let capacity = DayCapacity(planned: [], counting: hours, busy: [9 * 60..<11 * 60, 13 * 60..<15 * 60], from: 14 * 60)
        #expect(capacity.freeMinutes == 9 * 60)
    }
}
