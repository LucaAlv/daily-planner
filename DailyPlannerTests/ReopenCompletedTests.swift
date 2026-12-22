import Foundation
import os
import SwiftData
import Testing

/// reopen-completed: Reopen on a recently completed task, and the list it's in.
@Suite("Reopen completed")
struct ReopenCompletedTests {
    let store: Store
    let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "ReopenCompletedTests")

    init() throws { store = try Store() }

    var today: CalendarDay { store.today }

    /// The first instant of the day `offset` days from today.
    func startOfDay(_ offset: Int) -> Date {
        store.day(offset).start()
    }

    func backlog() throws -> [Todo] {
        Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today)
    }

    func unreviewedDays() throws -> [CalendarDay] {
        DayReview.unreviewedDays(
            blocks: try store.fetch(), reviews: try store.fetch(), today: today, includingToday: false
        )
    }

    /// A block ticked on its day and, unless `actual` is nil, reviewed as done.
    @discardableResult
    func doneBlock(_ todo: Todo, day offset: Int, actual: Int? = 40) -> Block {
        let block = store.block(todo, day: offset)
        block.markDone(at: store.instant(offset))
        block.actualMinutes = actual
        return block
    }

    // MARK: reopen

    /// The tick's day was reviewed; Reopen puts the block back under Not done
    /// there, so the day is reviewed again.
    @Test func reopenOnAReviewedPastDayReturnsTheDayToReview() throws {
        let todo = store.todo("Call the bank")
        let block = doneBlock(todo, day: -2)
        store.review(day: -2)
        try store.context.save()
        #expect(try unreviewedDays().isEmpty)

        let reopening = try todo.reopen(today: today, in: store.context)

        #expect(reopening == Todo.Reopening(reviewDays: [store.day(-2)], plannedDay: nil))
        #expect(block.isOpen)
        #expect(block.completedAt == nil)
        #expect(block.actualMinutes == nil)
        #expect(todo.completedAt == nil)
        #expect(todo.isOpen)
        #expect(!store.context.hasChanges)
        #expect(try backlog().map(\.id) == [todo.id])
        #expect(try unreviewedDays() == [store.day(-2)])
        #expect(Block.review(on: store.day(-2), from: try store.fetch()).allSatisfy(\.isUndecided))
    }

    /// The reopened day takes an outcome and finishes again, onto the same
    /// review, and the task stays open.
    @Test func reopenedDayFinishesAgainOntoItsReview() throws {
        let todo = store.todo()
        let block = doneBlock(todo, day: -2)
        store.review(day: -2)
        try store.context.save()
        try todo.reopen(today: today, in: store.context)

        var draft = ReviewDraft()
        // Reopened, so no confirmed time is prefilled and the row asks again.
        #expect(draft.choice(for: block) == nil)
        draft.setChoice(.backlog, for: block)
        try DayReview.finish(
            day: store.day(-2), blocks: try store.fetch(), draft: draft,
            targetDay: store.day(0), now: store.now, in: store.context
        )

        #expect(block.outcome == .backlog)
        #expect(try store.fetch(FetchDescriptor<DayReview>()).count == 1)
        #expect(try unreviewedDays().isEmpty)
        #expect(try backlog().map(\.id) == [todo.id])
    }

    /// The tick was right after all: Done in the re-review ticks the block
    /// again, completes the task, finishes onto the same review, and, as it
    /// finishes the task, deletes its open later block (D16).
    @Test func reopenedBlockMarkedDoneAgainCompletesTheTask() throws {
        let todo = store.todo()
        let block = doneBlock(todo, day: -2)
        store.review(day: -2)
        let later = store.block(todo, day: 1)
        try store.context.save()
        try todo.reopen(today: today, in: store.context)
        #expect(later.isOpen)

        var draft = ReviewDraft()
        #expect(draft.choice(for: block) == nil)
        draft.setChoice(.done(actualMinutes: 30), for: block)
        try DayReview.finish(
            day: store.day(-2), blocks: try store.fetch(), draft: draft,
            targetDay: store.day(0), now: store.now, in: store.context
        )

        #expect(block.outcome == .done)
        #expect(block.actualMinutes == 30)
        #expect(todo.completedAt == store.now)
        #expect(try store.fetch(FetchDescriptor<DayReview>()).count == 1)
        #expect(try store.fetch(FetchDescriptor<Block>()).map(\.id) == [block.id])
        #expect(todo.blocks?.count == 1)
        #expect(try unreviewedDays().isEmpty)
    }

    @Test func reopenOnTodayLeavesTheBlockOpenOnToday() throws {
        let todo = store.todo()
        let block = doneBlock(todo, day: 0, actual: nil)

        let reopening = try todo.reopen(today: today, in: store.context)

        #expect(reopening == Todo.Reopening(reviewDays: [], plannedDay: today))
        #expect(block.isOpen)
        #expect(todo.isOpen)
        #expect(Block.timeline(on: today, from: try store.fetch()).map(\.id) == [block.id])
        #expect(try backlog().isEmpty)
    }

    @Test func reopenWithoutABlockReturnsTheTaskToTheBacklog() throws {
        let todo = store.todo("Renew passport")
        #expect(try todo.complete(today: today, now: store.now, in: store.context))

        let reopening = try todo.reopen(today: today, in: store.context)

        #expect(reopening == Todo.Reopening(reviewDays: [], plannedDay: nil))
        #expect(todo.completedAt == nil)
        #expect(!store.context.hasChanges)
        #expect(try backlog().map(\.id) == [todo.id])
    }

    /// `Block.reopen` keeps the task completed while another block is done,
    /// so every done block goes, or a later untick would leave it completed.
    @Test func reopenReopensEveryDoneBlock() throws {
        let todo = store.todo()
        let first = doneBlock(todo, day: -3)
        let second = doneBlock(todo, day: -1)
        store.review(day: -3)
        store.review(day: -1)

        let reopening = try todo.reopen(today: today, in: store.context)

        #expect(reopening?.reviewDays == [store.day(-3), store.day(-1)])
        #expect(first.isOpen && second.isOpen)
        #expect(reopening?.clearedTimes == [Todo.ClearedTime(day: store.day(-3), minutes: 40)])
        #expect(todo.completedAt == nil)
        #expect(try unreviewedDays() == [store.day(-3), store.day(-1)])
    }

    /// Tuesday's session was really done, with 45 minutes confirmed;
    /// Wednesday's tick was the mistake. Both reopen (only done blocks carry
    /// a time), and Tuesday's time is reported so it can be entered again.
    /// The latest tick's own time isn't: that block wasn't done.
    @Test func reopenReportsTheConfirmedTimesItClearsFromOtherBlocks() throws {
        let todo = store.todo()
        let real = doneBlock(todo, day: -3, actual: 45)
        let mistake = doneBlock(todo, day: -2, actual: 30)
        let reopening = try todo.reopen(today: today, in: store.context)

        #expect(reopening?.clearedTimes == [Todo.ClearedTime(day: store.day(-3), minutes: 45)])
        #expect(real.isOpen && real.actualMinutes == nil)
        #expect(mistake.isOpen && mistake.actualMinutes == nil)
    }

    /// D16 deleted the later block when the review Done finished the task;
    /// Reopen can't bring it back. Reviewed outcomes other than done stay.
    @Test func reopenLeavesOtherOutcomesAndDoesNotRestoreDeletedBlocks() throws {
        let todo = store.todo()
        let moved = store.block(todo, day: -3, outcome: .moved)
        let sentBack = store.block(todo, day: -2, outcome: .backlog)
        let missed = store.block(todo, day: -1)
        store.block(todo, day: 1)
        store.review(day: -3)
        store.review(day: -2)
        try store.context.save()
        var draft = ReviewDraft()
        draft.setChoice(.done(actualMinutes: 30), for: missed)
        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(), draft: draft,
            targetDay: store.day(0), now: store.now, in: store.context
        )
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 3)

        let reopening = try todo.reopen(today: today, in: store.context)

        #expect(reopening == Todo.Reopening(reviewDays: [store.day(-1)], plannedDay: nil))
        #expect(moved.outcome == .moved)
        #expect(sentBack.outcome == .backlog)
        #expect(missed.isOpen)
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 3)
        #expect(try backlog().map(\.id) == [todo.id])
    }

    /// Review's Tomorrow on a completed task planned more work
    /// (`Block.committed`): the task is open again, planned on that day.
    @Test func reopenNamesAnOpenLaterBlocksDay() throws {
        let todo = store.todo()
        doneBlock(todo, day: -1)
        store.review(day: -1)
        let later = store.block(todo, day: 2)

        let reopening = try todo.reopen(today: today, in: store.context)

        #expect(reopening == Todo.Reopening(reviewDays: [store.day(-1)], plannedDay: store.day(2)))
        #expect(later.isOpen)
        #expect(try backlog().isEmpty)
    }

    @Test func reopenRefusesAnOpenOrCancelledTask() throws {
        let open = store.todo("Open")
        let dropped = store.todo("Dropped")
        let block = doneBlock(dropped, day: -1)
        dropped.cancelledAt = store.now

        #expect(!open.isReopenable)
        #expect(!dropped.isReopenable)
        #expect(try open.reopen(today: today, in: store.context) == nil)
        #expect(try dropped.reopen(today: today, in: store.context) == nil)
        #expect(dropped.completedAt != nil)
        #expect(block.outcome == .done)
    }

    /// As `Todo.complete`: nothing is rolled back, so the change stays
    /// pending and another todo's unsaved tick survives.
    @Test func failedReopenLeavesTheChangePendingAndOtherEditsAlone() throws {
        let today = CalendarDay(.now)
        let yesterday = today.previous
        let store = try ReadOnlyStore {
            let done = Todo(title: "Done", backlogSortIndex: 0)
            $0.insert(done)
            let block = Block(todo: done, day: yesterday, startMinute: 600, plannedMinutes: 30)
            $0.insert(block)
            block.markDone(at: yesterday.start())
            let other = Todo(title: "Ticked", backlogSortIndex: 1)
            $0.insert(other)
            $0.insert(Block(todo: other, day: today, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first { $0.title == "Done" })
        let other = try #require(try store.fetch(FetchDescriptor<Todo>()).first { $0.title == "Ticked" })
        let otherBlock = try #require(other.blocks?.first)
        otherBlock.markDone(at: .now)

        #expect(throws: (any Error).self) { try todo.reopen(today: today, in: store.context) }
        #expect(todo.completedAt == nil)
        #expect(todo.blocks?.first?.isOpen == true)
        #expect(otherBlock.outcome == .done)
    }

    /// A done task with a done block yesterday and an open one tomorrow,
    /// in a store that refuses every save.
    func readOnlyStoreWithADoneTask(today: CalendarDay) throws -> (store: ReadOnlyStore, todo: Todo) {
        let yesterday = today.previous
        let store = try ReadOnlyStore {
            let done = Todo(title: "Done", backlogSortIndex: 0)
            $0.insert(done)
            let block = Block(todo: done, day: yesterday, startMinute: 600, plannedMinutes: 30)
            $0.insert(block)
            block.markDone(at: yesterday.start())
            $0.insert(Block(todo: done, day: yesterday.next.next, startMinute: 600, plannedMinutes: 30))
        }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        return (store, todo)
    }

    /// The change was made and stays pending, so the caller still says where
    /// the task went, as `BacklogUndo.SaveFailed` carries the undo.
    @Test func failedReopenStillSaysWhereTheTaskWent() throws {
        let today = CalendarDay(.now)
        let (store, todo) = try readOnlyStoreWithADoneTask(today: today)
        defer { store.remove() }

        let failed = try #require(throws: Todo.ReopenSaveFailed.self) {
            try todo.reopen(today: today, in: store.context)
        }

        #expect(failed.reopening == Todo.Reopening(reviewDays: [today.previous], plannedDay: today.next))
        #expect(store.context.hasChanges)
        #expect(todo.completedAt == nil)
    }

    /// The seam for the note appearing together with the alert: the view
    /// feeds this return value to `reopenNote` and `ReopenNote.announce`.
    @Test func failedReopenShowsTheAlertAndStillReturnsTheReopening() throws {
        let today = CalendarDay(.now)
        let (store, todo) = try readOnlyStoreWithADoneTask(today: today)
        defer { store.remove() }
        var alert = SaveFailureAlert()

        let reopening = alert.attemptReopen(logger: logger, "Reopening a todo") {
            try todo.reopen(today: today, in: store.context)
        }

        #expect(reopening == Todo.Reopening(reviewDays: [today.previous], plannedDay: today.next))
        #expect(alert.isPresented)
    }

    /// A reopen that saved re-arms a dismissed alert; one that was refused
    /// saved nothing, so the alert stays quiet.
    @Test func attemptReopenRearmsTheAlertOnlyWhenItReopens() throws {
        let done = store.todo("Done")
        doneBlock(done, day: -1)
        let open = store.todo("Open")
        try store.context.save()
        var alert = SaveFailureAlert()
        alert.report()
        alert.isPresented = false

        let refused = alert.attemptReopen(logger: logger, "Reopening a todo") {
            try open.reopen(today: today, in: store.context)
        }
        #expect(refused == nil)
        alert.report()
        #expect(!alert.isPresented)

        let reopened = alert.attemptReopen(logger: logger, "Reopening a todo") {
            try done.reopen(today: today, in: store.context)
        }
        #expect(reopened == Todo.Reopening(reviewDays: [store.day(-1)], plannedDay: nil))
        alert.report()
        #expect(alert.isPresented)
    }

    // Value: protects=an error other than ReopenSaveFailed shows the alert and returns no reopening; fails_when=the generic catch stops reporting or returns a reopening; why_new=only refusals, successes and ReopenSaveFailed were tested; seam=none; no_claim=no production path is known to throw another error here
    @Test func attemptReopenReportsAnotherThrowAndReturnsNothing() {
        var alert = SaveFailureAlert()
        struct Failure: Error {}

        let reopening = alert.attemptReopen(logger: logger, "Reopening a todo") { throw Failure() }

        #expect(reopening == nil)
        #expect(alert.isPresented)
    }

    // MARK: the list

    /// Both fetches, put together as the list does.
    func recentlyCompleted() throws -> [Todo] {
        Todo.recentlyCompleted(
            todos: try store.fetch(Todo.recentlyCompletedDescriptor(today: today)),
            doneBlocks: try store.fetch(Todo.recentlyDoneBlocksDescriptor(today: today)),
            today: today
        )
    }

    /// The accuracy figure's 14 days, today included: 13 days back is in.
    @Test func recentlyCompletedIsTheLast14DaysNewestFirstAndNotCancelled() throws {
        let edge = store.todo("13 days ago")
        edge.completedAt = startOfDay(-13)
        let old = store.todo("14 days ago")
        old.completedAt = Calendar.localGregorian.date(byAdding: .second, value: -1, to: startOfDay(-13))
        let newest = store.todo("Today")
        newest.completedAt = store.now
        let middle = store.todo("Last week")
        middle.completedAt = store.instant(-7)
        let dropped = store.todo("Dropped")
        dropped.completedAt = store.instant(-1)
        dropped.cancelledAt = store.instant(-1)
        store.todo("Open")

        #expect(try recentlyCompleted().map(\.title) == ["Today", "Last week", "13 days ago"])
        #expect(edge.isRecentlyCompleted(today: today))
        #expect(!old.isRecentlyCompleted(today: today))
        #expect(!dropped.isRecentlyCompleted(today: today))
    }

    /// `markDone` keeps the first completion, 16 days back; a leftover block
    /// ticked by mistake two days ago, and reviewed, still lists the task,
    /// by that tick.
    @Test func recentlyCompletedFollowsTheLatestTick() throws {
        let todo = store.todo("Ticked again")
        doneBlock(todo, day: -16)
        store.review(day: -16)
        let leftover = doneBlock(todo, day: -2)
        store.review(day: -2)
        let between = store.todo("Completed five days ago")
        between.completedAt = store.instant(-5)
        let stale = store.todo("Ticked long ago")
        doneBlock(stale, day: -20)

        #expect(todo.completedAt == store.instant(-16))
        #expect(todo.latestCompletion == leftover.completedAt)
        #expect(try recentlyCompleted().map(\.title) == ["Ticked again", "Completed five days ago"])
        #expect(!stale.isRecentlyCompleted(today: today))
    }

    /// A task completed without a block goes by its own date, and one found
    /// by both fetches is listed once.
    @Test func recentlyCompletedListsEachTaskOnce() throws {
        let both = store.todo("Ticked yesterday")
        doneBlock(both, day: -1)
        let backlog = store.todo("Completed from the backlog")
        backlog.completedAt = store.instant(-3)

        #expect(try recentlyCompleted().map(\.title) == ["Ticked yesterday", "Completed from the backlog"])
        #expect(backlog.latestCompletion == store.instant(-3))
    }

    // MARK: the line

    let us = Locale(identifier: "en_US")

    func note(_ reviewDays: [Int], planned: Int? = nil) -> String {
        ReopenNote.reopened(
            title: "Call the bank",
            reopening: Todo.Reopening(reviewDays: reviewDays.map(store.day), plannedDay: planned.map(store.day)),
            today: today, locale: us
        )
    }

    /// `store.now` is a Sunday.
    @Test func noteSaysWhereTheTaskWent() {
        #expect(note([]) == "Call the bank is back in the backlog.")
        #expect(note([], planned: 0) == "Call the bank is back on Today.")
        #expect(note([], planned: 1) == "Call the bank is open again, planned for tomorrow.")
        #expect(note([], planned: 3) == "Call the bank is open again, planned for Wednesday.")
    }

    @Test func noteNamesTheDaysBackInReview() {
        #expect(note([-1]) == "Call the bank is back in the backlog. Saturday is back in Review, on the Plan tab.")
        #expect(
            note([-3, -1], planned: 2)
                == "Call the bank is open again, planned for Tuesday. Thursday and Saturday are back in Review, on the Plan tab."
        )
        #expect(note([-9]).hasSuffix(" Friday, March 20 is back in Review, on the Plan tab."))
    }

    @Test func noteNamesTheConfirmedTimesItCleared() {
        func note(_ cleared: [(day: Int, minutes: Int)]) -> String {
            ReopenNote.reopened(
                title: "Call the bank",
                reopening: Todo.Reopening(
                    reviewDays: [store.day(-1)], plannedDay: nil,
                    clearedTimes: cleared.map { Todo.ClearedTime(day: store.day($0.day), minutes: $0.minutes) }
                ),
                today: today, locale: us
            )
        }
        #expect(!note([]).contains("Cleared"))
        #expect(
            note([(-3, 45)])
                == "Call the bank is back in the backlog. Saturday is back in Review, on the Plan tab. Cleared the confirmed time of Thursday (45 minutes)."
        )
        #expect(note([(0, 45)]).hasSuffix(" Cleared the confirmed time of today (45 minutes)."))
        #expect(note([(-3, 45), (-2, 90)]).hasSuffix(
            " Cleared the confirmed times of Thursday (45 minutes) and Friday (1 hour 30 minutes)."
        ))
    }
}
