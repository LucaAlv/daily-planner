import Testing

/// 06:00–24:00, the default timeline.
private let day = 360..<1440

struct BlockDragMoveTests {
    @Test(arguments: [
        (5.0, 540),     // a small delta stays put
        (7.0, 540),     // rounds down
        (8.0, 555),     // rounds up
        (-8.0, 525),    // negative delta
        (62.0, 600),
    ])
    func snapsTheStartToTheNearestLine(delta: Double, expected: Int) {
        #expect(BlockDrag.movedStart(start: 540, minutes: 60, deltaMinutes: delta, bounds: day) == expected)
    }

    @Test func offGridStartLandsOnTheGrid() {
        // 9:10 + 3 min → 9:15, not 9:25.
        #expect(BlockDrag.movedStart(start: 550, minutes: 30, deltaMinutes: 3, bounds: day) == 555)
    }

    @Test func zeroDeltaChangesNothing() {
        // Off-grid, and a block clipped at midnight that a move would clamp.
        #expect(BlockDrag.movedStart(start: 550, minutes: 30, deltaMinutes: 0, bounds: day) == 550)
        #expect(BlockDrag.movedStart(start: 1410, minutes: 60, deltaMinutes: 0, bounds: day) == 1410)
    }

    @Test func clampsAtTheRangeStart() {
        #expect(BlockDrag.movedStart(start: 420, minutes: 60, deltaMinutes: -180, bounds: day) == 360)
    }

    @Test func clampsSoTheEndStaysInRange() {
        #expect(BlockDrag.movedStart(start: 1320, minutes: 60, deltaMinutes: 180, bounds: day) == 1380)
        // An off-grid length ends flush with the range.
        #expect(BlockDrag.movedStart(start: 1320, minutes: 50, deltaMinutes: 180, bounds: day) == 1390)
    }

    @Test func blockLongerThanTheRangeStartsAtTheLowerBound() {
        let workday = 540..<1020
        #expect(BlockDrag.movedStart(start: 600, minutes: 600, deltaMinutes: 30, bounds: workday) == 540)
    }

    @Test func zeroMinuteBlockCantStartAtTheUpperBound() {
        #expect(BlockDrag.movedStart(start: 1380, minutes: 0, deltaMinutes: 180, bounds: day) == 1439)
    }

    /// Never before midnight or past the end of the day after (`TimelineHours.latestMinute`).
    @Test func boundsNeverExceedTheDayAndTheNightAfter() {
        let wide = -60..<3000
        #expect(BlockDrag.movedStart(start: 2760, minutes: 60, deltaMinutes: 180, bounds: wide) == 2820)
        #expect(BlockDrag.movedStart(start: 60, minutes: 60, deltaMinutes: -180, bounds: wide) == 0)
    }
}

struct BlockDragResizeTests {
    @Test(arguments: [
        (7.0, 60),      // a small delta stays put
        (8.0, 75),      // rounds up
        (-22.0, 45),
        (100.0, 165),   // 9:00 + 2h45 ends at 11:45
    ])
    func snapsTheEndToTheNearestLine(delta: Double, expected: Int) {
        #expect(BlockDrag.resizedMinutes(start: 540, minutes: 60, deltaMinutes: delta, bounds: day) == expected)
    }

    @Test func zeroDeltaChangesNothing() {
        #expect(BlockDrag.resizedMinutes(start: 550, minutes: 20, deltaMinutes: 0, bounds: day) == 20)
    }

    @Test func neverBelowFifteenMinutes() {
        #expect(BlockDrag.resizedMinutes(start: 540, minutes: 60, deltaMinutes: -120, bounds: day) == 15)
    }

    @Test func offGridStartShrinksToFifteenMinutes() {
        // 9:10, shrunk all the way, ends at 9:25.
        #expect(BlockDrag.resizedMinutes(start: 550, minutes: 50, deltaMinutes: -120, bounds: day) == 15)
    }

    @Test func zeroMinuteBlockGrowsToFifteen() {
        #expect(BlockDrag.resizedMinutes(start: 540, minutes: 0, deltaMinutes: 1, bounds: day) == 15)
    }

    @Test func clampsAtTheRangeEnd() {
        #expect(BlockDrag.resizedMinutes(start: 1380, minutes: 30, deltaMinutes: 120, bounds: day) == 60)
        #expect(BlockDrag.resizedMinutes(start: 2820, minutes: 30, deltaMinutes: 120, bounds: -60..<3000) == 60)
    }

    @Test func theRangeEndWinsOverTheMinimum() {
        // 23:50 can't be 15 minutes long without crossing midnight.
        #expect(BlockDrag.resizedMinutes(start: 1430, minutes: 10, deltaMinutes: -30, bounds: day) == 10)
    }
}

struct BlockDragStepTests {
    @Test(arguments: [
        (540, -1, 525),
        (540, 1, 555),
        (550, -1, 540),     // off-grid: the next line, not 15 minutes
        (550, 1, 555),
    ])
    func startStepsToTheNextLine(start: Int, direction: Int, expected: Int) {
        #expect(BlockDrag.steppedStart(start: start, minutes: 30, by: direction, bounds: day) == expected)
    }

    @Test func startStepIsANoOpAtTheBounds() {
        #expect(BlockDrag.steppedStart(start: 360, minutes: 30, by: -1, bounds: day) == 360)
        #expect(BlockDrag.steppedStart(start: 1410, minutes: 30, by: 1, bounds: day) == 1410)
    }

    @Test func startStepStopsFlushWithTheRangeEnd() {
        #expect(BlockDrag.steppedStart(start: 1380, minutes: 50, by: 1, bounds: day) == 1390)
        #expect(BlockDrag.steppedStart(start: 1390, minutes: 50, by: 1, bounds: day) == 1390)
    }

    @Test func startStepNeverGoesAgainstItsDirection() {
        // Clipped at midnight: "later" would clamp to 23:00.
        #expect(BlockDrag.steppedStart(start: 1410, minutes: 60, by: 1, bounds: day) == 1410)
        #expect(BlockDrag.steppedStart(start: 1410, minutes: 60, by: -1, bounds: day) == 1380)
    }

    @Test(arguments: [
        (540, 60, 1, 75),
        (540, 60, -1, 45),
        (550, 50, 1, 65),   // 9:10–10:00 → 10:15
        (550, 20, -1, 15),  // 9:10–9:30 → 9:25, the minimum
    ])
    func lengthStepsToTheNextLine(start: Int, minutes: Int, direction: Int, expected: Int) {
        #expect(BlockDrag.steppedMinutes(start: start, minutes: minutes, by: direction, bounds: day) == expected)
    }

    @Test func lengthStepIsANoOpAtTheBounds() {
        #expect(BlockDrag.steppedMinutes(start: 540, minutes: 15, by: -1, bounds: day) == 15)
        #expect(BlockDrag.steppedMinutes(start: 1380, minutes: 60, by: 1, bounds: day) == 60)
    }

    @Test func lengthStepNeverGoesAgainstItsDirection() {
        // Ends past midnight: "longer" would clamp to 24:00.
        #expect(BlockDrag.steppedMinutes(start: 1410, minutes: 60, by: 1, bounds: day) == 60)
        // Below the minimum: "shorter" would grow it to 15.
        #expect(BlockDrag.steppedMinutes(start: 540, minutes: 5, by: -1, bounds: day) == 5)
    }
}

struct BlockDragPlaceTests {
    @Test(arguments: [
        (547.0, 540),   // 9:07 → 9:00
        (548.0, 555),   // 9:08 → 9:15
        (540.0, 540),
    ])
    func snapsToTheNearestLine(minute: Double, expected: Int) {
        #expect(BlockDrag.placedStart(atMinute: minute, minutes: 60, bounds: day) == expected)
    }

    @Test func clampsAtTheRangeStart() {
        #expect(BlockDrag.placedStart(atMinute: 340, minutes: 30, bounds: day) == 360)
    }

    @Test func clampsSoTheBlockFits() {
        // A 2h task dropped at 23:30 in 6–24 starts at 22:00.
        #expect(BlockDrag.placedStart(atMinute: 1410, minutes: 120, bounds: day) == 1320)
    }

    /// A new block longer than the range ends at the range's end, where the
    /// day's page ends, and the timeline widens above to show it.
    @Test func blockLongerThanTheRangeEndsAtItsEnd() {
        let workday = 540..<1020
        #expect(BlockDrag.placedStart(atMinute: 700, minutes: 600, bounds: workday) == 420)
    }

    @Test func blockLongerThanALateRangeEndsAtMidnight() {
        // A 6h task on a 20:00–24:00 range would start at 20:00 and cross
        // midnight, which `Todo.plan` refuses; it starts at 18:00 instead.
        let evening = 1200..<1440
        #expect(BlockDrag.placedStart(atMinute: 1300, minutes: 360, bounds: evening) == 1080)
        // A task that fits the range keeps the range's clamp.
        #expect(BlockDrag.placedStart(atMinute: 1300, minutes: 120, bounds: evening) == 1305)
    }

    @Test func blockLongerThanTheDayStartsAtMidnight() {
        // `Todo.plan` refuses it anyway; the start just never goes negative.
        #expect(BlockDrag.placedStart(atMinute: 700, minutes: 1500, bounds: day) == 0)
    }

    @Test func boundsNeverExceedTheDayAndTheNightAfter() {
        let wide = -60..<3000
        #expect(BlockDrag.placedStart(atMinute: 2870, minutes: 60, bounds: wide) == 2820)
        #expect(BlockDrag.placedStart(atMinute: -50, minutes: 60, bounds: wide) == 0)
    }

    @Test func zeroMinuteDurationCountsAsOne() {
        #expect(BlockDrag.placedStart(atMinute: 1440, minutes: 0, bounds: day) == 1439)
    }

    @Test func corruptMinuteClampsInsteadOfTrapping() {
        // A zero-scale geometry turns a drop location into NaN or ±infinity.
        #expect(BlockDrag.placedStart(atMinute: .nan, minutes: 60, bounds: day) == 360)
        #expect(BlockDrag.placedStart(atMinute: .infinity, minutes: 60, bounds: day) == 1380)
        #expect(BlockDrag.placedStart(atMinute: 1e30, minutes: 60, bounds: day) == 1380)
        #expect(BlockDrag.placedStart(atMinute: -.infinity, minutes: 60, bounds: day) == 360)
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity])
    func corruptDeltaChangesNothing(delta: Double) {
        #expect(BlockDrag.movedStart(start: 540, minutes: 60, deltaMinutes: delta, bounds: day) == 540)
        #expect(BlockDrag.resizedMinutes(start: 540, minutes: 60, deltaMinutes: delta, bounds: day) == 60)
    }
}

struct BlockDragAppendTests {
    @Test func noSpansStartsAtTheLowerBound() {
        #expect(BlockDrag.appendedStart(after: [], avoiding: [], minutes: 30, bounds: day) == 360)
        #expect(BlockDrag.appendedStart(after: [], avoiding: [], minutes: 30, bounds: -60..<1500) == 0)
    }

    @Test func startsAtTheFirstLineAfterTheLatestEnd() {
        // Latest end 10:40 → 10:45, whichever span comes last.
        #expect(BlockDrag.appendedStart(after: [600..<640, 540..<600], avoiding: [], minutes: 30, bounds: day) == 645)
    }

    @Test func latestEndOnALineStartsThere() {
        #expect(BlockDrag.appendedStart(after: [540..<660], avoiding: [], minutes: 30, bounds: day) == 660)
    }

    @Test func endBeforeTheRangeStartsAtTheLowerBound() {
        #expect(BlockDrag.appendedStart(after: [300..<330], avoiding: [], minutes: 30, bounds: day) == 360)
    }

    @Test func noRoomLeftClampsToFit() {
        #expect(BlockDrag.appendedStart(after: [1380..<1430], avoiding: [], minutes: 60, bounds: day) == 1380)
    }

    @Test func blockLongerThanALateRangeEndsAtMidnight() {
        let evening = 1200..<1440
        #expect(BlockDrag.appendedStart(after: [], avoiding: [], minutes: 360, bounds: evening) == 1080)
        #expect(BlockDrag.appendedStart(after: [1200..<1260], avoiding: [], minutes: 360, bounds: evening) == 1080)
    }
}

/// plan-calendar-events D7: Add to … steps over busy events.
struct BlockDragAppendOverBusyTests {
    /// E5's busy spans: Standup, Dentist, and the merged Design review and 1:1.
    let sample = [570..<600, 660..<720, 840..<900, 870..<930]

    func start(after blocks: [Range<Int>] = [], busy: [Range<Int>], minutes: Int = 30, bounds: Range<Int> = day) -> Int {
        BlockDrag.appendedStart(after: blocks, avoiding: busy, minutes: minutes, bounds: bounds)
    }

    @Test func movesPastABusyEvent() {
        #expect(start(after: [540..<570], busy: [570..<600]) == 600)
    }

    @Test func backToBackEventsChainAndOrderDoesntMatter() {
        #expect(start(after: [540..<570], busy: [570..<600, 600..<660]) == 660)
        #expect(start(after: [540..<570], busy: [600..<660, 570..<600]) == 660)
        #expect(start(after: [540..<570], busy: [570..<630, 600..<660]) == 660)
    }

    @Test func aTaskThatEndsWhenTheEventStartsStaysPut() {
        #expect(start(after: [540..<570], busy: [600..<660]) == 570)
    }

    @Test func aGapTooShortIsSkipped() {
        #expect(start(after: [540..<570], busy: [585..<600], minutes: 30) == 600)
    }

    @Test func anExactFitAtTheEndAfterSteppingOverIsTaken() {
        #expect(start(after: [1260..<1320], busy: [1320..<1380], minutes: 60) == 1380)
    }

    @Test func eventsBeforeTheStartDontMoveIt() {
        #expect(start(after: [600..<660], busy: [540..<600]) == 660)
    }

    @Test func nothingFittingKeepsThePlainPlacement() {
        // Plain placement: after the last block, overlapping the event.
        #expect(start(after: [540..<600], busy: [600..<1440]) == 600)
        #expect(start(busy: [360..<1440]) == 360)
    }

    @Test func offGridEndSnapsUpToTheNextLine() {
        #expect(start(after: [540..<600], busy: [600..<610]) == 615)
    }

    @Test func onTodayItNeverStartsBeforeNow() {
        let bounds = BlockDrag.placementBounds(hours: TimelineHours(start: 6, end: 24), earliest: BlockDrag.firstLine(atOrAfter: 14 * 60 + 7))
        #expect(bounds == 855..<1440)
        #expect(start(after: [540..<600], busy: [840..<900], bounds: bounds) == 900)
    }

    @Test func fourHourAppendsAgainstTheSampleDay() {
        var blocks: [Range<Int>] = []
        var starts: [Int] = []
        for _ in 0..<4 {
            let next = start(after: blocks, busy: sample, minutes: 60)
            starts.append(next)
            blocks.append(next..<next + 60)
        }
        #expect(starts == [360, 420, 480, 600])
    }

    @Test func aTaskLongerThanTheBoundsKeepsTheCurrentResult() {
        #expect(start(busy: [1260..<1320], minutes: 360, bounds: 1200..<1440) == 1080)
    }
}

/// The default day runs from 6:00 to 6:00 the next morning, so blocks are
/// placed, moved and resized past midnight, up to the day's end.
struct BlockDragPastMidnightTests {
    let night = TimelineHours.default

    @Test func aDropAfterMidnightLandsInTheNight() {
        #expect(BlockDrag.placedStart(atMinute: 24 * 60 + 35, minutes: 30, hours: night) == 24 * 60 + 30)
    }

    @Test func aMoveCrossesMidnight() {
        #expect(BlockDrag.movedStart(start: 23 * 60, minutes: 60, deltaMinutes: 120, bounds: night.startMinute..<night.endMinute) == 25 * 60)
    }

    @Test func aResizeCrossesMidnightButNotTheDaysEnd() {
        let bounds = night.startMinute..<night.endMinute
        #expect(BlockDrag.resizedMinutes(start: 23 * 60, minutes: 60, deltaMinutes: 90, bounds: bounds) == 150)
        #expect(BlockDrag.resizedMinutes(start: 29 * 60, minutes: 30, deltaMinutes: 120, bounds: bounds) == 60)
    }

    @Test func appendingRunsOnPastMidnight() {
        let start = BlockDrag.appendedStart(after: [22 * 60..<24 * 60 + 20], avoiding: [], minutes: 30, hours: night, earliest: nil)
        #expect(start == 24 * 60 + 30)
    }

    /// Late in the night a task that can't fit before 6:00 ends there.
    @Test func aTaskThatCantFitBeforeTheDaysEndEndsThere() {
        let earliest = BlockDrag.firstLine(atOrAfter: 29 * 60 + 30)
        #expect(BlockDrag.placedStart(atMinute: 9 * 60, minutes: 120, hours: night, earliest: earliest) == 28 * 60)
        let last = BlockDrag.firstLine(atOrAfter: 29 * 60 + 58)
        let start = BlockDrag.placedStart(atMinute: 9 * 60, minutes: 30, hours: night, earliest: last)
        #expect(start + 30 <= night.endMinute)
    }
}

/// D7: new blocks on today start no earlier than the first grid line after now.
struct BlockDragPlacementBoundsTests {
    /// A range ending at midnight, for its end; `TimelineHours.default` runs on to 6:00.
    let hours = TimelineHours(start: 6, end: 24)

    func bounds(now: Int, hours: TimelineHours? = nil) -> Range<Int> {
        BlockDrag.placementBounds(hours: hours ?? self.hours, earliest: BlockDrag.firstLine(atOrAfter: now))
    }

    @Test func noEarliestIsTheDrawnRange() {
        #expect(BlockDrag.placementBounds(hours: hours, earliest: nil) == 360..<1440)
    }

    @Test func aDropAboveNowLandsOnTheFirstLineAfterIt() {
        let bounds = bounds(now: 14 * 60 + 7)
        #expect(BlockDrag.placedStart(atMinute: 9 * 60, minutes: 30, bounds: bounds) == 14 * 60 + 15)
        #expect(BlockDrag.placedStart(atMinute: 16 * 60, minutes: 30, bounds: bounds) == 16 * 60)
    }

    @Test func nowOnAGridLineIsAValidStart() {
        #expect(BlockDrag.placedStart(atMinute: 9 * 60, minutes: 30, bounds: bounds(now: 14 * 60 + 15)) == 14 * 60 + 15)
    }

    @Test func nowBeforeTheRangeLeavesItUnchanged() {
        #expect(bounds(now: 5 * 60) == 360..<1440)
    }

    /// Past the range's end is the next day's page, so a block stays before it.
    @Test func nowPastTheRangeEndKeepsTheBlockBeforeIt() {
        let workday = TimelineHours(start: 6, end: 17)
        let bounds = bounds(now: 18 * 60 + 10, hours: workday)
        #expect(bounds == 16 * 60 + 45..<17 * 60)
        #expect(BlockDrag.placedStart(atMinute: 9 * 60, minutes: 60, bounds: bounds) == 16 * 60)
    }

    /// settings-hour-range D3 wins: a 2h task at 23:30 ends at midnight.
    @Test func aTaskThatCantFitBeforeMidnightEndsThere() {
        #expect(BlockDrag.placedStart(atMinute: 9 * 60, minutes: 120, bounds: bounds(now: 23 * 60 + 30)) == 22 * 60)
    }

    @Test func justBeforeMidnightTheBoundsArentEmpty() {
        let bounds = bounds(now: 23 * 60 + 58)
        #expect(!bounds.isEmpty)
        #expect(bounds.upperBound <= 24 * 60)
        let start = BlockDrag.placedStart(atMinute: 9 * 60, minutes: 30, bounds: bounds)
        #expect(start + 30 <= 24 * 60)
    }

    @Test func appendingStartsAfterTheLaterOfTheLastBlockAndNow() {
        let bounds = bounds(now: 14 * 60 + 7)
        #expect(BlockDrag.appendedStart(after: [9 * 60..<10 * 60], avoiding: [], minutes: 30, bounds: bounds) == 14 * 60 + 15)
        #expect(BlockDrag.appendedStart(after: [14 * 60..<15 * 60], avoiding: [], minutes: 30, bounds: bounds) == 15 * 60)
        #expect(BlockDrag.appendedStart(after: [], avoiding: [], minutes: 30, bounds: bounds) == 14 * 60 + 15)
    }
}

/// Anytime → timed (anytime-blocks E11): placement with the view's hours and
/// earliest line, and a fits check that never places a block before either.
struct BlockDragFitsTests {
    let hours = TimelineHours(start: 6, end: 24)

    @Test func wrappersPassHoursAndEarliestThrough() {
        let earliest = 14 * 60 + 15
        let bounds = BlockDrag.placementBounds(hours: hours, earliest: earliest)
        #expect(
            BlockDrag.placedStart(atMinute: 9 * 60, minutes: 30, hours: hours, earliest: earliest)
                == BlockDrag.placedStart(atMinute: 9 * 60, minutes: 30, bounds: bounds)
        )
        #expect(
            BlockDrag.appendedStart(after: [600..<660], avoiding: [], minutes: 30, hours: hours, earliest: earliest)
                == BlockDrag.appendedStart(after: [600..<660], avoiding: [], minutes: 30, bounds: bounds)
        )
    }

    @Test func nothingFitsWhenEarliestIsPastWhatFitsBeforeMidnight() {
        let half = BlockDrag.firstLine(atOrAfter: 23 * 60 + 30), ten = BlockDrag.firstLine(atOrAfter: 23 * 60 + 50)
        #expect(BlockDrag.placedStartIfFits(atMinute: 9 * 60, minutes: 120, hours: hours, earliest: half) == nil)
        #expect(BlockDrag.appendedStartIfFits(after: [], avoiding: [], minutes: 120, hours: hours, earliest: half) == nil)
        #expect(BlockDrag.placedStartIfFits(atMinute: 9 * 60, minutes: 15, hours: hours, earliest: ten) == nil)
        #expect(BlockDrag.appendedStartIfFits(after: [], avoiding: [], minutes: 15, hours: hours, earliest: ten) == nil)
    }

    @Test func aBlockThatFitsIsPlaced() {
        let earliest = 14 * 60 + 15
        #expect(BlockDrag.placedStartIfFits(atMinute: 9 * 60, minutes: 30, hours: hours, earliest: earliest) == earliest)
        #expect(BlockDrag.appendedStartIfFits(after: [900..<960], avoiding: [], minutes: 30, hours: hours, earliest: earliest) == 960)
        // Exactly: earliest == 1440 − minutes.
        #expect(BlockDrag.placedStartIfFits(atMinute: 9 * 60, minutes: 60, hours: hours, earliest: 1380) == 1380)
        #expect(BlockDrag.appendedStartIfFits(after: [], avoiding: [], minutes: 60, hours: hours, earliest: 1380) == 1380)
        #expect(BlockDrag.appendedStartIfFits(after: [600..<660], avoiding: [], minutes: 60, hours: hours, earliest: nil) == 660)
    }

    /// `appendedStart` clamps back onto the last block (`noRoomLeftClampsToFit`).
    /// Steps over busy events like Add to …, and still never back onto a block.
    @Test func fitsStepOverBusyEvents() {
        #expect(BlockDrag.appendedStartIfFits(after: [540..<600], avoiding: [600..<660], minutes: 30, hours: hours, earliest: nil) == 660)
        #expect(BlockDrag.appendedStartIfFits(after: [1380..<1410], avoiding: [1410..<1440], minutes: 30, hours: hours, earliest: nil) == 1410)
    }

    @Test func appendingNeverLandsOnTheLastBlock() {
        #expect(BlockDrag.appendedStart(after: [1380..<1430], avoiding: [], minutes: 60, hours: hours, earliest: nil) == 1380)
        #expect(BlockDrag.appendedStartIfFits(after: [1380..<1430], avoiding: [], minutes: 60, hours: hours, earliest: nil) == nil)
        let untilEight = TimelineHours(start: 9, end: 20)
        #expect(BlockDrag.appendedStartIfFits(after: [1110..<1170], avoiding: [], minutes: 60, hours: untilEight, earliest: nil) == nil)
        #expect(BlockDrag.appendedStartIfFits(after: [1110..<1140], avoiding: [], minutes: 60, hours: untilEight, earliest: nil) == 1140)
    }
}
