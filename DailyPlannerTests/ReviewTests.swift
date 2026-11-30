import Foundation
import SwiftData
import Testing

@Suite("Review")
struct ReviewTests {
    let store: Store

    init() throws { store = try Store() }

    func blocks(on offset: Int) throws -> [Block] {
        Block.review(on: store.day(offset), from: try store.fetch())
    }

    /// A block ticked done on Today, optionally with a confirmed actual time.
    @discardableResult
    func doneBlock(_ todo: Todo, day offset: Int, startMinute: Int? = 9 * 60, actual: Int? = nil) -> Block {
        let block = store.block(todo, day: offset, startMinute: startMinute)
        block.markDone(at: store.instant(offset))
        block.actualMinutes = actual
        return block
    }

    func draft(_ choices: [(Block, ReviewChoice)], day offset: Int) throws -> ReviewDraft {
        var draft = ReviewDraft()
        for (block, choice) in choices { draft.setChoice(choice, for: block) }
        return draft
    }

    /// Finishes `offset` with Tomorrow landing on `day(target)`: tomorrow,
    /// as in the evening session, unless given.
    func finish(day offset: Int, _ draft: ReviewDraft, now: Date? = nil, target: Int = 1) throws {
        try DayReview.finish(
            day: store.day(offset), blocks: try store.fetch(), draft: draft,
            targetDay: store.day(target), now: now ?? store.now, in: store.context
        )
    }

    func blocks(of todo: Todo, on offset: Int) -> [Block] {
        (todo.blocks ?? []).filter { $0.day == store.day(offset) }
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

    @Test func storedTimeAppliesOnlyToConfirmedDoneBlocks() throws {
        let open = store.block(store.todo(), day: -1)
        let unconfirmed = doneBlock(store.todo(), day: -1)
        let confirmed = doneBlock(store.todo(), day: -1, actual: 40)
        let closed = [Block.Outcome.moved, .backlog, .dropped].map { store.block(store.todo(), day: -1, outcome: $0) }
        let draft = ReviewDraft()
        #expect(draft.choice(for: open) == nil)
        #expect(draft.choice(for: unconfirmed) == nil)
        #expect(draft.choice(for: confirmed) == .done(actualMinutes: 40))
        #expect(!draft.isChosenHere(confirmed))
        for block in closed {
            #expect(draft.choice(for: block) == nil)
            #expect(block.isReviewLocked)
        }
        #expect(!open.isReviewLocked && !unconfirmed.isReviewLocked && !confirmed.isReviewLocked)
    }

    /// A stored time outside 5...1440 shows clamped.
    @Test(arguments: [(3, 5), (2000, 1440), (40, 40)] as [(Int, Int)])
    func storedTimeShowsClamped(stored: Int, shown: Int) throws {
        let block = doneBlock(store.todo(), day: -1, actual: stored)
        #expect(ReviewDraft().choice(for: block) == .done(actualMinutes: shown))
    }

    /// Before CloudKit: Finish keeps a stored time the review didn't change,
    /// even outside the range, so re-reviewing a day on an older build can't
    /// cut down a time a newer build allows.
    @Test func finishKeepsAnUnchangedStoredTimeOutsideTheRange() throws {
        let block = doneBlock(store.todo(), day: -1, actual: 2000)
        try finish(day: -1, ReviewDraft())
        #expect(block.actualMinutes == 2000)
        #expect(try store.fetch(FetchDescriptor<DayReview>()).count == 1)
    }

    /// Before CloudKit: a time confirmed on another device while the review
    /// is open (here, written to the block meanwhile) survives Finish.
    @Test func finishKeepsATimeConfirmedElsewhereWhileTheReviewIsOpen() throws {
        let block = doneBlock(store.todo(), day: -1, actual: 45)
        let draft = ReviewDraft()
        #expect(draft.choice(for: block) == .done(actualMinutes: 45))
        block.actualMinutes = 60
        #expect(draft.choice(for: block) == .done(actualMinutes: 60))
        try finish(day: -1, draft)
        #expect(block.actualMinutes == 60)
    }

    /// A time chosen in the review is written, replacing the stored one.
    @Test func finishWritesATimeChosenInTheReview() throws {
        let block = doneBlock(store.todo(), day: -1, actual: 45)
        try finish(day: -1, try draft([(block, .done(actualMinutes: 50))], day: -1))
        #expect(block.actualMinutes == 50)
    }

    /// Clearing a done block's choice makes it ask again, stored time or not.
    @Test func clearingAChoiceHidesTheStoredTime() throws {
        let block = doneBlock(store.todo(), day: -1, actual: 45)
        var draft = ReviewDraft()
        draft.setChoice(nil, for: block)
        #expect(draft.choice(for: block) == nil)
        #expect(!draft.isComplete(for: try blocks(on: -1)))
    }

    /// `finish` clamps on its own: `setChoice` takes any `Int`, so its guard
    /// is what keeps an out-of-range choice out of the store.
    @Test(arguments: [(2000, 1440), (-5, 5)] as [(Int, Int)])
    func finishClampsAnOutOfRangeChoice(chosen: Int, written: Int) throws {
        let block = store.block(store.todo(), day: -1)
        try finish(day: -1, try draft([(block, .done(actualMinutes: chosen))], day: -1))
        #expect(block.actualMinutes == written)
    }

    @Test func countsAsDoneFollowsTheChoiceThenTheBlock() throws {
        let open = store.block(store.todo(), day: -1)
        let done = doneBlock(store.todo(), day: -1)
        let openDone = store.block(store.todo(), day: -1)
        let doneMoved = doneBlock(store.todo(), day: -1)
        var draft = ReviewDraft()
        draft.setChoice(.done(actualMinutes: 40), for: openDone)
        draft.setChoice(.tomorrow, for: doneMoved)
        #expect(!draft.countsAsDone(open, markedDone: []))
        #expect(draft.countsAsDone(open, markedDone: [open.id]))
        #expect(draft.countsAsDone(done, markedDone: []))
        #expect(draft.countsAsDone(openDone, markedDone: []))
        #expect(!draft.countsAsDone(doneMoved, markedDone: []))
    }

    /// Mark as Done only holds an open block; a block locked under the review
    /// never counts, whatever the draft or `markedDone` still say.
    @Test func countsAsDoneIgnoresMarksOnLockedBlocks() throws {
        let marked = store.block(store.todo(), day: -1)
        let chosen = store.block(store.todo(), day: -1)
        let draft = try draft([(chosen, .done(actualMinutes: 30))], day: -1)
        marked.outcome = .dropped
        chosen.outcome = .dropped
        #expect(!draft.countsAsDone(marked, markedDone: [marked.id]))
        #expect(!draft.countsAsDone(chosen, markedDone: [chosen.id]))
    }

    @Test func draftIsCompleteOnlyWhenEveryUnlockedBlockHasAChoice() throws {
        let open = store.block(store.todo(), day: -1)
        let done = doneBlock(store.todo(), day: -1)
        store.block(store.todo(), day: -1, outcome: .dropped)
        var draft = ReviewDraft()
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
        let draft = ReviewDraft()
        block.reopen()
        #expect(draft.choice(for: block) == nil)
        #expect(!draft.isComplete(for: try blocks(on: -1)))
        try finish(day: -1, draft)
        #expect(block.isOpen)
    }

    /// Unticked and ticked again on Today: the old confirmed time is gone, so
    /// the block needs a review again.
    @Test(arguments: [9 * 60, nil] as [Int?])
    func reTickedBlockNeedsItsActualTimeConfirmedAgain(startMinute: Int?) throws {
        let block = doneBlock(store.todo(), day: -1, startMinute: startMinute, actual: 45)
        store.review(day: -1)
        block.reopen()
        block.markDone(at: store.now)
        #expect(block.actualMinutes == nil)
        #expect(block.isUndecided)
        #expect(ReviewDraft().choice(for: block) == nil)
    }

    /// Issue #11: an open review drops a time confirmed for a tick that was
    /// undone and redone on Today, whether stored or chosen in the review.
    @Test(arguments: [false, true])
    func confirmedTimeLapsesWhenReTickedUnderAnOpenReview(stored: Bool) throws {
        let block = doneBlock(store.todo(), day: -1, actual: stored ? 45 : nil)
        let draft = try draft(stored ? [] : [(block, .done(actualMinutes: 45))], day: -1)
        #expect(draft.choice(for: block) == .done(actualMinutes: 45))
        block.reopen()
        block.markDone(at: store.now)
        #expect(draft.choice(for: block) == nil)
        #expect(!draft.isComplete(for: try blocks(on: -1)))
    }

    @Test func choiceMadeWhileOpenExpiresWhenTickedOnToday() throws {
        let block = store.block(store.todo(), day: -1)
        let draft = try draft([(block, .backlog)], day: -1)
        block.markDone(at: store.now)
        #expect(draft.choice(for: block) == nil)
        try finish(day: -1, draft)
        #expect(block.outcome == .done)
    }

    /// Only a done choice made while open goes: a choice made against a done
    /// block (a rebuilt draft after Finish) or a not-done choice stays.
    @Test func clearMarkedDoneChoiceClearsOnlyADoneChoiceMadeWhileOpen() throws {
        let marked = store.block(store.todo(), day: -1)
        let ticked = doneBlock(store.todo(), day: -1)
        let missed = store.block(store.todo(), day: -1)
        var draft = try draft(
            [(marked, .done(actualMinutes: 20)), (ticked, .done(actualMinutes: 30)), (missed, .backlog)], day: -1
        )
        for block in [marked, ticked, missed] { draft.clearMarkedDoneChoice(for: block.id) }
        #expect(draft.choice(for: marked) == nil)
        #expect(draft.choice(for: ticked) == .done(actualMinutes: 30))
        #expect(draft.choice(for: missed) == .backlog)
    }

    @Test func adjustedStepsAndClampsTheActualTime() {
        #expect(ReviewChoice.adjusted(45, by: 15) == 60)
        #expect(ReviewChoice.adjusted(45, by: -15) == 30)
        #expect(ReviewChoice.adjusted(15, by: -30) == 5)
        #expect(ReviewChoice.adjusted(5, by: -15) == 5)
        #expect(ReviewChoice.adjusted(1430, by: 60) == 1440)
    }

    // Value: protects=a block with an outcome from a newer build stays locked and decided, so its day can finish; fails_when=isUndecided or isReviewLocked treats an unknown outcome as open or done; why_new=every other test uses known outcomes only; seam=none; no_claim=how such a row is drawn
    @Test func unknownOutcomeIsLockedNeverUndecidedAndSurvivesFinish() throws {
        let block = store.block(store.todo(), day: -1)
        block.outcomeRaw = "snoozed"
        let draft = ReviewDraft()
        #expect(!block.isOpen && block.isReviewLocked && !block.isUndecided)
        #expect(draft.choice(for: block) == nil)
        #expect(draft.isComplete(for: try blocks(on: -1)))
        try finish(day: -1, draft)
        #expect(block.outcomeRaw == "snoozed")
        let unreviewed = DayReview.unreviewedDays(
            blocks: try store.fetch(), reviews: try store.fetch(), today: store.today, includingToday: true
        )
        #expect(unreviewed.isEmpty)
    }

    // MARK: Session

    /// Lets `ReviewSession`'s watches run: they look at a block after it
    /// changes, from a main-actor task.
    func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    /// Issue #11: a tick on Today ends Mark as Done, with any time confirmed
    /// for it, so unticking there leaves the block not done.
    @Test(arguments: [false, true])
    func markedDoneEndsWhenTickedOnToday(confirmed: Bool) async throws {
        let block = store.block(store.todo(), day: -1)
        let session = ReviewSession()
        session.toggleMark(block)
        if confirmed { session.draft.setChoice(.done(actualMinutes: 40), for: block) }
        #expect(session.draft.countsAsDone(block, markedDone: session.markedDone))
        block.markDone(at: store.now)
        await settle()
        block.reopen()
        await settle()
        #expect(session.markedDone.isEmpty)
        #expect(session.draft.choice(for: block) == nil)
        #expect(!session.draft.countsAsDone(block, markedDone: session.markedDone))
    }

    /// A block marked and then unmarked isn't watched any more: its later
    /// choice survives a tick and an untick, as any not-done choice does.
    @Test func unmarkedBlockKeepsItsChoiceAcrossATick() async throws {
        let block = store.block(store.todo(), day: -1)
        let session = ReviewSession()
        session.toggleMark(block)
        session.toggleMark(block)
        session.draft.setChoice(.backlog, for: block)
        block.markDone(at: store.now)
        await settle()
        block.reopen()
        await settle()
        #expect(session.markedDone.isEmpty)
        #expect(session.draft.choice(for: block) == .backlog)
    }

    // Value: protects=a failed Finish keeps Mark as Done and its confirmed time for Try Again, and the mark still ends on a later tick; fails_when=Finish's own tick (rolled back) reaches the watch and drops the mark, or the watch isn't renewed after the failure; why_new=marks are watched since issue #11 and Finish ticks marked blocks; seam=none; no_claim=how the alert reads
    @Test func failedFinishKeepsMarksForTheRetry() async throws {
        let yesterday = CalendarDay.today().previous
        let tomorrow = yesterday.adding(days: 2)
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Seed", backlogSortIndex: 0)
            $0.insert(todo)
            $0.insert(Block(todo: todo, day: yesterday, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let all = try store.fetch(FetchDescriptor<Block>())
        let block = try #require(all.first)
        let session = ReviewSession()
        session.toggleMark(block)
        session.draft.setChoice(.done(actualMinutes: 20), for: block)

        #expect(throws: (any Error).self) {
            try session.finishing {
                try DayReview.finish(
                    day: yesterday, blocks: all, draft: session.draft, targetDay: tomorrow, now: .now,
                    in: store.context
                )
            }
        }
        await settle()
        // As `failedFinishRestoresLaterBlocksDeletedByDone`: read the blocks
        // as the app's `@Query` refetch sees them.
        _ = try store.fetch(FetchDescriptor<Block>())
        store.context.processPendingChanges()
        _ = try store.fetch(FetchDescriptor<Block>())
        await settle()
        #expect(block.isOpen)
        #expect(session.markedDone == [block.id])
        #expect(session.draft.choice(for: block) == .done(actualMinutes: 20))

        block.markDone(at: .now)
        await settle()
        #expect(session.markedDone.isEmpty)
    }

    /// E21: Plan's Remove can delete a block the review holds as marked done
    /// (an anytime block on today). A failed Finish re-watches its marks, and
    /// must skip the deleted one rather than read it.
    @Test func deletedMarkedBlockLeavesTheSession() async throws {
        let block = store.block(store.todo(), day: -1, startMinute: nil)
        let session = ReviewSession()
        session.toggleMark(block)
        let id = block.id
        #expect(session.markedDone == [id])
        store.context.delete(block)
        try store.context.save()

        struct FinishFailed: Error {}
        #expect(throws: FinishFailed.self) { try session.finishing { throw FinishFailed() } }
        await settle()
        #expect(session.markedDone.isEmpty)
        #expect(session.unconfirmedMinutes[id] == nil)
    }

    // MARK: Mark as Not Done

    /// Issue #11: a ticked block moves to Not done and needs an outcome; a
    /// stored confirmed time no longer applies. Finish then unticks and closes it.
    @Test func markingATickedBlockNotDoneAsksForAnOutcome() throws {
        let block = doneBlock(store.todo(), day: -1, actual: 40)
        let session = ReviewSession()
        #expect(session.draft.choice(for: block) == .done(actualMinutes: 40))
        session.toggleMark(block)
        #expect(session.draft.isMarkedNotDone(block))
        #expect(!session.draft.countsAsDone(block, markedDone: session.markedDone))
        #expect(session.draft.choice(for: block) == nil)
        #expect(!session.draft.isComplete(for: try blocks(on: -1)))
        session.draft.setChoice(.backlog, for: block)
        #expect(session.draft.choice(for: block) == .backlog)
        #expect(session.draft.isComplete(for: try blocks(on: -1)))
        try finish(day: -1, session.draft)
        #expect(block.outcome == .backlog)
        #expect(block.completedAt == nil)
        #expect(block.actualMinutes == nil)
        #expect(block.todo?.completedAt == nil)
    }

    @Test func togglingTheMarkAgainPutsTheBlockBackInDone() throws {
        let block = doneBlock(store.todo(), day: -1)
        let session = ReviewSession()
        session.toggleMark(block)
        session.toggleMark(block)
        #expect(!session.draft.isMarkedNotDone(block))
        #expect(session.draft.countsAsDone(block, markedDone: session.markedDone))
        #expect(session.draft.choice(for: block) == nil)
    }

    /// An untick on Today puts the block in Not done anyway, and a choice
    /// made against the done block no longer applies; a re-tick is a new
    /// tick, so the row is back in Done.
    @Test func anUntickOrAReTickOnTodayEndsTheMark() throws {
        let block = doneBlock(store.todo(), day: -1)
        let session = ReviewSession()
        session.toggleMark(block)
        session.draft.setChoice(.backlog, for: block)
        block.reopen()
        #expect(!session.draft.isMarkedNotDone(block))
        #expect(session.draft.choice(for: block) == nil)
        #expect(!session.draft.countsAsDone(block, markedDone: session.markedDone))
        block.markDone(at: store.now)
        #expect(!session.draft.isMarkedNotDone(block))
        #expect(session.draft.countsAsDone(block, markedDone: session.markedDone))
    }

    @Test func notDoneMarksRefuseOpenAndLockedBlocks() throws {
        let open = store.block(store.todo(), day: -1)
        let locked = store.block(store.todo(), day: -1, outcome: .backlog)
        var draft = ReviewDraft()
        #expect(draft.toggleNotDoneMark(for: open, minutes: 30) == .refused)
        #expect(draft.toggleNotDoneMark(for: locked, minutes: 30) == .refused)
        #expect(!draft.isMarkedNotDone(open))
        #expect(!draft.isMarkedNotDone(locked))
        #expect(!draft.countsAsDone(open, markedDone: []))
    }

    /// An adjusted time survives Mark as Not Done and back, unconfirmed.
    @Test func aMarkRoundTripKeepsTheTimeTheRowShowed() throws {
        let block = doneBlock(store.todo(), day: -1)
        let session = ReviewSession()
        session.draft.setChoice(.done(actualMinutes: 45), for: block)
        session.toggleMark(block)
        #expect(session.unconfirmedMinutes[block.id] == nil)
        session.toggleMark(block)
        #expect(session.draft.countsAsDone(block, markedDone: session.markedDone))
        #expect(session.draft.choice(for: block) == nil)
        #expect(session.shownMinutes(for: block) == 45)
    }

    /// A mark made against an earlier tick doesn't apply, so one toggle
    /// marks the block again rather than removing the stale mark.
    @Test func aStaleMarkIsReplacedByOneToggle() throws {
        let block = doneBlock(store.todo(), day: -1)
        let session = ReviewSession()
        session.toggleMark(block)
        block.reopen()
        block.markDone(at: store.now)
        session.toggleMark(block)
        #expect(session.draft.isMarkedNotDone(block))
        #expect(!session.draft.countsAsDone(block, markedDone: session.markedDone))
        var draft = ReviewDraft()
        draft.toggleNotDoneMark(for: block, minutes: 30)
        block.reopen()
        block.markDone(at: store.instant(-1))
        #expect(draft.toggleNotDoneMark(for: block, minutes: 30) == .marked)
    }

    /// A stale mark's minutes don't come back: the re-ticked row shows the
    /// planned length.
    @Test func aStaleMarksMinutesDontComeBack() throws {
        let block = doneBlock(store.todo(), day: -1)
        let session = ReviewSession()
        session.draft.setChoice(.done(actualMinutes: 45), for: block)
        session.toggleMark(block)
        block.reopen()
        block.markDone(at: store.now)
        #expect(session.shownMinutes(for: block) == 30)
    }

    /// By section, not state: a done block with a not-done choice and no mark
    /// is in Not done, and the toggle just clears the choice.
    @Test func toggleMarkFollowsTheRowsSection() throws {
        let block = doneBlock(store.todo(), day: -1)
        let session = ReviewSession()
        session.draft.setChoice(.tomorrow, for: block)
        #expect(!session.draft.countsAsDone(block, markedDone: session.markedDone))
        session.toggleMark(block)
        #expect(session.draft.choice(for: block) == nil)
        #expect(!session.draft.isMarkedNotDone(block))
        #expect(session.draft.countsAsDone(block, markedDone: session.markedDone))
    }

    /// One tap brings a marked row with an outcome back to Done, unconfirmed.
    @Test func oneToggleBringsAMarkedRowWithAnOutcomeBackToDone() throws {
        let block = doneBlock(store.todo(), day: -1)
        let session = ReviewSession()
        session.toggleMark(block)
        session.draft.setChoice(.backlog, for: block)
        session.toggleMark(block)
        #expect(session.draft.countsAsDone(block, markedDone: session.markedDone))
        #expect(session.draft.choice(for: block) == nil)
        #expect(session.shownMinutes(for: block) == 30)
    }

    /// The planned day changed: the carry choice goes, the mark stays, so the
    /// row asks again in Not done rather than jumping back to Done.
    @Test func clearCarryChoicesKeepsANotDoneMark() throws {
        let block = doneBlock(store.todo(), day: -1)
        var draft = ReviewDraft()
        draft.toggleNotDoneMark(for: block, minutes: 30)
        draft.setChoice(.tomorrow, for: block)
        draft.clearCarryChoices()
        #expect(draft.choice(for: block) == nil)
        #expect(draft.isMarkedNotDone(block))
        #expect(!draft.countsAsDone(block, markedDone: []))
    }

    @Test func toggleMarkOnAnOpenBlockStillMarksItDone() throws {
        let block = store.block(store.todo(), day: -1)
        let session = ReviewSession()
        session.toggleMark(block)
        #expect(session.markedDone == [block.id])
        #expect(session.draft.countsAsDone(block, markedDone: session.markedDone))
        session.toggleMark(block)
        #expect(session.markedDone.isEmpty)
    }

    // MARK: Moved to

    /// Issue #11: reviewed late, Tomorrow lands after the finish, so a block
    /// of the task on a day in between isn't where it moved.
    @Test func movedDayIsTheDayAfterTheFinishNotABlockInBetween() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -3)
        store.block(todo, day: -2)
        try DayReview.finish(
            day: store.day(-3), blocks: try store.fetch(), draft: try draft([(block, .tomorrow)], day: -3),
            targetDay: store.day(0), now: store.instant(-1), in: store.context
        )
        #expect(block.movedDay(finishedAt: store.instant(-1)) == store.day(0))
    }

    /// Tomorrow creates nothing when the task is already planned there, and
    /// a block moved on again keeps counting; a day the task has no block on
    /// gives no day, nor does a block that wasn't moved.
    @Test func movedDayFindsTheTargetDaysBlockWhateverItsOutcome() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1, outcome: .moved)
        let planned = store.block(todo, day: 0, startMinute: 15 * 60)
        #expect(block.movedDay(finishedAt: store.instant(-1)) == store.day(0))
        planned.outcome = .moved
        store.block(todo, day: 1)
        #expect(block.movedDay(finishedAt: store.instant(-1)) == store.day(0))
        #expect(block.movedDay(finishedAt: store.instant(-2)) == nil)
        #expect(store.block(todo, day: -1).movedDay(finishedAt: store.instant(-1)) == nil)
    }

    // MARK: Morning gate

    /// The gate carries to today: the block keeps its start even though that
    /// time has passed (D8), and records where it went.
    @Test func tomorrowWithTodayAsTheTargetLandsOnTodayAtItsStart() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1, startMinute: 7 * 60, plannedMinutes: 45)
        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(), draft: try draft([(block, .tomorrow)], day: -1),
            targetDay: store.day(0), now: store.now, in: store.context
        )
        let moved = try #require(blocks(of: todo, on: 0).first)
        #expect(blocks(of: todo, on: 0).count == 1)
        #expect(moved.isOpen)
        #expect(moved.startMinute == 7 * 60)
        #expect(moved.plannedMinutes == 45)
        #expect(block.movedTo == store.day(0))
        #expect(block.movedDay(finishedAt: store.now) == store.day(0))
        #expect(blocks(of: todo, on: 1).isEmpty)
    }

    @Test func tomorrowWithTodayAsTheTargetCreatesNoDuplicate() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1)
        store.block(todo, day: 0, startMinute: 15 * 60)
        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(), draft: try draft([(block, .tomorrow)], day: -1),
            targetDay: store.day(0), now: store.now, in: store.context
        )
        #expect(blocks(of: todo, on: 0).map(\.startMinute) == [15 * 60])
    }

    /// A Drop of another block of the task closes the one just carried to today.
    @Test func dropClosesABlockJustCarriedToToday() throws {
        let todo = store.todo()
        let first = store.block(todo, day: -1, startMinute: 9 * 60)
        let second = store.block(todo, day: -1, startMinute: 15 * 60)
        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(),
            draft: try draft([(first, .tomorrow), (second, .drop)], day: -1),
            targetDay: store.day(0), now: store.now, in: store.context
        )
        #expect(blocks(of: todo, on: 0).allSatisfy { $0.outcome == .dropped })
        #expect(!todo.hasOpenBlock(onOrAfter: store.day(0)))
    }

    /// D16 with the morning gate: a carry-over to today, then Done on another
    /// block of the task, leaves no open block on today.
    @Test func doneRemovesABlockJustCarriedToToday() throws {
        let todo = store.todo()
        let first = store.block(todo, day: -1, startMinute: 9 * 60)
        let second = store.block(todo, day: -1, startMinute: 15 * 60)
        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(),
            draft: try draft([(first, .tomorrow), (second, .done(actualMinutes: 30))], day: -1),
            targetDay: store.day(0), now: store.now, in: store.context
        )
        #expect(todo.completedAt == store.now)
        #expect(blocks(of: todo, on: 0).isEmpty)
        #expect(!todo.hasOpenBlock(onOrAfter: store.day(0)))
    }

    /// An open block already on today wasn't created by this review, so a
    /// Done elsewhere leaves it: today's plan isn't this review's to undo.
    @Test func doneKeepsABlockAlreadyPlannedToday() throws {
        let todo = store.todo()
        let old = store.block(todo, day: -1)
        let planned = store.block(todo, day: 0, startMinute: 15 * 60)
        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(), draft: try draft([(old, .done(actualMinutes: 30))], day: -1),
            targetDay: store.day(0), now: store.now, in: store.context
        )
        #expect(planned.isOpen)
    }

    /// The planned day changed under an open review: only carry-over choices go.
    @Test func clearCarryChoicesKeepsTheOtherChoices() throws {
        let carried = store.block(store.todo(), day: -1, startMinute: 9 * 60)
        let backlog = store.block(store.todo(), day: -1, startMinute: 10 * 60)
        let done = doneBlock(store.todo(), day: -1, startMinute: 11 * 60)
        var draft = try draft([(carried, .tomorrow), (backlog, .backlog), (done, .done(actualMinutes: 20))], day: -1)
        draft.clearCarryChoices()
        #expect(draft.choice(for: carried) == nil)
        #expect(draft.choice(for: backlog) == .backlog)
        #expect(draft.choice(for: done) == .done(actualMinutes: 20))
    }

    @Test func movedDayPrefersMovedToAndFallsBackForOldBlocks() throws {
        let todo = store.todo()
        let recorded = store.block(todo, day: -2, outcome: .moved)
        recorded.movedTo = store.day(-1)
        store.block(todo, day: -1)
        // Without `movedTo` it would read the day after the finish.
        #expect(recorded.movedDay(finishedAt: store.instant(-1)) == store.day(-1))

        let old = store.block(todo, day: -3, outcome: .moved)
        store.block(todo, day: 0)
        #expect(old.movedDay(finishedAt: store.instant(-1)) == store.day(0))
    }

    @Test func movedDayIsNilWhenTheTaskHasNoBlockOnMovedTo() throws {
        let block = store.block(store.todo(), day: -1, outcome: .moved)
        block.movedTo = store.day(0)
        #expect(block.movedDay(finishedAt: store.instant(-1)) == nil)
    }

    @Test func gateIsDueForAnUnreviewedPastDayOncePerDay() throws {
        store.block(store.todo(), day: -1)
        let blocks: [Block] = try store.fetch()
        let reviews: [DayReview] = try store.fetch()
        #expect(DayReview.gateIsDue(blocks: blocks, reviews: reviews, today: store.today, lastGateDay: nil))
        #expect(DayReview.gateIsDue(blocks: blocks, reviews: reviews, today: store.today, lastGateDay: store.day(-1)))
        #expect(!DayReview.gateIsDue(blocks: blocks, reviews: reviews, today: store.today, lastGateDay: store.day(0)))
    }

    @Test func gateIsNotDueForTodayAloneNothingOrOrphans() throws {
        #expect(!DayReview.gateIsDue(blocks: [], reviews: [], today: store.today, lastGateDay: nil))
        store.block(store.todo(), day: 0)
        store.block(store.todo(), day: -2).todo = nil
        #expect(!DayReview.gateIsDue(blocks: try store.fetch(), reviews: [], today: store.today, lastGateDay: nil))
    }

    // MARK: Finish

    @Test func doneOnADoneBlockSetsActualTimeAndKeepsCompletion() throws {
        let block = doneBlock(store.todo(), day: -1)
        try finish(day: -1, try draft([(block, .done(actualMinutes: 50))], day: -1))
        #expect(block.actualMinutes == 50)
        #expect(block.completedAt == store.instant(-1))
        #expect(block.todo?.completedAt == store.instant(-1))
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

    /// Effort stays on the block that was worked on, not on the copy carried
    /// to the target day.
    @Test func tomorrowKeepsEffortOnTheMovedBlockNotTheCarriedCopy() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1, plannedMinutes: 60)
        var draft = try draft([(block, .tomorrow)], day: -1)
        draft.setWorked(60, for: block)
        try finish(day: -1, draft)
        #expect(block.outcome == .moved && block.actualMinutes == 60)
        let carried = try #require(blocks(of: todo, on: 1).first)
        #expect(carried.isOpen && carried.actualMinutes == nil)
    }

    /// Effort applies only under Tomorrow or Backlog, and only while the
    /// block is in the state it was recorded against.
    @Test func workedMinutesNeedANotDoneChoiceAndTheSameState() throws {
        let block = store.block(store.todo(), day: -1)
        var draft = ReviewDraft()
        draft.setWorked(60, for: block)
        #expect(draft.workedMinutes(for: block) == nil)
        draft.setChoice(.backlog, for: block)
        #expect(draft.workedMinutes(for: block) == 60)
        draft.setChoice(.done(actualMinutes: 30), for: block)
        #expect(draft.workedMinutes(for: block) == nil)
        draft.setChoice(.drop, for: block)
        #expect(draft.workedMinutes(for: block) == nil)

        draft.setChoice(.tomorrow, for: block)
        #expect(draft.workedMinutes(for: block) == 60)
        block.markDone(at: store.now)
        draft.setChoice(.tomorrow, for: block)
        #expect(draft.workedMinutes(for: block) == nil)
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
        #expect(Todo.backlog(from: try store.fetch(), today: store.today).map(\.title) == ["Missed"])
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
        #expect(todo.completedAt == store.instant(-2))
    }

    @Test func dropCancelsTheTodoAndClosesItsOtherOpenBlocks() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1)
        let later = store.block(todo, day: 1)
        // A stale time, e.g. synced from a build whose untick kept it.
        later.actualMinutes = 30
        try finish(day: -1, try draft([(block, .drop)], day: -1))
        #expect(block.outcome == .dropped)
        #expect(todo.cancelledAt == store.now)
        #expect(later.outcome == .dropped)
        #expect(later.actualMinutes == nil)
    }

    @Test func tomorrowOnADoneBlockMovesItAndPlansTheTargetDay() throws {
        let todo = store.todo()
        let block = doneBlock(todo, day: -1, actual: 30)
        try finish(day: -1, try draft([(block, .tomorrow)], day: -1))
        #expect(block.outcome == .moved)
        #expect(block.actualMinutes == nil)
        #expect(todo.completedAt == nil)
        #expect(blocks(of: todo, on: 1).filter(\.isOpen).count == 1)
    }

    @Test func dropOnADoneBlockCancelsTheTodoAndUndoesItsCompletion() throws {
        let todo = store.todo()
        let block = doneBlock(todo, day: -1, actual: 30)
        try finish(day: -1, try draft([(block, .drop)], day: -1))
        #expect(block.outcome == .dropped)
        #expect(block.actualMinutes == nil)
        #expect(todo.cancelledAt == store.now)
        #expect(todo.completedAt == nil)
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
        #expect(Todo.backlog(from: try store.fetch(), today: store.today).isEmpty)
    }

    /// D16: a task finished in review leaves nothing planned after today, so
    /// tomorrow doesn't draw or count it. Today's block is not after today.
    @Test func doneOnAnOpenBlockDeletesTheTodosLaterOpenBlocks() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1)
        let onToday = store.block(todo, day: 0)
        store.block(todo, day: 1)
        store.block(todo, day: 2, startMinute: nil)
        try finish(day: -1, try draft([(block, .done(actualMinutes: 20))], day: -1))
        #expect(blocks(of: todo, on: 1).isEmpty)
        #expect(blocks(of: todo, on: 2).isEmpty)
        #expect(onToday.isOpen)
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 2)
        #expect(Block.committed(on: store.day(1), from: try store.fetch()).isEmpty)
    }

    /// The task was done before this review, so a later block is replanning.
    @Test func doneOnAnAlreadyDoneBlockKeepsALaterBlock() throws {
        let todo = store.todo()
        let block = doneBlock(todo, day: -1)
        let later = store.block(todo, day: 1)
        try finish(day: -1, try draft([(block, .done(actualMinutes: 30))], day: -1))
        #expect(later.isOpen)
        #expect(blocks(of: todo, on: 1).count == 1)
    }

    /// Another block finished the task before this review, so the open block
    /// reviewed Done finishes nothing and a later block is replanning.
    @Test func doneOnAnOpenBlockOfACompletedTodoKeepsALaterBlock() throws {
        let todo = store.todo()
        doneBlock(todo, day: -3, actual: 30)
        let block = store.block(todo, day: -1)
        let later = store.block(todo, day: 1)
        try finish(day: -1, try draft([(block, .done(actualMinutes: 20))], day: -1))
        #expect(block.outcome == .done)
        #expect(later.isOpen)
    }

    /// The deletion runs after the loop, so it also removes the block a
    /// Tomorrow row created, whichever row comes first.
    @Test(arguments: [true, false])
    func doneAndTomorrowOnOneTodoLeaveNothingAfterToday(doneFirst: Bool) throws {
        let todo = store.todo()
        let done = store.block(todo, day: -1, startMinute: doneFirst ? 9 * 60 : 15 * 60)
        let moved = store.block(todo, day: -1, startMinute: doneFirst ? 15 * 60 : 9 * 60)
        try finish(day: -1, try draft([(done, .done(actualMinutes: 20)), (moved, .tomorrow)], day: -1))
        #expect(blocks(of: todo, on: 1).isEmpty)
        #expect(moved.outcome == .moved)
        #expect(todo.completedAt == store.now)
    }

    /// D4: a ticked block sent to Tomorrow is unticked before any Done row
    /// runs, so a Done on an open block of the same task finishes it in either
    /// row order: nothing is left after today, and the task's completion is
    /// this tick's, not the one the review undid.
    @Test(arguments: [true, false])
    func doneFinishesATaskWhoseOnlyTickGoesToTomorrow(doneFirst: Bool) throws {
        let todo = store.todo()
        let ticked = doneBlock(todo, day: -1, startMinute: doneFirst ? 15 * 60 : 9 * 60)
        let open = store.block(todo, day: -1, startMinute: doneFirst ? 9 * 60 : 15 * 60)
        try finish(day: -1, try draft([(ticked, .tomorrow), (open, .done(actualMinutes: 20))], day: -1))
        #expect(!todo.hasOpenBlock(onOrAfter: store.day(1)))
        #expect(ticked.outcome == .moved)
        #expect(open.outcome == .done)
        #expect(todo.completedAt == store.now)
    }

    /// D4: a block ticked on another day still finishes the task after the
    /// review, so the Done finishes nothing and the carried block stays. It's
    /// ticked first, so `completedAt` is its day (`reopen` doesn't recompute).
    @Test(arguments: [true, false])
    func doneKeepsTheCarryWhileAnotherDaysTickFinishesTheTask(doneFirst: Bool) throws {
        let todo = store.todo()
        doneBlock(todo, day: -3, actual: 30)
        let ticked = doneBlock(todo, day: -1, startMinute: doneFirst ? 15 * 60 : 9 * 60)
        let open = store.block(todo, day: -1, startMinute: doneFirst ? 9 * 60 : 15 * 60)
        try finish(day: -1, try draft([(ticked, .tomorrow), (open, .done(actualMinutes: 20))], day: -1))
        #expect(blocks(of: todo, on: 1).filter(\.isOpen).count == 1)
        #expect(todo.completedAt == store.instant(-3))
    }

    /// D4: a confirmed done row finished the task before the review and stays
    /// done, so a Done on another of its blocks keeps tomorrow's block.
    @Test(arguments: [true, false])
    func doneKeepsALaterBlockWhileAConfirmedRowStaysDone(doneFirst: Bool) throws {
        let todo = store.todo()
        doneBlock(todo, day: -1, startMinute: doneFirst ? 15 * 60 : 9 * 60, actual: 30)
        let open = store.block(todo, day: -1, startMinute: doneFirst ? 9 * 60 : 15 * 60)
        let later = store.block(todo, day: 1)
        try finish(day: -1, try draft([(open, .done(actualMinutes: 20))], day: -1))
        #expect(later.isOpen)
        #expect(blocks(of: todo, on: 1).count == 1)
    }

    // Value: protects=a failed save in finish undoes D16's deletion: the later block comes back on the todo and nothing is half-finished; fails_when=the later-block removal or rollback leaves the todo without its planned block or leaves the day reviewed; why_new=no test fails a finish save, and D16 added deletes and a relationship edit before it; seam=none; no_claim=in-memory state before the refetch the app's @Query does
    @Test func failedFinishRestoresLaterBlocksDeletedByDone() throws {
        let today = CalendarDay(.now)
        let yesterday = today.previous
        let tomorrow = today.next
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Seed", backlogSortIndex: 0)
            $0.insert(todo)
            $0.insert(Block(todo: todo, day: yesterday, startMinute: 600, plannedMinutes: 30))
            $0.insert(Block(todo: todo, day: tomorrow, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let all = try store.fetch(FetchDescriptor<Block>())
        let old = try #require(all.first { $0.day == yesterday })
        let todo = try #require(old.todo)
        var draft = ReviewDraft()
        draft.setChoice(.done(actualMinutes: 20), for: old)

        #expect(throws: (any Error).self) {
            try DayReview.finish(
                day: yesterday, blocks: all, draft: draft, targetDay: tomorrow, now: .now, in: store.context
            )
        }
        // As `FailedCaptureTests.openTitles`: models read as the app's `@Query`
        // refetch sees them, which a hostless test has to ask for.
        _ = try store.fetch(FetchDescriptor<Block>())
        store.context.processPendingChanges()
        _ = try store.fetch(FetchDescriptor<Block>())
        _ = try store.fetch(FetchDescriptor<Todo>())
        #expect(old.isOpen)
        #expect(todo.completedAt == nil)
        #expect((todo.blocks ?? []).count == 2)
        #expect(todo.hasOpenBlock(onOrAfter: tomorrow))
        #expect(try store.fetch(FetchDescriptor<DayReview>()).isEmpty)
    }

    // Value: protects=after a failed Finish a done block marked not done reads done again at once, so Try Again still applies the correction instead of seeing it closed, skipping it as locked and saving the day reviewed; fails_when=finish rethrows without refetching the rolled-back models; why_new=D4 refreshes them in finish, and the test does no fetch of its own; seam=none; no_claim=what the app's @Query shows
    @Test func failedFinishKeepsAMarkedDoneBlockDoneForTheRetry() throws {
        let today = CalendarDay(.now)
        let yesterday = today.previous
        let tomorrow = today.next
        let ticked = yesterday.start().addingTimeInterval(9 * 3600)
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Seed", backlogSortIndex: 0)
            $0.insert(todo)
            let block = Block(todo: todo, day: yesterday, startMinute: 600, plannedMinutes: 30)
            $0.insert(block)
            block.markDone(at: ticked)
        }
        defer { store.remove() }
        let all = try store.fetch(FetchDescriptor<Block>())
        let block = try #require(all.first)
        let todo = try #require(block.todo)
        var draft = ReviewDraft()
        draft.toggleNotDoneMark(for: block, minutes: 30)
        draft.setChoice(.backlog, for: block)

        #expect(throws: (any Error).self) {
            try DayReview.finish(
                day: yesterday, blocks: all, draft: draft, targetDay: tomorrow, now: .now, in: store.context
            )
        }
        #expect(block.outcome == .done)
        #expect(block.completedAt == ticked)
        #expect(todo.completedAt == ticked)
        #expect(draft.isMarkedNotDone(block))
        #expect(draft.choice(for: block) == .backlog)
        #expect(draft.isComplete(for: all))
    }

    /// A task done once can still need more work.
    @Test func tomorrowOnACompletedTodoKeepsItCompleted() throws {
        let todo = store.todo()
        doneBlock(todo, day: -2, actual: 30)
        let block = store.block(todo, day: -1)
        try finish(day: -1, try draft([(block, .tomorrow)], day: -1))
        #expect(blocks(of: todo, on: 1).first?.isOpen == true)
        #expect(todo.completedAt == store.instant(-2))
    }

    @Test func finishInsertsOneReviewAndTouchesItWhenRepeated() throws {
        let block = store.block(store.todo(), day: -1)
        try finish(day: -1, try draft([(block, .backlog)], day: -1))
        var reviews: [DayReview] = try store.fetch()
        #expect(reviews.map(\.day) == [store.day(-1)])
        #expect(reviews.first?.reviewedAt == store.now)

        let later = store.now.addingTimeInterval(3600)
        try finish(day: -1, ReviewDraft(), now: later)
        reviews = try store.fetch()
        #expect(reviews.count == 1)
        #expect(reviews.first?.reviewedAt == later)
        let unreviewed = DayReview.unreviewedDays(
            blocks: try store.fetch(), reviews: reviews, today: store.today, includingToday: true
        )
        #expect(!unreviewed.contains(store.day(-1)))
    }

    // Value: protects=Tomorrow plans the task again unless an open block already waits on the target day; fails_when=the alreadyPlanned check drops its isOpen test, so a closed block there swallows the move; why_new=existing tests only plant open blocks on the target day; seam=none; no_claim=which closed outcomes occur in practice
    @Test func tomorrowIgnoresAClosedBlockAlreadyOnTheTargetDay() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1)
        store.block(todo, day: 1, outcome: .backlog)
        try finish(day: -1, try draft([(block, .tomorrow)], day: -1))
        #expect(blocks(of: todo, on: 1).filter(\.isOpen).count == 1)
    }

    // Value: protects=Drop closes only a task's open blocks, so a block it was done on keeps its outcome and actual time; fails_when=the drop loop closes every block of the todo, wiping an earlier done block; why_new=existing drop tests only plant open blocks; seam=none; no_claim=none
    /// The dropped block is a leftover (the earlier done block completed the
    /// task), so Drop ends only that session and the task stays done.
    @Test func dropLeavesAnEarlierDoneBlockOfTheTaskAlone() throws {
        let todo = store.todo()
        let earlier = doneBlock(todo, day: -2, actual: 30)
        let completed = todo.completedAt
        let block = store.block(todo, day: -1)
        try finish(day: -1, try draft([(block, .drop)], day: -1))
        #expect(block.outcome == .dropped)
        #expect(todo.cancelledAt == nil)
        #expect(todo.completedAt == completed)
        #expect(earlier.outcome == .done)
        #expect(earlier.actualMinutes == 30)
    }

    // Value (added by the /gstack-ship review): protects=a task Drop on a done row cancels the task and closes its open blocks but leaves another done block's outcome and actual time; fails_when=the drop loop closes every block of the todo, or a done row's Drop is taken for a leftover's session drop; why_new=dropLeavesAnEarlierDoneBlockOfTheTaskAlone now drops a leftover, which skips this loop; seam=none; no_claim=none
    @Test func taskDropOnADoneRowLeavesAnotherDoneBlockAlone() throws {
        let todo = store.todo()
        let earlier = doneBlock(todo, day: -2, actual: 30)
        let row = doneBlock(todo, day: -1)
        let later = store.block(todo, day: 1)
        try finish(day: -1, try draft([(row, .drop)], day: -1))
        #expect(row.outcome == .dropped)
        #expect(todo.cancelledAt == store.now)
        #expect(later.outcome == .dropped)
        #expect(earlier.outcome == .done)
        #expect(earlier.actualMinutes == 30)
    }

    // Value: protects=Finish marks reviewed only the finished day, touching every duplicate review of it and none of another day; fails_when=the fetch predicate widens, so another day's review is touched and the finished day gets none; why_new=existing test has no other-day or duplicate reviews; seam=none; no_claim=reviewedAt ordering
    @Test func finishTouchesEveryDuplicateReviewOfTheDayAndNoOtherDay() throws {
        let block = store.block(store.todo(), day: -1)
        store.review(day: -2)
        store.review(day: -1)
        store.review(day: -1)
        let old = Date(timeIntervalSince1970: 0)
        for review in try store.fetch() as [DayReview] { review.reviewedAt = old }
        try finish(day: -1, try draft([(block, .backlog)], day: -1))
        let reviews: [DayReview] = try store.fetch()
        #expect(reviews.count == 3)
        let byDay = Dictionary(grouping: reviews, by: \.day)
        #expect(byDay[store.day(-2)]?.map(\.reviewedAt) == [old])
        #expect(byDay[store.day(-1)]?.map(\.reviewedAt) == [store.now, store.now])
    }

    // MARK: Carry outcome (D8)

    /// `carryOutcome` for a Tomorrow row on `block`'s day, carrying to
    /// `target` with today at `store.now`. `dayOnly` passes the reviewed day's
    /// blocks, as the app does, else every block.
    func carryOutcome(
        _ block: Block, _ draft: ReviewDraft, markedDone: Set<UUID> = [], target: Int = 1, dayOnly: Bool = true
    ) throws -> CarryOutcome {
        let all: [Block] = try store.fetch()
        return draft.carryOutcome(
            for: block, from: dayOnly ? Block.review(on: block.day, from: all) : all, markedDone: markedDone,
            target: store.day(target), today: store.today
        )
    }

    @Test func carryOutcomeCarriesWhenNothingIsPlanned() throws {
        let block = store.block(store.todo(), day: -1)
        let draft = try draft([(block, .tomorrow)], day: -1)
        #expect(try carryOutcome(block, draft) == .carry(to: store.day(1)))
    }

    /// An open block already on the target day is a carry that adds nothing.
    @Test func carryOutcomeCarriesOntoABlockAlreadyOnTheTarget() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1)
        store.block(todo, day: 1)
        #expect(try carryOutcome(block, try draft([(block, .tomorrow)], day: -1)) == .carry(to: store.day(1)))
    }

    /// The morning gate carries to today; tomorrow's block comes forward.
    @Test func carryOutcomeMovesABlockPlannedAfterTheTarget() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1)
        store.block(todo, day: 1)
        let draft = try draft([(block, .tomorrow)], day: -1)
        #expect(try carryOutcome(block, draft, target: 0) == .moves(from: store.day(1)))
    }

    /// The evening carries to tomorrow; the task is already on today.
    @Test func carryOutcomeStaysOnADayBeforeTheTarget() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1)
        store.block(todo, day: 0, startMinute: 15 * 60)
        #expect(try carryOutcome(block, try draft([(block, .tomorrow)], day: -1)) == .stays(on: store.day(0)))
    }

    /// A Done on another open block of the task finishes it in this review,
    /// which wins over a block already planned on today.
    @Test func carryOutcomeWontCarryATaskThisReviewFinishes() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1, startMinute: 9 * 60)
        let other = store.block(todo, day: -1, startMinute: 15 * 60)
        store.block(todo, day: 0, startMinute: 15 * 60)
        let draft = try draft([(block, .tomorrow), (other, .done(actualMinutes: 30))], day: -1)
        #expect(try carryOutcome(block, draft) == .wontCarry)
    }

    /// Another day's tick still finishes the task after Finish, so a Done
    /// here finishes nothing and the block carries.
    @Test func carryOutcomeCarriesWhenAnotherDaysTickStaysDone() throws {
        let todo = store.todo()
        doneBlock(todo, day: -3)
        let block = store.block(todo, day: -1, startMinute: 9 * 60)
        let other = store.block(todo, day: -1, startMinute: 15 * 60)
        let draft = try draft([(block, .tomorrow), (other, .done(actualMinutes: 30))], day: -1)
        #expect(try carryOutcome(block, draft) == .carry(to: store.day(1)))
    }

    /// A multi-day catch-up: the task's other open block is on an earlier,
    /// still unreviewed day, which isn't planned any more.
    @Test func carryOutcomeIgnoresAnOpenBlockOnAPastDay() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -3)
        store.block(todo, day: -2)
        #expect(try carryOutcome(block, try draft([(block, .tomorrow)], day: -3)) == .carry(to: store.day(1)))
    }

    /// Mark as Done counts before the row's time is confirmed.
    @Test func carryOutcomeCountsASiblingMarkedDoneButNotConfirmed() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1, startMinute: 9 * 60)
        let other = store.block(todo, day: -1, startMinute: 15 * 60)
        let session = ReviewSession()
        session.draft.setChoice(.tomorrow, for: block)
        session.toggleMark(other)
        #expect(try carryOutcome(block, session.draft, markedDone: session.markedDone) == .wontCarry)
        #expect(try carryOutcome(block, session.draft) == .carry(to: store.day(1)))
    }

    @Test func stillDoneDayCountsADoneSiblingUnlessItsMarkedNotDone() throws {
        let todo = store.todo()
        let block = doneBlock(todo, day: -1, startMinute: 9 * 60)
        let sibling = doneBlock(todo, day: -1, startMinute: 15 * 60)
        var draft = ReviewDraft()
        draft.toggleNotDoneMark(for: block, minutes: 30)
        #expect(draft.stillDoneDay(for: block, from: try blocks(on: -1), markedDone: []) == store.day(-1))
        draft.toggleNotDoneMark(for: sibling, minutes: 30)
        #expect(draft.stillDoneDay(for: block, from: try blocks(on: -1), markedDone: []) == nil)
    }

    @Test func stillDoneDayCountsADoneBlockOnAnotherDay() throws {
        let todo = store.todo()
        doneBlock(todo, day: -3)
        let block = doneBlock(todo, day: -1)
        store.block(todo, day: 0)
        var draft = ReviewDraft()
        draft.toggleNotDoneMark(for: block, minutes: 30)
        #expect(draft.stillDoneDay(for: block, from: try blocks(on: -1), markedDone: []) == store.day(-3))
    }

    @Test func stillDoneDayIsNilWithNoOtherDoneBlock() throws {
        let todo = store.todo()
        let block = doneBlock(todo, day: -1)
        store.block(todo, day: -1, startMinute: 15 * 60)
        let draft = ReviewDraft()
        #expect(draft.stillDoneDay(for: block, from: try blocks(on: -1), markedDone: []) == nil)
    }

    // MARK: Carry guard (D7)

    /// The evening: the task is already planned on today, so Tomorrow on an
    /// older block keeps that plan and adds nothing. Ticking today's block
    /// then leaves nothing after today, so item 3 can't arise.
    @Test func tomorrowKeepsATaskAlreadyPlannedToday() throws {
        let todo = store.todo()
        let old = store.block(todo, day: -1)
        let planned = store.block(todo, day: 0, startMinute: 15 * 60)
        let draft = try draft([(old, .tomorrow)], day: -1)
        #expect(try carryOutcome(old, draft) == .stays(on: store.day(0)))
        try finish(day: -1, draft)
        #expect(blocks(of: todo, on: 1).isEmpty)
        #expect(old.outcome == .moved)
        #expect(old.movedTo == store.day(0))
        #expect(old.movedDay(finishedAt: store.now) == store.day(0))
        planned.markDone(at: store.now)
        #expect(!todo.hasOpenBlock(onOrAfter: store.day(1)))
    }

    /// The morning gate: "Today" on a task already planned tomorrow brings
    /// that block to today, with its own start and length.
    @Test func todayMovesABlockPlannedTomorrowToToday() throws {
        let todo = store.todo()
        let old = store.block(todo, day: -1, startMinute: 9 * 60)
        let planned = store.block(todo, day: 1, startMinute: 15 * 60, plannedMinutes: 45)
        let draft = try draft([(old, .tomorrow)], day: -1)
        #expect(try carryOutcome(old, draft, target: 0) == .moves(from: store.day(1)))
        try finish(day: -1, draft, target: 0)
        #expect(planned.day == store.day(0))
        #expect(planned.isOpen)
        #expect(planned.startMinute == 15 * 60)
        #expect(planned.plannedMinutes == 45)
        #expect(blocks(of: todo, on: 1).isEmpty)
        #expect(blocks(of: todo, on: 0).map(\.id) == [planned.id])
        #expect(old.movedTo == store.day(0))
        #expect(old.movedDay(finishedAt: store.now) == store.day(0))
    }

    /// The guard leaves the reviewed block itself out: tonight's own block
    /// carries to tomorrow as before.
    @Test func tomorrowCarriesTodaysOwnBlockInTheEvening() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0, startMinute: 9 * 60, plannedMinutes: 45)
        let draft = try draft([(block, .tomorrow)], day: 0)
        #expect(try carryOutcome(block, draft) == .carry(to: store.day(1)))
        try finish(day: 0, draft)
        let moved = try #require(blocks(of: todo, on: 1).first)
        #expect(blocks(of: todo, on: 1).count == 1)
        #expect(moved.isOpen)
        #expect(moved.startMinute == 9 * 60)
        #expect(moved.plannedMinutes == 45)
        #expect(block.movedTo == store.day(1))
    }

    @Test func tomorrowOnACompletedTaskAlreadyPlannedTomorrowAddsNothing() throws {
        let todo = store.todo()
        doneBlock(todo, day: -2, actual: 30)
        let block = store.block(todo, day: -1)
        store.block(todo, day: 1, startMinute: 11 * 60)
        let draft = try draft([(block, .tomorrow)], day: -1)
        #expect(try carryOutcome(block, draft) == .carry(to: store.day(1)))
        try finish(day: -1, draft)
        #expect(blocks(of: todo, on: 1).map(\.startMinute) == [11 * 60])
        #expect(todo.completedAt == store.instant(-2))
    }

    /// H1: Finish closes or ticks every block on the reviewed day, so none of
    /// them counts as planned. With both on Tomorrow, one block lands there.
    @Test(arguments: [ReviewChoice.backlog, .tomorrow])
    func theReviewedDaysOwnBlocksDontCountAsPlanned(siblingChoice: ReviewChoice) throws {
        let todo = store.todo()
        let ticked = doneBlock(todo, day: 0, startMinute: 9 * 60)
        let sibling = store.block(todo, day: 0, startMinute: 15 * 60)
        var draft = ReviewDraft()
        draft.toggleNotDoneMark(for: ticked, minutes: 30)
        draft.setChoice(.tomorrow, for: ticked)
        draft.setChoice(siblingChoice, for: sibling)
        #expect(try carryOutcome(ticked, draft) == .carry(to: store.day(1)))
        try finish(day: 0, draft)
        #expect(blocks(of: todo, on: 1).filter(\.isOpen).count == 1)
        #expect(ticked.movedDay(finishedAt: store.now) == store.day(1))
        if siblingChoice == .tomorrow {
            #expect(sibling.movedDay(finishedAt: store.now) == store.day(1))
        }
    }

    /// A ticked block marked not done and sent to Tomorrow, and an open block
    /// of the same task marked Done, on tonight's review: the task is done,
    /// so nothing is carried, in either row order.
    @Test(arguments: [true, false])
    func aDoneOnTheSameDayStopsTheCarry(doneFirst: Bool) throws {
        let todo = store.todo()
        let ticked = doneBlock(todo, day: 0, startMinute: doneFirst ? 15 * 60 : 9 * 60)
        let open = store.block(todo, day: 0, startMinute: doneFirst ? 9 * 60 : 15 * 60)
        var draft = ReviewDraft()
        draft.toggleNotDoneMark(for: ticked, minutes: 30)
        draft.setChoice(.tomorrow, for: ticked)
        draft.setChoice(.done(actualMinutes: 20), for: open)
        #expect(try carryOutcome(ticked, draft) == .wontCarry)
        try finish(day: 0, draft)
        #expect(blocks(of: todo, on: 1).isEmpty)
        #expect(open.outcome == .done)
        #expect(todo.completedAt == store.now)
        #expect(ticked.movedTo == store.day(1))
        // Nothing there, so the row reads "Moved".
        #expect(ticked.movedDay(finishedAt: store.now) == nil)
    }

    /// As `dropWinsOverTomorrowForTheSameTodo`, with the morning move.
    @Test func aDropWinsOverTheMorningMove() throws {
        let todo = store.todo()
        let moved = store.block(todo, day: -1, startMinute: 9 * 60)
        let dropped = store.block(todo, day: -1, startMinute: 15 * 60)
        store.block(todo, day: 1)
        try finish(day: -1, try draft([(moved, .tomorrow), (dropped, .drop)], day: -1), target: 0)
        #expect((todo.blocks ?? []).allSatisfy { !$0.isOpen })
        #expect(todo.cancelledAt == store.now)
    }

    // Value: protects=a failed Finish puts a block the morning move took to today back on tomorrow at once, so Try Again moves it again and the store never has it twice; fails_when=finish rethrows without refetching, so the moved block keeps reading today; why_new=D7 makes Finish change an open block's day, which no earlier write did; seam=none; no_claim=what the app's @Query shows
    @Test func failedFinishPutsAMovedBlockBackOnItsDay() throws {
        let today = CalendarDay(.now)
        let yesterday = today.previous
        let tomorrow = today.next
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Seed", backlogSortIndex: 0)
            $0.insert(todo)
            $0.insert(Block(todo: todo, day: yesterday, startMinute: 540, plannedMinutes: 30))
            $0.insert(Block(todo: todo, day: tomorrow, startMinute: 900, plannedMinutes: 45))
        }
        defer { store.remove() }
        let all = try store.fetch(FetchDescriptor<Block>())
        let old = try #require(all.first { $0.day == yesterday })
        let planned = try #require(all.first { $0.day == tomorrow })
        var draft = ReviewDraft()
        draft.setChoice(.tomorrow, for: old)

        #expect(throws: (any Error).self) {
            try DayReview.finish(
                day: yesterday, blocks: all, draft: draft, targetDay: today, now: .now, in: store.context
            )
        }
        #expect(planned.day == tomorrow)
        #expect(planned.isOpen)
        #expect(old.isOpen)
        #expect(old.movedTo == nil)
        #expect(draft.choice(for: old) == .tomorrow)
    }

    /// H2: the app passes only the reviewed day's blocks; every block gives
    /// the same answers, and Finish the same result.
    @Test(arguments: [true, false])
    func carryOutcomeStillDoneDayAndFinishReadOnlyTheReviewedDay(dayOnly: Bool) throws {
        let todo = store.todo()
        doneBlock(todo, day: -3)
        let block = doneBlock(todo, day: -1, startMinute: 9 * 60)
        let sibling = doneBlock(todo, day: -1, startMinute: 15 * 60)
        store.block(todo, day: 0, startMinute: 18 * 60)
        var draft = try draft([(sibling, .done(actualMinutes: 30))], day: -1)
        draft.toggleNotDoneMark(for: block, minutes: 30)
        draft.setChoice(.tomorrow, for: block)
        let all: [Block] = try store.fetch()
        let given = dayOnly ? try blocks(on: -1) : all
        #expect(try carryOutcome(block, draft, dayOnly: dayOnly) == .stays(on: store.day(0)))
        #expect(draft.stillDoneDay(for: block, from: given, markedDone: []) == store.day(-3))
        try DayReview.finish(
            day: store.day(-1), blocks: given, draft: draft, targetDay: store.day(1), now: store.now, in: store.context
        )
        #expect(block.outcome == .moved)
        #expect(block.movedTo == store.day(0))
        #expect(blocks(of: todo, on: 1).isEmpty)
        #expect(sibling.outcome == .done)
    }
}
