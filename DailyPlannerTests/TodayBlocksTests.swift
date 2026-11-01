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
}
#endif
