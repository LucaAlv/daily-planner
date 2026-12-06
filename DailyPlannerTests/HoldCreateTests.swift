import Foundation
import SwiftData
import Testing

@Suite("Hold to create")
struct HoldCreateTests {
    let hours = TimelineHours(start: 6, end: 24)

    @Test("A hold starts the block on the grid line at or above the finger")
    func startsAboveFinger() {
        #expect(HoldCreate.start(atMinute: 14 * 60 + 14.9, hours: hours) == 14 * 60)
        #expect(HoldCreate.start(atMinute: 14 * 60 + 15, hours: hours) == 14 * 60 + 15)
        #expect(HoldCreate.start(atMinute: 14 * 60 + 29, hours: hours) == 14 * 60 + 15)
    }

    @Test("A hold near the edges keeps the whole block in the range")
    func clampsToRange() {
        #expect(HoldCreate.start(atMinute: 23 * 60 + 50, hours: hours) == 23 * 60 + 30)
        #expect(HoldCreate.start(atMinute: 5 * 60, hours: hours) == 6 * 60)
        #expect(HoldCreate.start(atMinute: .nan, hours: hours) == 6 * 60)
    }
}

@Suite("Ranged create")
struct HoldCreateRangeTests {
    let hours = TimelineHours(start: 6, end: 24)

    // Value: protects=a finger drifting a few points as it lets go of a hold stays a plain hold (30 minutes and the chips); fails_when=the create gesture sizes on a block lift's 3 pt; why_new=no test covered when a hold turns into a range; seam=none; no_claim=the gesture recognizer's own touch slop
    @Test("A drift under the sizing threshold stays a hold; travel past it sizes, up or down")
    func sizingThreshold() {
        #expect(HoldCreate.sizingThreshold >= 10)
        #expect(!HoldCreate.sizes(travel: 3))
        #expect(!HoldCreate.sizes(travel: -(HoldCreate.sizingThreshold - 1)))
        #expect(HoldCreate.sizes(travel: HoldCreate.sizingThreshold))
        #expect(HoldCreate.sizes(travel: -40))
    }

    func range(_ anchor: Double, _ finger: Double, hours: TimelineHours? = nil) -> [Int] {
        let range = HoldCreate.range(anchor: anchor, to: finger, hours: hours ?? self.hours)
        return [range.start, range.minutes]
    }

    @Test("A drag down covers the held cell through the one under the finger")
    func down() {
        #expect(range(14 * 60 + 5, 15 * 60 + 20) == [14 * 60, 90])
        // A finger on a line is in the cell below it.
        #expect(range(14 * 60 + 5, 14 * 60 + 30) == [14 * 60, 45])
    }

    @Test("A drag up moves the start, and the end goes back to the held cell")
    func up() {
        #expect(range(14 * 60 + 5, 12 * 60 + 50) == [12 * 60 + 45, 90])
        // Crossing back past the anchor moves the other edge again.
        #expect(range(14 * 60 + 5, 14 * 60 + 40) == [14 * 60, 45])
    }

    @Test("Within the held cell it's one step long")
    func withinOneCell() {
        #expect(range(14 * 60 + 5, 14 * 60 + 12) == [14 * 60, 15])
        #expect(range(14 * 60, 14 * 60) == [14 * 60, 15])
    }

    @Test("Kept inside the hours, and one step long at either end")
    func clamps() {
        #expect(range(23 * 60 + 5, 26 * 60) == [23 * 60, 60])
        #expect(range(23 * 60 + 55, 25 * 60) == [23 * 60 + 45, 15])
        #expect(range(6 * 60 + 10, 5 * 60) == [6 * 60, 15])
        #expect(range(5 * 60, 5 * 60 + 30) == [6 * 60, 15])
        #expect(range(30 * 60, 31 * 60) == [23 * 60 + 45, 15])
        #expect(range(30 * 60, .infinity) == [23 * 60 + 45, 15])
    }

    @Test("Never past the latest minute a block may end")
    func latestMinute() {
        let night = TimelineHours(start: 24, end: 48)
        #expect(range(47 * 60, 50 * 60, hours: night) == [47 * 60, 60])
    }

    @Test("A NaN finger stays at the anchor, a NaN anchor at the first line")
    func nan() {
        #expect(range(14 * 60 + 5, .nan) == [14 * 60, 15])
        #expect(range(.nan, .nan) == [6 * 60, 15])
        #expect(range(.nan, 6 * 60 + 40) == [6 * 60, 45])
    }
}

@Suite("Create planned")
struct CreatePlannedTests {
    let store: Store

    init() throws { store = try Store() }

    var today: CalendarDay { store.day(0) }
    var tomorrow: CalendarDay { store.day(1) }

    @Test("Saves a task with its estimate and a block at the slot, never in the backlog")
    func createsTaskAndBlock() throws {
        let block = try Todo.createPlanned(
            title: "  Call the bank ", on: tomorrow, startMinute: 14 * 60, minutes: 45, today: today, now: store.now, in: store.context
        )
        let created = try #require(block)
        #expect(created.todo?.title == "Call the bank")
        #expect(created.todo?.estimateMinutes == 45)
        #expect(created.startMinute == 14 * 60)
        #expect(created.plannedMinutes == 45)
        #expect(created.day == tomorrow)
        let backlog = Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today)
        #expect(backlog.isEmpty)
    }

    @Test("A block cut short at the day's end keeps the picked length as its estimate")
    func keepsPickedEstimate() throws {
        let block = try Todo.createPlanned(
            title: "Late", on: today, startMinute: 29 * 60, minutes: 60, estimateMinutes: 120, today: today,
            now: store.now, in: store.context
        )
        let created = try #require(block)
        #expect(created.plannedMinutes == 60)
        #expect(created.todo?.estimateMinutes == 120)
    }

    @Test("A task can be made in the night after midnight, on the evening's day")
    func createsPastMidnight() throws {
        let block = try Todo.createPlanned(
            title: "Film", on: today, startMinute: 24 * 60 + 30, minutes: 90, today: today, now: store.now, in: store.context
        )
        #expect(try #require(block).startMinute == 24 * 60 + 30)
    }

    @Test("Goes last in backlog order, after the open tasks")
    func sortsLast() throws {
        let existing = store.todo("Existing")
        existing.backlogSortIndex = 4
        let block = try Todo.createPlanned(
            title: "New", on: today, startMinute: 9 * 60, minutes: 30, today: today, now: store.now, in: store.context
        )
        #expect(block?.todo?.backlogSortIndex == 5)
    }

    @Test("Writes nothing for an empty title, a past day, no length or past midnight")
    func refuses() throws {
        let yesterday = store.day(-1)
        let cases: [(String, CalendarDay, Int, Int)] = [
            ("   ", today, 9 * 60, 30),
            ("Past", yesterday, 9 * 60, 30),
            ("No length", today, 9 * 60, 0),
            ("Too late", today, 47 * 60 + 45, 30),
        ]
        for (title, day, start, minutes) in cases {
            let block = try Todo.createPlanned(
                title: title, on: day, startMinute: start, minutes: minutes, today: today, now: store.now, in: store.context
            )
            #expect(block == nil, "\(title)")
        }
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }
}

@Suite("Log range")
struct HoldCreateLogRangeTests {
    let hours = TimelineHours(start: 6, end: 30)

    func initial(_ nowMinute: Int, hours: TimelineHours? = nil) -> [Int]? {
        HoldCreate.LogRange.initial(nowMinute: nowMinute, hours: hours ?? self.hours)
            .map { [$0.start, $0.minutes, $0.bounds.lowerBound, $0.bounds.upperBound] }
    }

    // Value: protects=Log Work Done opens on the same slot a drag at that minute marks done by default; fails_when=the range starts or ends anywhere but the 30 minutes ending at the first line at or after now; why_new=the VoiceOver log has its own range; seam=HoldCreate.LogRange.initial; no_claim=what the sheet shows
    @Test("Starts on the 30 minutes ending at the first line at or after now")
    func initialEndsAtNow() {
        #expect(initial(9 * 60 + 58) == [570, 30, 360, 600])
        #expect(initial(10 * 60) == [570, 30, 360, 600])
        #expect(initial(6 * 60 + 5) == [360, 15, 360, 375])
    }

    @Test("Nothing to log at or before the timeline's start")
    func nothingBeforeStart() {
        #expect(initial(6 * 60) == nil)
        #expect(initial(5 * 60) == nil)
        #expect(initial(0, hours: TimelineHours.day(startingAt: 0)) == nil)
    }

    @Test("After midnight it counts on, on the evening's day")
    func afterMidnight() {
        #expect(initial(1480) == [1455, 30, 360, 1485])
    }

    @Test("Never past the drawn hours, though now may run past them")
    func cappedAtHoursEnd() {
        #expect(initial(23 * 60 + 10, hours: TimelineHours(start: 6, end: 22)) == [1290, 30, 360, 1320])
    }

    func range(_ start: Int, _ minutes: Int, _ bounds: Range<Int> = 360..<600) -> HoldCreate.LogRange {
        HoldCreate.LogRange(start: start, minutes: minutes, bounds: bounds)
    }

    // Value: protects=the Time stepper keeps the length and stays before now; fails_when=a step changes the length, leaves the bounds or moves the wrong way at a bound; why_new=the log range is new; seam=HoldCreate.LogRange.moved(by:); no_claim=how VoiceOver reads it
    @Test("Time moves the range a step at a time and keeps its length")
    func moves() {
        #expect(range(570, 30).moved(by: -1) == range(555, 30))
        #expect(range(555, 30).moved(by: 1) == range(570, 30))
        #expect(range(570, 30).moved(by: 1) == range(570, 30))
        #expect(range(360, 30).moved(by: -1) == range(360, 30))
    }

    @Test("An hour's move stops at the bounds too")
    func movesAnHour() {
        let hour = HoldCreate.LogRange.hourSteps
        #expect(range(570, 30).moved(by: -hour) == range(510, 30))
        #expect(range(390, 30).moved(by: -hour) == range(360, 30))
        #expect(range(540, 30).moved(by: hour) == range(570, 30))
        #expect(range(570, 30).moved(by: hour) == range(570, 30))
    }

    // Value: protects=the Length stepper keeps the start and stays before now; fails_when=a step moves the start, goes under one step or past the upper bound; why_new=the log range is new; seam=HoldCreate.LogRange.resized(by:); no_claim=how VoiceOver reads it
    @Test("Length changes the end a step at a time, from one step up to the bound")
    func resizes() {
        #expect(range(540, 30).resized(by: 1) == range(540, 45))
        #expect(range(540, 30).resized(by: -1) == range(540, 15))
        #expect(range(540, 15).resized(by: -1) == range(540, 15))
        #expect(range(540, 60).resized(by: 1) == range(540, 60))
    }

    // Value: protects=a log is never longer than a block can be, so the saved length matches the block the timeline draws; fails_when=Length passes 24 hours on bounds wider than a day, or a Time move then runs past the bound; why_new=review found the stepper uncapped on a timeline widened to midnight, after midnight; seam=HoldCreate.LogRange.resized(by:) and moved(by:); no_claim=how often a timeline is that wide
    @Test("Length stops at a day, though the bounds are wider")
    func lengthStopsAtADay() {
        let wide = 0..<1470
        let day = BlockLength.range.upperBound
        #expect(range(0, day - 15, wide).resized(by: 1) == range(0, day, wide))
        #expect(range(0, day, wide).resized(by: 1) == range(0, day, wide))
        #expect(range(15, day, wide).moved(by: 1) == range(30, day, wide))
        #expect(range(30, day, wide).moved(by: 1) == range(30, day, wide))
    }

    // Value: protects=every range the steppers reach saves as a done log, so the user never hears "Couldn't log"; fails_when=a stepped range starts at or after now, runs past the bound or latestMinute, or is under one step (createPlanned then returns nil); why_new=the steppers are new; seam=HoldCreate.LogRange; no_claim=the store write, which CreatePlannedLogTests covers
    @Test("Every range the steppers reach starts before now and fits a done log")
    func reachableRangesLog() {
        for nowMinute in (6 * 60)..<(30 * 60) {
            guard let first = HoldCreate.LogRange.initial(nowMinute: nowMinute, hours: hours) else {
                #expect(nowMinute == 6 * 60)
                continue
            }
            // A bounded walk: from the initial range, each way and an hour.
            var seen: Set<[Int]> = []
            var frontier = [first]
            for _ in 0..<6 {
                frontier = frontier.flatMap { range in
                    [range.moved(by: 1), range.moved(by: -1), range.moved(by: -HoldCreate.LogRange.hourSteps),
                     range.resized(by: 1), range.resized(by: -1)]
                }.filter { seen.insert([$0.start, $0.minutes]).inserted }
                for range in frontier {
                    #expect(range.start < nowMinute)
                    #expect(range.start >= range.bounds.lowerBound)
                    #expect(range.end <= range.bounds.upperBound)
                    #expect(range.bounds.upperBound <= TimelineHours.latestMinute)
                    #expect(range.minutes >= TimeGrid.step)
                }
            }
        }
    }

    // Value: protects=a VoiceOver user hears that the range lands on something already on the day (a block logged by drag, a meeting); fails_when=an overlap goes unsaid, a range that only touches is called overlapping, or the first one named isn't the earliest; why_new=the log range's spoken value is new; seam=HoldCreate.LogRange.spokenTime; no_claim=which blocks and events the page passes
    @Test("Time reads the range and what it overlaps")
    func spokenTime() {
        let de = Locale(identifier: "de_DE")
        let log = range(570, 30)
        #expect(log.spokenTime(overlapping: [], locale: de) == "9:30 to 10:00")
        #expect(log.spokenTime(overlapping: [("Breakfast", 540..<570), ("Walk", 600..<630)], locale: de)
            == "9:30 to 10:00")
        #expect(log.spokenTime(overlapping: [("Cleaned my room", 570..<600)], locale: de)
            == "9:30 to 10:00, overlapping Cleaned my room")
        #expect(log.spokenTime(overlapping: [("Standup", 585..<615), ("Email", 555..<580), ("Walk", 600..<630)], locale: de)
            == "9:30 to 10:00, overlapping Email and 1 more")
    }

    // Value: protects=Log Work Done saves through the drag's done path (a sized range, done, no chips or toggle); fails_when=the slot isn't ranged (the block gets cut and an estimate) or isn't done (it saves an open block that reads as missed); why_new=the log slot is new; seam=NewTaskSlot.log; no_claim=the sheet's layout
    @Test("A log slot is a done range with the log's times")
    func logSlot() {
        let day = CalendarDay(year: 2026, month: 11, day: 30)
        let slot = NewTaskSlot.log(day: day, range: range(570, 30))
        #expect(slot.day == day)
        #expect(slot.start == 570)
        #expect(slot.minutes == 30)
        #expect(slot.isRanged)
        #expect(slot.done == true)
        #expect(slot.logRange == range(570, 30))
    }

    @Test("A day starting at midnight logs from 0:00")
    func dayStartingAtMidnight() {
        #expect(initial(20, hours: TimelineHours.day(startingAt: 0)) == [0, 30, 0, 30])
    }
}
