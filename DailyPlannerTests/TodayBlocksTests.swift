import Foundation
import SwiftData
import Testing

@Suite("Today blocks")
struct TodayBlocksTests {
    let store: Store

    init() throws { store = try Store() }

    func timelineTitles() throws -> [String] {
        Block.timeline(on: store.today, from: try store.fetch()).compactMap(\.todo?.title)
    }

    @Test func timelineKeepsTodaysTimedOpenAndDoneBlocksByStart() throws {
        store.block(store.todo("Late"), day: 0, startMinute: 14 * 60)
        store.block(store.todo("Early"), day: 0, startMinute: 8 * 60, outcome: .done)
        #expect(try timelineTitles() == ["Early", "Late"])
    }

    @Test func timelineDropsOtherDaysAnytimeAndOrphans() throws {
        store.block(store.todo("Yesterday"), day: -1)
        store.block(store.todo("Tomorrow"), day: 1)
        store.block(store.todo("Anytime"), day: 0, startMinute: nil)
        store.block(store.todo("Orphan"), day: 0).todo = nil
        store.block(store.todo("Today"), day: 0)
        #expect(try timelineTitles() == ["Today"])
    }

    @Test(arguments: [Block.Outcome.moved, .backlog, .dropped])
    func timelineHidesReviewedBlocks(outcome: Block.Outcome) throws {
        store.block(store.todo("Reviewed"), day: 0, outcome: outcome)
        #expect(try timelineTitles().isEmpty)
    }

    /// An outcome from a newer build isn't open or done, so it's hidden too.
    @Test func timelineHidesUnknownOutcomes() throws {
        store.block(store.todo("Future"), day: 0).outcomeRaw = "postponed"
        #expect(try timelineTitles().isEmpty)
    }

    // MARK: Anytime strip

    /// One kind of block and the list it must land in, if any.
    nonisolated struct PartitionCase: Sendable, CustomTestStringConvertible {
        enum List: Sendable { case timeline, anytime, neither }

        let dayOffset: Int
        let startMinute: Int?
        /// Raw, so a value `Block.Outcome` doesn't know can be tested too.
        let outcomeRaw: String?
        var hasTodo = true
        let expected: List

        var testDescription: String {
            "day \(dayOffset), start \(startMinute.map(String.init) ?? "nil"), outcome \(outcomeRaw ?? "nil"), todo \(hasTodo)"
        }
    }

    private nonisolated static let timed = 9 * 60

    nonisolated static let partitionCases: [PartitionCase] = [
        .init(dayOffset: 0, startMinute: timed, outcomeRaw: nil, expected: .timeline),
        .init(dayOffset: 0, startMinute: timed, outcomeRaw: "done", expected: .timeline),
        .init(dayOffset: 0, startMinute: nil, outcomeRaw: nil, expected: .anytime),
        .init(dayOffset: 0, startMinute: nil, outcomeRaw: "done", expected: .anytime),
        .init(dayOffset: -1, startMinute: timed, outcomeRaw: nil, expected: .neither),
        .init(dayOffset: -1, startMinute: nil, outcomeRaw: nil, expected: .neither),
        .init(dayOffset: 1, startMinute: timed, outcomeRaw: nil, expected: .neither),
        .init(dayOffset: 1, startMinute: nil, outcomeRaw: nil, expected: .neither),
        .init(dayOffset: 0, startMinute: timed, outcomeRaw: nil, hasTodo: false, expected: .neither),
        .init(dayOffset: 0, startMinute: nil, outcomeRaw: nil, hasTodo: false, expected: .neither),
    ] + ["moved", "backlog", "dropped", "postponed"].flatMap { outcome in
        [
            PartitionCase(dayOffset: 0, startMinute: timed, outcomeRaw: outcome, expected: .neither),
            PartitionCase(dayOffset: 0, startMinute: nil, outcomeRaw: outcome, expected: .neither),
        ]
    }

    /// Each of today's open or done blocks is in exactly one list, the rest in
    /// neither, so the strip and the timeline can't drift apart.
    @Test(arguments: partitionCases)
    func dayPartitionsIntoTimelineAndAnytime(_ test: PartitionCase) throws {
        let block = store.block(store.todo(), day: test.dayOffset, startMinute: test.startMinute)
        block.outcomeRaw = test.outcomeRaw
        if !test.hasTodo { block.todo = nil }
        let blocks: [Block] = try store.fetch()
        #expect(Block.timeline(on: store.today, from: blocks).contains(block) == (test.expected == .timeline))
        #expect(Block.anytime(on: store.today, from: blocks).contains(block) == (test.expected == .anytime))
    }

    @Test func anytimeFollowsBacklogOrderAndTickingDoesntReorder() throws {
        func titles() throws -> [String] {
            Block.anytime(on: store.today, from: try store.fetch()).compactMap(\.todo?.title)
        }
        store.block(store.todo("Third", sortIndex: 2), day: 0, startMinute: nil)
        // Tied on the index, so the older todo comes first.
        store.block(store.todo("Second", sortIndex: 1, createdAt: store.instant(0)), day: 0, startMinute: nil)
        store.block(store.todo("First", sortIndex: 1, createdAt: store.instant(-1)), day: 0, startMinute: nil)
        #expect(try titles() == ["First", "Second", "Third"])

        let first = try #require(Block.anytime(on: store.today, from: try store.fetch()).first)
        first.markDone(at: store.now)
        #expect(try titles() == ["First", "Second", "Third"])
    }

    /// D10: Plan lists open rows first, then done ones, each in backlog order.
    @Test func anytimeOpenFirstPutsDoneRowsAfterOpenOnes() throws {
        func titles(openFirst: Bool) throws -> [String] {
            Block.anytime(on: store.today, from: try store.fetch(), openFirst: openFirst).compactMap(\.todo?.title)
        }
        store.block(store.todo("A", sortIndex: 0), day: 0, startMinute: nil, outcome: .done)
        store.block(store.todo("B", sortIndex: 1), day: 0, startMinute: nil)
        store.block(store.todo("C", sortIndex: 2), day: 0, startMinute: nil, outcome: .done)
        store.block(store.todo("D", sortIndex: 3), day: 0, startMinute: nil)
        #expect(try titles(openFirst: true) == ["B", "D", "A", "C"])
        #expect(try titles(openFirst: false) == ["A", "B", "C", "D"])
    }

    /// The real creation path: `plan` with no start lands in the strip.
    @Test func plannedAnytimeBlockShowsInTheStripNotOnTheTimeline() throws {
        let today = store.today
        let block = try #require(
            try store.todo("Anytime").plan(on: today, startMinute: nil, minutes: 30, today: today, in: store.context)
        )
        let blocks: [Block] = try store.fetch()
        #expect(Block.anytime(on: store.today, from: blocks) == [block])
        #expect(Block.timeline(on: store.today, from: blocks).isEmpty)
    }

    // MARK: Anytime ↔ timed (anytime-blocks E4)

    /// D8: any open timed block, missed (08:00) or under way (11:45) included.
    @Test(arguments: [480, 705, 900] as [Int])
    func makeAnytimeKeepsTheLengthAndMovesTheBlockToTheStrip(start: Int) throws {
        let block = store.block(store.todo(), day: 0, startMinute: start, plannedMinutes: 30)
        block.resize(toMinutes: 50)
        #expect(block.makeAnytime())
        #expect(block.startMinute == nil)
        #expect(block.plannedMinutes == 50)
        let blocks: [Block] = try store.fetch()
        #expect(Block.anytime(on: store.today, from: blocks) == [block])
        #expect(Block.timeline(on: store.today, from: blocks).isEmpty)
    }

    @Test(arguments: [Block.Outcome.done, .moved, .backlog, .dropped])
    func makeAnytimeRefusesAClosedBlock(outcome: Block.Outcome) {
        let block = store.block(store.todo(), day: 0, startMinute: 540, outcome: outcome)
        #expect(!block.makeAnytime())
        #expect(block.startMinute == 540)
    }

    @Test func makeAnytimeRefusesAnAnytimeBlock() {
        let block = store.block(store.todo(), day: 0, startMinute: nil)
        #expect(!block.makeAnytime())
        #expect(block.isAnytime)
    }

    @Test func makeTimedSetsTheStartAndKeepsTheLength() {
        let block = store.block(store.todo(), day: 0, startMinute: nil, plannedMinutes: 60)
        #expect(block.makeTimed(atStartMinute: 1380))
        #expect(block.startMinute == 1380)
        #expect(block.plannedMinutes == 60)
    }

    @Test func makeTimedRefusesWhatDoesntFitOrIsntOpenAndAnytime() {
        let anytime = store.block(store.todo(), day: 0, startMinute: nil, plannedMinutes: 60)
        #expect(!anytime.makeTimed(atStartMinute: -15))
        #expect(!anytime.makeTimed(atStartMinute: 47 * 60 + 30))
        #expect(anytime.isAnytime)
        let timed = store.block(store.todo(), day: 0, startMinute: 540)
        #expect(!timed.makeTimed(atStartMinute: 600))
        #expect(timed.startMinute == 540)
        let done = store.block(store.todo(), day: 0, startMinute: nil, outcome: .done)
        #expect(!done.makeTimed(atStartMinute: 600))
        #expect(done.isAnytime)
    }

    /// A corrupt length counts as `BlockLength` says: at least a minute, at
    /// most a day.
    @Test func makeTimedFollowsBlockLengthForACorruptLength() {
        let zero = store.block(store.todo(), day: 0, startMinute: nil, plannedMinutes: 0)
        #expect(zero.makeTimed(atStartMinute: 2879))
        let huge = store.block(store.todo(), day: 0, startMinute: nil, plannedMinutes: .max)
        #expect(!huge.makeTimed(atStartMinute: 1441))
        #expect(huge.makeTimed(atStartMinute: 1440))
    }

    /// R8: an under-way block sent to anytime counts in full again.
    @Test func remainingCountsAnUnderWayBlockMadeAnytimeInFull() throws {
        let block = store.block(store.todo(), day: 0, startMinute: 11 * 60 + 30, plannedMinutes: 60)
        func planned() throws -> Int {
            Block.capacity(
                on: store.today, from: try store.fetch(), today: store.today, now: store.now, timeline: .default,
                working: .default, busy: [], calendar: .localGregorian
            ).plannedMinutes
        }
        #expect(try planned() == 30)
        block.makeAnytime()
        #expect(try planned() == 60)
    }


    @Test func endMinuteCountsNonPositiveDurationsAsOneMinute() {
        let todo = store.todo()
        #expect(store.block(todo, day: 0, startMinute: 600, plannedMinutes: 45).endMinute == 645)
        #expect(store.block(todo, day: 0, startMinute: 600, plannedMinutes: 0).endMinute == 601)
        #expect(store.block(todo, day: 0, startMinute: 600, plannedMinutes: -15).endMinute == 601)
        #expect(store.block(todo, day: 0, startMinute: nil).endMinute == nil)
    }

    // MARK: Past and current

    @Test func openBlockEndingAtOrBeforeNowIsPast() {
        let block = store.block(store.todo(), day: 0, startMinute: 540, plannedMinutes: 30)
        #expect(!block.isPast(nowMinute: 569))
        #expect(block.isPast(nowMinute: 570))
        #expect(block.isPast(nowMinute: 800))
    }

    @Test func doneBlocksAndOtherDaysAreNeverPast() {
        let done = store.block(store.todo(), day: 0, startMinute: 540, outcome: .done)
        let open = store.block(store.todo(), day: 0, startMinute: 540)
        #expect(!done.isPast(nowMinute: 800))
        #expect(!open.isPast(nowMinute: nil))
    }

    @Test func openBlockSpanningNowIsCurrent() {
        let block = store.block(store.todo(), day: 0, startMinute: 540, plannedMinutes: 30)
        #expect(!block.isCurrent(nowMinute: 539))
        #expect(block.isCurrent(nowMinute: 540))
        #expect(block.isCurrent(nowMinute: 569))
        #expect(!block.isCurrent(nowMinute: 570))
        #expect(!block.isCurrent(nowMinute: nil))
        block.outcome = .done
        #expect(!block.isCurrent(nowMinute: 550))
    }

    // MARK: Mark done and undo

    @Test func markDoneSetsTheBlockAndTheTodo() {
        let block = store.block(store.todo(), day: 0)
        block.markDone(at: store.now)
        #expect(block.outcome == .done)
        #expect(block.completedAt == store.now)
        #expect(block.todo?.completedAt == store.now)
    }

    @Test func markDoneKeepsAnEarlierTodoCompletion() {
        let todo = store.todo()
        let earlier = store.instant(-1)
        todo.completedAt = earlier
        let block = store.block(todo, day: 0)
        block.markDone(at: store.now)
        #expect(block.completedAt == store.now)
        #expect(todo.completedAt == earlier)
    }

    @Test func reopenClearsTheBlockAndTheTodo() {
        let block = store.block(store.todo(), day: 0)
        block.markDone(at: store.now)
        block.actualMinutes = 45
        block.reopen()
        #expect(block.outcome == nil)
        #expect(block.completedAt == nil)
        #expect(block.actualMinutes == nil)
        #expect(block.todo?.completedAt == nil)
    }

    @Test func reopenKeepsTheTodoDoneWhileAnotherBlockIsDone() {
        let todo = store.todo()
        let first = store.block(todo, day: 0, startMinute: 540)
        let second = store.block(todo, day: 0, startMinute: 600)
        first.markDone(at: store.today.start())
        second.markDone(at: store.now)
        second.reopen()
        #expect(todo.completedAt == store.today.start())
        #expect(first.outcome == .done)
    }

    /// The todo had an open block today, so it was never in the backlog; the
    /// tick flips `isOpen` but backlog membership stays the same either way.
    @Test func tickFlipsTodoOpenButNotBacklogMembership() throws {
        let todo = store.todo("Gym")
        let block = store.block(todo, day: 0)
        func backlog() throws -> [String] {
            Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: store.today).map(\.title)
        }
        #expect(try backlog().isEmpty)

        block.markDone(at: store.now)
        #expect(!todo.isOpen)
        #expect(try backlog().isEmpty)

        block.reopen()
        #expect(todo.isOpen)
        #expect(try backlog().isEmpty)
    }

    // MARK: Move and resize

    @Test func openTimedBlocksAreReschedulable() {
        #expect(store.block(store.todo(), day: 0).isReschedulable)
        #expect(!store.block(store.todo(), day: 0, startMinute: nil).isReschedulable)
        let unknown = store.block(store.todo(), day: 0)
        unknown.outcomeRaw = "postponed"
        #expect(!unknown.isReschedulable)
    }

    @Test(arguments: [Block.Outcome.done, .moved, .backlog, .dropped])
    func closedBlocksAreNotReschedulable(outcome: Block.Outcome) {
        #expect(!store.block(store.todo(), day: 0, outcome: outcome).isReschedulable)
    }

    @Test func moveAndResizeChangeTheBlock() {
        let block = store.block(store.todo(), day: 0, startMinute: 540, plannedMinutes: 30)
        #expect(block.move(toStartMinute: 600))
        #expect(block.startMinute == 600)
        #expect(block.resize(toMinutes: 45))
        #expect(block.plannedMinutes == 45)
    }

    @Test func unchangedValuesReturnFalse() {
        let block = store.block(store.todo(), day: 0, startMinute: 540, plannedMinutes: 30)
        #expect(!block.move(toStartMinute: 540))
        #expect(!block.resize(toMinutes: 30))
    }

    @Test func doneAndAnytimeBlocksDontChange() {
        let done = store.block(store.todo(), day: 0, startMinute: 540, plannedMinutes: 30, outcome: .done)
        #expect(!done.move(toStartMinute: 600))
        #expect(!done.resize(toMinutes: 45))
        #expect(done.startMinute == 540)
        #expect(done.plannedMinutes == 30)

        let anytime = store.block(store.todo(), day: 0, startMinute: nil, plannedMinutes: 30)
        #expect(!anytime.move(toStartMinute: 600))
        #expect(!anytime.resize(toMinutes: 45))
        #expect(anytime.startMinute == nil)
        #expect(anytime.plannedMinutes == 30)
    }

    /// A day runs on into the next morning (its `TimelineHours`), so a
    /// block can sit past midnight, up to the end of the day after.
    @Test func moveStaysWithinTheDayAndTheNightAfter() {
        let block = store.block(store.todo(), day: 0, startMinute: 540, plannedMinutes: 60)
        #expect(!block.move(toStartMinute: 2821))
        #expect(!block.move(toStartMinute: -15))
        #expect(block.startMinute == 540)
        #expect(block.move(toStartMinute: 1470))
        #expect(block.move(toStartMinute: 2820))
        #expect(block.move(toStartMinute: 0))
    }

    @Test func resizeRunsOnPastMidnight() {
        let block = store.block(store.todo(), day: 0, startMinute: 23 * 60, plannedMinutes: 60)
        #expect(block.resize(toMinutes: 150))
        #expect(block.endMinute == 25 * 60 + 30)
    }

    @Test func anAnytimeBlockCanBeTimedPastMidnight() {
        let block = store.block(store.todo(), day: 0, startMinute: nil, plannedMinutes: 30)
        #expect(block.makeTimed(atStartMinute: 1470))
        #expect(block.startMinute == 1470)
    }

    @Test func moveCountsNonPositiveDurationsAsOneMinute() {
        let corrupt = store.block(store.todo(), day: 0, startMinute: 540, plannedMinutes: 0)
        #expect(!corrupt.move(toStartMinute: 2880))
        #expect(corrupt.move(toStartMinute: 2879))
    }

    /// A length over a day counts as a day, which can't end past the next one.
    @Test func moveRejectsABlockEndingPastTheNextDay() {
        let block = store.block(store.todo(), day: 0, startMinute: 0, plannedMinutes: 1500)
        #expect(!block.move(toStartMinute: 1441))
        #expect(block.startMinute == 0)
    }

    @Test func resizeStaysWithinTheDay() {
        let block = store.block(store.todo(), day: 0, startMinute: 2820, plannedMinutes: 30)
        #expect(!block.resize(toMinutes: 0))
        #expect(!block.resize(toMinutes: -15))
        #expect(!block.resize(toMinutes: 61))
        #expect(block.plannedMinutes == 30)
        #expect(block.resize(toMinutes: 60))
        #expect(block.resize(toMinutes: 1))
    }

    @Test func resizeLeavesTheEstimateAlone() {
        let todo = store.todo()
        todo.estimateMinutes = 30
        let block = store.block(todo, day: 0, plannedMinutes: 30)
        #expect(block.resize(toMinutes: 90))
        #expect(todo.estimateMinutes == 30)
    }

    @Test func movedBlockStaysOnTheTimelineInItsNewOrder() throws {
        let first = store.block(store.todo("First"), day: 0, startMinute: 540)
        store.block(store.todo("Second"), day: 0, startMinute: 600)
        #expect(first.move(toStartMinute: 660))
        #expect(try timelineTitles() == ["Second", "First"])
    }
}

#if DEBUG
@Suite("Sample events")
struct SampleEventsTests {
    let store: Store

    init() throws { store = try Store() }

    /// The samples are laid out on a day from midnight to midnight.
    static let midnightDay = TimelineHours(start: 0, end: 24)

    /// Whatever the time, the sample events stay on the day and draw: the
    /// visual check depends on the all-day row and the lane both showing.
    @Test(arguments: [0, 12, 23])
    func drawAtAnyHour(hour: Int) {
        let now = Calendar.localGregorian.date(bySettingHour: hour, minute: 50, second: 0, of: store.now)!
        let samples = SampleEvents.events(now: now)
        #expect(DayEvents(events: samples, on: CalendarDay(now), hours: Self.midnightDay).allDay.count == 4)
        // The store's default selection hides the birthday, as on a device.
        let shown = samples.filter { CalendarSelection().isShown(calendarID: $0.calendarID, in: SampleEvents.calendars) }
        let events = DayEvents(events: shown, on: CalendarDay(now), hours: Self.midnightDay)
        #expect(events.allDay.count == 3)
        #expect(events.timed.count == 5)
        #expect(EventLane(events: events.timed, hours: .default).isReserved)
    }

    /// plan-calendar-events E5: tomorrow's samples sit on tomorrow (5 timed, 2
    /// all-day) and read "15h free" whatever the launch hour; today's free
    /// "Lunch with Sam" can spill past midnight at 23:50 but doesn't count.
    @Test(arguments: [0, 12, 23])
    func tomorrowReadsFifteenHoursFree(hour: Int) {
        let calendar = Calendar.localGregorian
        let now = calendar.date(bySettingHour: hour, minute: 50, second: 0, of: store.now)!
        let tomorrow = CalendarDay(now, calendar: calendar).next
        let samples = SampleEvents.events(now: now)
        let own = Set(SampleEvents.tomorrowEvents(now: now).map(\.id))
        let shown = samples.filter { CalendarSelection().isShown(calendarID: $0.calendarID, in: SampleEvents.calendars) }
        let day = DayEvents(events: shown, on: tomorrow, hours: Self.midnightDay)
        #expect(day.timed.filter { own.contains($0.id) }.count == 5)
        #expect(day.allDay.filter { own.contains($0.id) }.count == 2)
        #expect(day.busy.count >= 4)
        #expect(DayCapacity(planned: [], counting: 6 * 60..<24 * 60, busy: day.busy).freeMinutes == 15 * 60)
        #expect(Set(samples.map(\.id)).count == samples.count)
    }
}
#endif
