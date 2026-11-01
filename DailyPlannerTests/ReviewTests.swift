import Foundation
import SwiftData
import Testing

@Suite("Review")
struct ReviewTests {
    let store: Store

    init() throws { store = try Store() }

    func startOfDay(_ offset: Int) -> Date {
        Calendar.current.startOfDay(for: store.day(offset))
    }

    func blocks(on offset: Int) throws -> [Block] {
        Block.review(on: store.day(offset), from: try store.fetch())
    }

    /// A block ticked done on Today, optionally with a confirmed actual time.
    @discardableResult
    func doneBlock(_ todo: Todo, day offset: Int, startMinute: Int? = 9 * 60, actual: Int? = nil) -> Block {
        let block = store.block(todo, day: offset, startMinute: startMinute)
        block.markDone(at: store.day(offset))
        block.actualMinutes = actual
        return block
    }

    func draft(_ choices: [(Block, ReviewChoice)], day offset: Int) throws -> ReviewDraft {
        var draft = ReviewDraft(blocks: try blocks(on: offset))
        for (block, choice) in choices { draft.setChoice(choice, for: block) }
        return draft
    }

    /// Finishes `offset` with Tomorrow landing on `day(1)`.
    func finish(day offset: Int, _ draft: ReviewDraft, now: Date? = nil) throws {
        try DayReview.finish(
            day: store.day(offset), blocks: try store.fetch(), draft: draft,
            targetDay: store.day(1), now: now ?? store.now, in: store.context
        )
    }

    func blocks(of todo: Todo, on offset: Int) -> [Block] {
        (todo.blocks ?? []).filter { Calendar.current.startOfDay(for: $0.day) == startOfDay(offset) }
    }

    // MARK: Blocks in a review

    @Test func reviewKeepsAnytimeAndClosedBlocksTimedFirst() throws {
        store.block(store.todo("Anytime"), day: -1, startMinute: nil)
        store.block(store.todo("Late"), day: -1, startMinute: 14 * 60, outcome: .moved)
        store.block(store.todo("Early"), day: -1, startMinute: 8 * 60)
        #expect(try blocks(on: -1).compactMap(\.todo?.title) == ["Early", "Late", "Anytime"])
    }

    @Test func reviewDropsOtherDaysAndOrphans() throws {
        store.block(store.todo("Two days ago"), day: -2)
        store.block(store.todo("Today"), day: 0)
        store.block(store.todo("Orphan"), day: -1).todo = nil
        store.block(store.todo("Yesterday"), day: -1)
        #expect(try blocks(on: -1).compactMap(\.todo?.title) == ["Yesterday"])
    }

    // MARK: Draft

    @Test func draftPrefillsOnlyConfirmedDoneBlocks() throws {
        let open = store.block(store.todo(), day: -1)
        let unconfirmed = doneBlock(store.todo(), day: -1)
        let confirmed = doneBlock(store.todo(), day: -1, actual: 40)
        let closed = [Block.Outcome.moved, .backlog, .dropped].map { store.block(store.todo(), day: -1, outcome: $0) }
        let draft = ReviewDraft(blocks: try blocks(on: -1))
        #expect(draft.choice(for: open) == nil)
        #expect(draft.choice(for: unconfirmed) == nil)
        #expect(draft.choice(for: confirmed) == .done(actualMinutes: 40))
        for block in closed {
            #expect(draft.choice(for: block) == nil)
            #expect(block.isReviewLocked)
        }
        #expect(!open.isReviewLocked && !unconfirmed.isReviewLocked && !confirmed.isReviewLocked)
    }

    @Test func draftIsCompleteOnlyWhenEveryUnlockedBlockHasAChoice() throws {
        let open = store.block(store.todo(), day: -1)
        let done = doneBlock(store.todo(), day: -1)
        store.block(store.todo(), day: -1, outcome: .dropped)
        var draft = ReviewDraft(blocks: try blocks(on: -1))
        #expect(!draft.isComplete(for: try blocks(on: -1)))
        draft.setChoice(.backlog, for: open)
        #expect(!draft.isComplete(for: try blocks(on: -1)))
        draft.setChoice(.done(actualMinutes: 30), for: done)
        #expect(draft.isComplete(for: try blocks(on: -1)))
        draft.setChoice(nil, for: open)
        #expect(!draft.isComplete(for: try blocks(on: -1)))
    }

    @Test func newBlockNeedsAChoiceAndVanishedOnesDontCount() throws {
        let gone = store.block(store.todo(), day: -1)
        let kept = store.block(store.todo(), day: -1)
        let draft = try draft([(gone, .backlog), (kept, .backlog)], day: -1)
        gone.todo = nil
        #expect(draft.isComplete(for: try blocks(on: -1)))
        store.block(store.todo(), day: -1)
        #expect(!draft.isComplete(for: try blocks(on: -1)))
    }

    /// Another day's Drop can close a block while its day is being reviewed.
    @Test func choiceForANewlyLockedBlockIsIgnored() throws {
        let block = store.block(store.todo(), day: -1)
        let draft = try draft([(block, .tomorrow)], day: -1)
        block.outcome = .dropped
        #expect(draft.choice(for: block) == nil)
        #expect(draft.isComplete(for: try blocks(on: -1)))
        try finish(day: -1, draft)
        #expect(block.outcome == .dropped)
        #expect(try blocks(on: 1).isEmpty)
    }

    @Test func confirmedBlockUntickedOnTodayNeedsAFreshChoice() throws {
        let block = doneBlock(store.todo(), day: -1, actual: 45)
        let draft = ReviewDraft(blocks: try blocks(on: -1))
        block.reopen()
        #expect(draft.choice(for: block) == nil)
        #expect(!draft.isComplete(for: try blocks(on: -1)))
        try finish(day: -1, draft)
        #expect(block.isOpen)
    }

    @Test func choiceMadeWhileOpenExpiresWhenTickedOnToday() throws {
        let block = store.block(store.todo(), day: -1)
        let draft = try draft([(block, .backlog)], day: -1)
        block.markDone(at: store.now)
        #expect(draft.choice(for: block) == nil)
        try finish(day: -1, draft)
        #expect(block.outcome == .done)
    }

    @Test func adjustedStepsAndClampsTheActualTime() {
        #expect(ReviewChoice.adjusted(45, by: 15) == 60)
        #expect(ReviewChoice.adjusted(45, by: -15) == 30)
        #expect(ReviewChoice.adjusted(15, by: -30) == 5)
        #expect(ReviewChoice.adjusted(5, by: -15) == 5)
        #expect(ReviewChoice.adjusted(1430, by: 60) == 1440)
    }

    // MARK: Finish

    @Test func doneOnADoneBlockSetsActualTimeAndKeepsCompletion() throws {
        let block = doneBlock(store.todo(), day: -1)
        try finish(day: -1, try draft([(block, .done(actualMinutes: 50))], day: -1))
        #expect(block.actualMinutes == 50)
        #expect(block.completedAt == store.day(-1))
        #expect(block.todo?.completedAt == store.day(-1))
    }

    @Test func doneOnAnOpenBlockMarksItAndItsTodoDone() throws {
        let block = store.block(store.todo(), day: -1)
        try finish(day: -1, try draft([(block, .done(actualMinutes: 20))], day: -1))
        #expect(block.outcome == .done)
        #expect(block.actualMinutes == 20)
        #expect(block.todo?.completedAt == store.now)
    }

    @Test func tomorrowFromAnOldDayLandsOnTheTargetDay() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -3, startMinute: 9 * 60, plannedMinutes: 45)
        try finish(day: -3, try draft([(block, .tomorrow)], day: -3))
        #expect(block.outcome == .moved)
        let moved = try #require(blocks(of: todo, on: 1).first)
        #expect(blocks(of: todo, on: 1).count == 1)
        #expect(moved.isOpen)
        #expect(moved.startMinute == 9 * 60)
        #expect(moved.plannedMinutes == 45)
        #expect(blocks(of: todo, on: -2).isEmpty)
    }

    @Test func tomorrowKeepsAnAnytimeBlockAnytime() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1, startMinute: nil, plannedMinutes: 60)
        try finish(day: -1, try draft([(block, .tomorrow)], day: -1))
        let moved = try #require(blocks(of: todo, on: 1).first)
        #expect(moved.startMinute == nil)
        #expect(moved.plannedMinutes == 60)
    }

    @Test func tomorrowCreatesNoSecondBlockOnTheTargetDay() throws {
        let twice = store.todo("Twice")
        let first = store.block(twice, day: -1, startMinute: 9 * 60)
        let second = store.block(twice, day: -1, startMinute: 15 * 60)
        let planned = store.todo("Planned")
        let block = store.block(planned, day: -1)
        store.block(planned, day: 1, startMinute: 11 * 60)
        try finish(day: -1, try draft([(first, .tomorrow), (second, .tomorrow), (block, .tomorrow)], day: -1))
        #expect(blocks(of: twice, on: 1).count == 1)
        #expect(blocks(of: planned, on: 1).map(\.startMinute) == [11 * 60])
    }

    @Test func backlogPutsTheTodoBackInTheBacklog() throws {
        let block = store.block(store.todo("Missed"), day: -1)
        try finish(day: -1, try draft([(block, .backlog)], day: -1))
        #expect(block.outcome == .backlog)
        #expect(Todo.backlog(from: try store.fetch(), today: store.now).map(\.title) == ["Missed"])
    }

    @Test(arguments: [ReviewChoice.tomorrow, .backlog, .drop])
    func notDoneChoicesUndoATickAndClearTheActualTime(choice: ReviewChoice) throws {
        let block = doneBlock(store.todo(), day: -1, actual: 30)
        try finish(day: -1, try draft([(block, choice)], day: -1))
        #expect(block.outcome != .done)
        #expect(block.actualMinutes == nil)
        #expect(block.completedAt == nil)
        #expect(block.todo?.completedAt == nil)
    }

    /// The task was done through another block, so it stays completed.
    @Test func backlogOnADoneBlockKeepsCompletionFromAnotherDoneBlock() throws {
        let todo = store.todo()
        doneBlock(todo, day: -2, actual: 30)
        let block = doneBlock(todo, day: -1, actual: 20)
        try finish(day: -1, try draft([(block, .backlog)], day: -1))
        #expect(block.outcome == .backlog)
        #expect(block.completedAt == nil)
        #expect(todo.completedAt == store.day(-2))
    }

    @Test func dropCancelsTheTodoAndClosesItsOtherOpenBlocks() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1)
        let later = store.block(todo, day: 1)
        try finish(day: -1, try draft([(block, .drop)], day: -1))
        #expect(block.outcome == .dropped)
        #expect(todo.cancelledAt == store.now)
        #expect(later.outcome == .dropped)
    }

    @Test func dropWinsOverTomorrowForTheSameTodo() throws {
        let todo = store.todo()
        let moved = store.block(todo, day: -1, startMinute: 9 * 60)
        let dropped = store.block(todo, day: -1, startMinute: 15 * 60)
        try finish(day: -1, try draft([(moved, .tomorrow), (dropped, .drop)], day: -1))
        #expect((todo.blocks ?? []).allSatisfy { !$0.isOpen })
        #expect(todo.cancelledAt == store.now)
    }

    /// Backlog closes only the reviewed block; the task stays where it's planned.
    @Test func backlogLeavesALaterPlannedBlockAlone() throws {
        let todo = store.todo("Planned")
        let block = store.block(todo, day: -1)
        let later = store.block(todo, day: 1)
        try finish(day: -1, try draft([(block, .backlog)], day: -1))
        #expect(later.isOpen)
        #expect(Todo.backlog(from: try store.fetch(), today: store.now).isEmpty)
    }

    /// A task done once can still need more work.
    @Test func tomorrowOnACompletedTodoKeepsItCompleted() throws {
        let todo = store.todo()
        doneBlock(todo, day: -2, actual: 30)
        let block = store.block(todo, day: -1)
        try finish(day: -1, try draft([(block, .tomorrow)], day: -1))
        #expect(blocks(of: todo, on: 1).first?.isOpen == true)
        #expect(todo.completedAt == store.day(-2))
    }

    @Test func finishInsertsOneReviewAndTouchesItWhenRepeated() throws {
        let block = store.block(store.todo(), day: -1)
        try finish(day: -1, try draft([(block, .backlog)], day: -1))
        var reviews: [DayReview] = try store.fetch()
        #expect(reviews.map(\.day) == [startOfDay(-1)])
        #expect(reviews.first?.reviewedAt == store.now)

        let later = store.now.addingTimeInterval(3600)
        try finish(day: -1, ReviewDraft(blocks: try blocks(on: -1)), now: later)
        reviews = try store.fetch()
        #expect(reviews.count == 1)
        #expect(reviews.first?.reviewedAt == later)
        let unreviewed = DayReview.unreviewedDays(
            blocks: try store.fetch(), reviews: reviews, today: store.now, includingToday: true
        )
        #expect(!unreviewed.contains(startOfDay(-1)))
    }
}
