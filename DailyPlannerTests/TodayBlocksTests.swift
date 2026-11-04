import Foundation
import SwiftData
import Testing

@Suite("Today blocks")
struct TodayBlocksTests {
    let store: Store

    init() throws { store = try Store() }

    func timelineTitles() throws -> [String] {
        Block.timeline(on: store.now, from: try store.fetch()).compactMap(\.todo?.title)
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
        let earlier = store.day(-1)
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
        first.markDone(at: store.day(0))
        second.markDone(at: store.now)
        second.reopen()
        #expect(todo.completedAt == store.day(0))
        #expect(first.outcome == .done)
    }

    /// The todo had an open block today, so it was never in the backlog; the
    /// tick flips `isOpen` but backlog membership stays the same either way.
    @Test func tickFlipsTodoOpenButNotBacklogMembership() throws {
        let todo = store.todo("Gym")
        let block = store.block(todo, day: 0)
        func backlog() throws -> [String] {
            Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: store.now).map(\.title)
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

    @Test func moveStaysWithinTheDay() {
        let block = store.block(store.todo(), day: 0, startMinute: 540, plannedMinutes: 60)
        #expect(!block.move(toStartMinute: 1381))
        #expect(!block.move(toStartMinute: -15))
        #expect(block.startMinute == 540)
        #expect(block.move(toStartMinute: 1380))
        #expect(block.move(toStartMinute: 0))
    }

    @Test func moveCountsNonPositiveDurationsAsOneMinute() {
        let corrupt = store.block(store.todo(), day: 0, startMinute: 540, plannedMinutes: 0)
        #expect(!corrupt.move(toStartMinute: 1440))
        #expect(corrupt.move(toStartMinute: 1439))
    }

    @Test func moveRejectsABlockLongerThanTheDay() {
        let block = store.block(store.todo(), day: 0, startMinute: 0, plannedMinutes: 1500)
        #expect(!block.move(toStartMinute: 60))
        #expect(block.startMinute == 0)
    }

    @Test func resizeStaysWithinTheDay() {
        let block = store.block(store.todo(), day: 0, startMinute: 1380, plannedMinutes: 30)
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
@Suite("Debug seed")
struct DebugSeedTests {
    let store: Store

    init() throws { store = try Store() }

    @Test func seedsTodaysTimedBlocksIntoAnEmptyStore() throws {
        #expect(try DebugSeed.seedTodayIfEmpty(in: store.context, now: store.now))
        let blocks: [Block] = try store.fetch()
        #expect(blocks.count == DebugSeed.blockCount)
        #expect(Block.timeline(on: store.now, from: blocks).count == DebugSeed.blockCount)
        #expect(blocks.contains { $0.outcome == .done })
    }

    /// Late in the day the seed still fits before midnight.
    @Test func seedStaysWithinTheDay() throws {
        let lateEvening = Calendar.current.date(bySettingHour: 23, minute: 50, second: 0, of: store.now)!
        #expect(try DebugSeed.seedTodayIfEmpty(in: store.context, now: lateEvening))
        let blocks: [Block] = try store.fetch()
        #expect(blocks.allSatisfy { ($0.startMinute ?? -1) >= 0 && ($0.endMinute ?? .max) <= 24 * 60 })
    }

    @Test func storeWithTodosButNoBlocksGetsNothing() throws {
        store.todo("Real task")
        #expect(try !DebugSeed.seedTodayIfEmpty(in: store.context, now: store.now))
        #expect(try store.fetch(FetchDescriptor<Todo>()).count == 1)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }

    @Test func storeWithBlocksGetsNothing() throws {
        store.block(store.todo(), day: -1)
        #expect(try !DebugSeed.seedTodayIfEmpty(in: store.context, now: store.now))
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 1)
    }

    /// Whatever the time, the sample events stay on the day and draw: the
    /// visual check depends on the all-day row and the lane both showing.
    @Test(arguments: [0, 12, 23])
    func eventSeedDrawsAtAnyHour(hour: Int) {
        let now = Calendar.current.date(bySettingHour: hour, minute: 50, second: 0, of: store.now)!
        let events = DayEvents(events: DebugSeed.events(now: now), on: now)
        #expect(events.allDay.count == 3)
        #expect(events.timed.count == 5)
        #expect(EventLane(events: events.timed, hours: .default).isReserved)
    }
}
#endif
