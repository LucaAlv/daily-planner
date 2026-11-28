import Foundation
import SwiftData
import Testing

@Suite("Day summary")
struct DaySummaryTests {
    let store: Store

    init() throws { store = try Store() }

    /// A block ticked done on Today, optionally with a confirmed actual time.
    @discardableResult
    func doneBlock(day offset: Int, planned: Int = 30, actual: Int? = nil, startMinute: Int? = 9 * 60) -> Block {
        let block = store.block(store.todo(), day: offset, startMinute: startMinute, plannedMinutes: planned)
        block.markDone(at: store.instant(offset))
        block.actualMinutes = actual
        return block
    }

    func summary(day offset: Int, draft: ReviewDraft? = nil, markedDone: Set<UUID> = []) throws -> DaySummary {
        let blocks: [Block] = try store.fetch()
        let draft = draft ?? ReviewDraft()
        return DaySummary(day: store.day(offset), from: blocks, draft: draft, markedDone: markedDone)
    }

    func draft(day offset: Int, _ choices: [(Block, ReviewChoice)]) throws -> ReviewDraft {
        var draft = ReviewDraft()
        for (block, choice) in choices { draft.setChoice(choice, for: block) }
        return draft
    }

    func sample(basis: Int, actual: Int, clamped: Int = 0, daysBack: Int? = nil) -> EstimateAccuracy.Sample {
        EstimateAccuracy.Sample(
            basisMinutes: basis, actualMinutes: actual, clampedCount: clamped, earliestDaysBack: daysBack
        )
    }

    /// Figures set by hand, for the wording tests.
    func figures(
        planned: Int = 0, count: Int = 0, done: Int = 0, pending: Int = 0, actual: Int = 0, basis: Int = 0
    ) -> DaySummary {
        var summary = DaySummary(day: store.today, from: [], draft: ReviewDraft(), markedDone: [])
        summary.plannedMinutes = planned
        summary.plannedCount = count
        summary.doneCount = done
        summary.pendingCount = pending
        summary.actualMinutes = actual
        summary.accuracySample = sample(basis: basis, actual: actual)
        return summary
    }

    // MARK: DaySummary

    @Test func countsEveryKindOfBlockOnTheDay() throws {
        let confirmed = doneBlock(day: -1, planned: 30)
        doneBlock(day: -1, planned: 60)
        let marked = store.block(store.todo(), day: -1, plannedMinutes: 15)
        let backlog = store.block(store.todo(), day: -1, plannedMinutes: 30)
        store.block(store.todo(), day: -1, plannedMinutes: 45)
        store.block(store.todo(), day: -1, plannedMinutes: 30, outcome: .moved)
        store.block(store.todo(), day: -1, startMinute: nil, plannedMinutes: 20)
        store.block(store.todo(), day: -2, plannedMinutes: 30, outcome: .done, actualMinutes: 30)
        store.block(store.todo(), day: -1, plannedMinutes: 30).todo = nil

        let draft = try draft(day: -1, [(confirmed, .done(actualMinutes: 40)), (backlog, .backlog)])
        let summary = try summary(day: -1, draft: draft, markedDone: [marked.id])
        #expect(summary.plannedCount == 7)
        #expect(summary.plannedMinutes == 30 + 60 + 15 + 30 + 45 + 30 + 20)
        #expect(summary.doneCount == 3)
        #expect(summary.pendingCount == 2)
        #expect(summary.actualMinutes == 40)
        #expect(summary.accuracySample == sample(basis: 30, actual: 40))

        let dayOnly = Block.review(on: store.day(-1), from: try store.fetch())
        #expect(DaySummary(day: store.day(-1), from: dayOnly, draft: draft, markedDone: [marked.id]) == summary)
    }

    /// D4: a block another day's Drop closed counts as planned, not done.
    @Test func blockClosedByAnotherDaysDropCountsAsPlanned() throws {
        let todo = store.todo()
        let earlier = store.block(todo, day: -2)
        store.block(todo, day: -1, plannedMinutes: 45)
        try DayReview.finish(
            day: store.day(-2), blocks: try store.fetch(), draft: try draft(day: -2, [(earlier, .drop)]),
            targetDay: store.day(1), now: store.now, in: store.context
        )
        let summary = try summary(day: -1)
        #expect(summary.plannedCount == 1)
        #expect(summary.plannedMinutes == 45)
        #expect(summary.doneCount == 0)
    }

    @Test func draftChoiceOverridesTheStoredStateBothWays() throws {
        let done = doneBlock(day: -1, planned: 30, actual: 30)
        let open = store.block(store.todo(), day: -1, plannedMinutes: 60)
        let summary = try summary(day: -1, draft: try draft(day: -1, [(done, .tomorrow), (open, .done(actualMinutes: 40))]))
        #expect(summary.doneCount == 1)
        #expect(summary.actualMinutes == 40)
        #expect(summary.accuracySample == sample(basis: 60, actual: 40))
    }

    /// Mark as Not Done: the block leaves the Done count before Finish and
    /// stays out of it with an outcome; it's still planned.
    @Test func aTickedBlockMarkedNotDoneDoesntCountAsDone() throws {
        let block = doneBlock(day: -1, planned: 30, actual: 40)
        let before = try summary(day: -1)
        var draft = try draft(day: -1, [(block, ReviewChoice.done(actualMinutes: 40))])
        draft.setChoice(nil, for: block)
        draft.toggleNotDoneMark(for: block, minutes: 40)
        let marked = try summary(day: -1, draft: draft)
        #expect(before.doneCount == 1)
        #expect(marked.doneCount == 0)
        #expect(marked.pendingCount == 0)
        #expect(marked.actualMinutes == 0)
        #expect(marked.plannedCount == before.plannedCount)
        #expect(marked.plannedMinutes == before.plannedMinutes)
        draft.setChoice(.backlog, for: block)
        #expect(try summary(day: -1, draft: draft).doneCount == 0)
    }

    /// A tick or untick on Today mid-review makes the choice stop applying.
    @Test func basisChangeMidReviewDropsTheChoice() throws {
        let ticked = store.block(store.todo(), day: -1)
        let unticked = doneBlock(day: -1)
        let draft = try draft(day: -1, [(ticked, .done(actualMinutes: 40)), (unticked, .done(actualMinutes: 50))])
        ticked.markDone(at: store.now)
        unticked.reopen()
        let summary = try summary(day: -1, draft: draft)
        #expect(summary.doneCount == 1)
        #expect(summary.pendingCount == 1)
        #expect(summary.actualMinutes == 0)
        #expect(summary.accuracySample == sample(basis: 0, actual: 0))
    }

    /// D4: a block locked under the review counts as planned, never done,
    /// whatever Mark as Done or a choice made while it was open still say.
    /// "snoozed" stands for an outcome from a newer build.
    @Test(arguments: ["moved", "backlog", "dropped", "snoozed"])
    func lockedBlocksNeverCountAsDone(outcomeRaw: String) throws {
        let untouched = store.block(store.todo(), day: -1)
        let marked = store.block(store.todo(), day: -1)
        let choseDone = store.block(store.todo(), day: -1)
        let choseTomorrow = store.block(store.todo(), day: -1)
        let draft = try draft(day: -1, [(choseDone, .done(actualMinutes: 30)), (choseTomorrow, .tomorrow)])
        for block in [untouched, marked, choseDone, choseTomorrow] { block.outcomeRaw = outcomeRaw }
        let summary = try summary(day: -1, draft: draft, markedDone: [marked.id])
        #expect(summary == figures(planned: 4 * 30, count: 4))
    }

    /// A done row follows its latest choice, as `ReviewView`'s actions leave
    /// it: a prefilled time confirmed again counts the new time; Unconfirm
    /// clears the choice, so the row is done but pending (a stored done block
    /// by its outcome, an open one while Mark as Done holds it); Mark as Not
    /// Done drops the mark and the choice, so the open block is not done.
    @Test func doneRowsFollowTheirLatestChoice() throws {
        let reconfirmed = doneBlock(day: -1, planned: 30, actual: 50)
        let unconfirmed = doneBlock(day: -1, planned: 60, actual: 45)
        let markedThenUnconfirmed = store.block(store.todo(), day: -1, plannedMinutes: 15)
        let markedThenUnmarked = store.block(store.todo(), day: -1, plannedMinutes: 20)
        var draft = try draft(day: -1, [
            (reconfirmed, .done(actualMinutes: 40)),
            (markedThenUnconfirmed, .done(actualMinutes: 25)),
            (markedThenUnmarked, .done(actualMinutes: 25)),
        ])
        for block in [unconfirmed, markedThenUnconfirmed, markedThenUnmarked] { draft.setChoice(nil, for: block) }
        let summary = try summary(day: -1, draft: draft, markedDone: [markedThenUnconfirmed.id])
        #expect(summary.doneCount == 3)
        #expect(summary.pendingCount == 2)
        #expect(summary.actualMinutes == 40)
        #expect(summary.accuracySample == sample(basis: 30, actual: 40))
    }

    @Test func reReviewIncludesPrefilledTimesAndTheNewBlock() throws {
        doneBlock(day: -1, planned: 30, actual: 50)
        store.review(day: -1)
        store.block(store.todo(), day: -1, plannedMinutes: 15)
        let summary = try summary(day: -1)
        #expect(summary.plannedCount == 2)
        #expect(summary.plannedMinutes == 45)
        #expect(summary.actualMinutes == 50)
        #expect(summary.accuracySample == sample(basis: 30, actual: 50))
    }

    @Test func clampsEachBlockBeforeSumming() throws {
        let tiny = doneBlock(day: -1, planned: 0)
        let huge = doneBlock(day: -1, planned: .max)
        for _ in 0..<5 { store.block(store.todo(), day: -1, plannedMinutes: .max) }
        let draft = try draft(day: -1, [(tiny, .done(actualMinutes: .max)), (huge, .done(actualMinutes: -5))])
        let summary = try summary(day: -1, draft: draft)
        #expect(summary.plannedMinutes == 1 + 1440 + 5 * 1440)
        #expect(summary.actualMinutes == 1440 + 5)
        #expect(summary.accuracySample == sample(basis: 1 + 1440, actual: 1440 + 5, clamped: 2))
    }

    @Test func emptyDayIsAllZero() throws {
        store.block(store.todo(), day: -2)
        #expect(try summary(day: -1) == figures())
    }

    /// A draft rebuilt after Finish reads the saved blocks, so
    /// the outgoing view keeps showing the same figures, digest and a
    /// complete draft while the next day slides in.
    @Test func draftRebuiltAfterFinishKeepsTheSummary() throws {
        let confirmed = doneBlock(day: -1, planned: 30, actual: 45)
        doneBlock(day: -1, planned: 60, actual: 2000)
        let pending = doneBlock(day: -1, planned: 60)
        let marked = store.block(store.todo(), day: -1, plannedMinutes: 15)
        let tomorrow = store.block(store.todo(), day: -1, plannedMinutes: 30)
        let backlog = store.block(store.todo(), day: -1, plannedMinutes: 45)
        let drop = store.block(store.todo(), day: -1, plannedMinutes: 20)
        let draft = try draft(day: -1, [
            (confirmed, .done(actualMinutes: 50)), (pending, .done(actualMinutes: 90)),
            (marked, .done(actualMinutes: 20)), (tomorrow, .tomorrow), (backlog, .backlog), (drop, .drop),
        ])
        let before = try summary(day: -1, draft: draft, markedDone: [marked.id])
        #expect(before.pendingCount == 0)

        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(), draft: draft,
            targetDay: store.day(1), now: store.now, in: store.context
        )
        let blocks = Block.review(on: store.day(-1), from: try store.fetch())
        let rebuilt = ReviewDraft()

        #expect(try summary(day: -1, draft: rebuilt, markedDone: [marked.id]) == before)
        #expect(SummaryText.digest(try summary(day: -1, draft: rebuilt)) == SummaryText.digest(before))
        #expect(rebuilt.isComplete(for: blocks))
        // The stale draft reads the stored times too, so it agrees.
        #expect(try summary(day: -1, draft: draft, markedDone: [marked.id]) == before)
    }

    // MARK: EstimateAccuracy

    @Test func ratioIsNilWithoutABasis() {
        #expect(EstimateAccuracy.ratio(sample(basis: 0, actual: 30)) == nil)
        #expect(EstimateAccuracy.ratio(sample(basis: 40, actual: 30)) == 0.75)
    }

    /// 5m that took 15m and 2h that took 2h: 135/125, not the mean of 3 and 1.
    @Test func accuracyIsARatioOfSums() throws {
        let short = doneBlock(day: -1, planned: 5)
        let long = doneBlock(day: -1, planned: 120)
        let draft = try draft(day: -1, [(short, .done(actualMinutes: 15)), (long, .done(actualMinutes: 120))])
        let ratio = try #require(EstimateAccuracy.ratio(try summary(day: -1, draft: draft).accuracySample))
        #expect(abs(ratio - 1.08) < 0.000_001)
    }

    @Test(arguments: [
        (21, 20, "1.1", "1.1"), (3, 20, "0.2", "0.2"), (1, 40, "<0.1", "less than 0.1"), (1, 20, "0.1", "0.1"),
        (24, 25, "1.0", "1.0"), (617, 50, "12.3", "12.3"), (1, 1, "1.0", "1.0"),
    ] as [(Int, Int, String, String)])
    func labelRoundsHalfUpToOneDecimal(actual: Int, basis: Int, label: String, spoken: String) {
        #expect(EstimateAccuracy.label(sample(basis: basis, actual: actual)) == label)
        #expect(EstimateAccuracy.spokenLabel(sample(basis: basis, actual: actual)) == spoken)
    }

    @Test func earlierSampleCoversTheThirteenDaysBeforeTheReviewedDay() throws {
        doneBlock(day: -13, planned: 30, actual: 60)
        doneBlock(day: -14, planned: 30, actual: 90)
        doneBlock(day: 0, planned: 30, actual: 90)
        doneBlock(day: 1, planned: 30, actual: 90)
        doneBlock(day: -2, planned: 30)
        store.block(store.todo(), day: -3, outcome: .backlog, actualMinutes: 90)
        doneBlock(day: -4, planned: 30, actual: 90).todo = nil
        let earlier = EstimateAccuracy.earlierSample(endingOn: store.day(0), days: 14, history: try store.fetch())
        #expect(earlier == sample(basis: 30, actual: 60, daysBack: 13))
    }

    // MARK: Effort

    /// A task carried once and then finished: planned 1h, worked 1h, done
    /// in 1h reads 2.0×. The effort adds to actual only.
    @Test func earlierSampleAddsEffortToTheFinishingBlock() throws {
        let todo = store.todo()
        store.block(todo, day: -3, plannedMinutes: 60, outcome: .moved, actualMinutes: 60)
        let done = store.block(todo, day: -2, plannedMinutes: 60)
        done.markDone(at: store.instant(-2))
        done.actualMinutes = 60
        let earlier = EstimateAccuracy.earlierSample(endingOn: store.day(0), days: 14, history: try store.fetch())
        #expect(earlier == sample(basis: 60, actual: 120, daysBack: 2))
    }

    /// No done block, no planned basis: an unfinished task's effort waits.
    @Test func earlierSampleSkipsAnUnfinishedTasksEffort() throws {
        let todo = store.todo()
        store.block(todo, day: -3, plannedMinutes: 60, outcome: .moved, actualMinutes: 60)
        store.block(todo, day: -2, plannedMinutes: 60, outcome: .backlog, actualMinutes: 60)
        let earlier = EstimateAccuracy.earlierSample(endingOn: store.day(0), days: 14, history: try store.fetch())
        #expect(earlier == sample(basis: 0, actual: 0))
    }

    /// The window follows the finishing block: effort from before it counts
    /// when the task was finished inside it, and effort inside it doesn't
    /// when the task was finished on the reviewed day or later.
    @Test func earlierSampleFollowsTheFinishingBlocksDay() throws {
        let early = store.todo()
        store.block(early, day: -20, plannedMinutes: 60, outcome: .moved, actualMinutes: 45)
        let done = store.block(early, day: -2, plannedMinutes: 60)
        done.markDone(at: store.instant(-2))
        done.actualMinutes = 60

        let late = store.todo()
        store.block(late, day: -3, plannedMinutes: 60, outcome: .moved, actualMinutes: 60)
        let lateDone = store.block(late, day: 0, plannedMinutes: 60)
        lateDone.markDone(at: store.instant(0))
        lateDone.actualMinutes = 60

        let earlier = EstimateAccuracy.earlierSample(endingOn: store.day(0), days: 14, history: try store.fetch())
        #expect(earlier == sample(basis: 60, actual: 105, daysBack: 2))
    }

    /// Two done blocks of one task: the effort counts once, on the latest.
    @Test func earlierSampleCountsEffortOnceOnTheLatestDoneBlock() throws {
        let todo = store.todo()
        let first = store.block(todo, day: -4, plannedMinutes: 30)
        first.markDone(at: store.instant(-4))
        first.actualMinutes = 30
        store.block(todo, day: -3, plannedMinutes: 60, outcome: .moved, actualMinutes: 60)
        let last = store.block(todo, day: -2, plannedMinutes: 30)
        last.markDone(at: store.instant(-2))
        last.actualMinutes = 30
        let earlier = EstimateAccuracy.earlierSample(endingOn: store.day(0), days: 14, history: try store.fetch())
        #expect(earlier == sample(basis: 60, actual: 120, daysBack: 4))
    }

    /// The reviewed day finishes the task: earlier effort and the draft's
    /// own Worked on It row add to the accuracy sample's actual only.
    @Test func summaryAddsEffortToAccuracyOnly() throws {
        let todo = store.todo()
        store.block(todo, day: -2, plannedMinutes: 60, outcome: .moved, actualMinutes: 60)
        let worked = store.block(todo, day: 0, startMinute: 9 * 60, plannedMinutes: 30)
        let done = store.block(todo, day: 0, startMinute: 14 * 60, plannedMinutes: 60)
        var draft = try draft(day: 0, [(worked, .backlog), (done, .done(actualMinutes: 60))])
        draft.setWorked(30, for: worked)
        let summary = try summary(day: 0, draft: draft)
        #expect(summary.plannedMinutes == 90)
        #expect(summary.actualMinutes == 60)
        #expect(summary.accuracySample == sample(basis: 60, actual: 150))
    }

    /// A re-review: a locked row's stored effort counts like the draft's.
    @Test func summaryReadsALockedRowsStoredEffort() throws {
        let todo = store.todo()
        store.block(todo, day: 0, startMinute: 9 * 60, plannedMinutes: 30, outcome: .moved, actualMinutes: 30)
        let done = store.block(todo, day: 0, startMinute: 14 * 60, plannedMinutes: 60)
        done.markDone(at: store.instant(0))
        done.actualMinutes = 60
        #expect(try summary(day: 0).accuracySample == sample(basis: 60, actual: 90))
    }

    /// A stored done block on a later day finishes the task and carries the
    /// effort, so the reviewed day adds none.
    @Test func summaryLeavesEffortToALaterDoneBlock() throws {
        let todo = store.todo()
        store.block(todo, day: -3, plannedMinutes: 60, outcome: .moved, actualMinutes: 60)
        let done = store.block(todo, day: -2, plannedMinutes: 60)
        done.markDone(at: store.instant(-2))
        done.actualMinutes = 60
        let later = store.block(todo, day: -1, plannedMinutes: 30)
        later.markDone(at: store.instant(-1))
        later.actualMinutes = 30
        #expect(try summary(day: -2).accuracySample == sample(basis: 60, actual: 60))
    }

    /// The pooled window for `day` with `draft`: the reviewed day and the
    /// days before it, as a view showing accuracy would combine them.
    func pooled(day offset: Int, draft: ReviewDraft) throws -> EstimateAccuracy.Sample? {
        let earlier = EstimateAccuracy.earlierSample(
            endingOn: store.day(offset), days: 14, history: try store.fetch(), reviewing: draft
        )
        let current = try summary(day: offset, draft: draft).accuracySample
        return EstimateAccuracy.window(earlier: earlier, current: current)?.sample
    }

    /// A task done earlier and ticked again in tonight's review: the draft's
    /// tick finishes it, so its effort counts once in the window, not on the
    /// earlier done block as well.
    @Test func windowCountsEffortOnceWhenTheDraftTicksALaterBlock() throws {
        let todo = store.todo()
        store.block(todo, day: -3, plannedMinutes: 60, outcome: .moved, actualMinutes: 60)
        let earlierDone = store.block(todo, day: -2, plannedMinutes: 60)
        earlierDone.markDone(at: store.instant(-2))
        earlierDone.actualMinutes = 60
        let open = store.block(todo, day: 0, plannedMinutes: 60)
        let draft = try draft(day: 0, [(open, .done(actualMinutes: 60))])
        #expect(try pooled(day: 0, draft: draft)?.basisMinutes == 120)
        #expect(try pooled(day: 0, draft: draft)?.actualMinutes == 180)
    }

    /// The draft unticks the reviewed day's done block: the earlier done
    /// block finishes the task again, so the effort stays in the window.
    @Test func windowKeepsEffortWhenTheDraftUnticksTheFinishingBlock() throws {
        let todo = store.todo()
        store.block(todo, day: -3, plannedMinutes: 60, outcome: .moved, actualMinutes: 60)
        let earlierDone = store.block(todo, day: -2, plannedMinutes: 60)
        earlierDone.markDone(at: store.instant(-2))
        earlierDone.actualMinutes = 60
        let reviewed = store.block(todo, day: 0, plannedMinutes: 60)
        reviewed.markDone(at: store.instant(0))
        reviewed.actualMinutes = 60
        var draft = try draft(day: 0, [(reviewed, .backlog)])
        draft.setWorked(30, for: reviewed)
        #expect(try pooled(day: 0, draft: draft)?.basisMinutes == 60)
        #expect(try pooled(day: 0, draft: draft)?.actualMinutes == 150)
    }

    @Test func earlierSampleKnowsTheEarliestDay() throws {
        doneBlock(day: -1, planned: 30, actual: 30)
        doneBlock(day: -2, planned: 30, actual: 45)
        let earlier = EstimateAccuracy.earlierSample(endingOn: store.day(0), days: 14, history: try store.fetch())
        #expect(earlier == sample(basis: 60, actual: 75, daysBack: 2))
    }

    @Test func earlierSampleClampsCorruptHistory() throws {
        doneBlock(day: -1, planned: 0, actual: .max)
        doneBlock(day: -2, planned: .max, actual: -5)
        let earlier = EstimateAccuracy.earlierSample(endingOn: store.day(0), days: 14, history: try store.fetch())
        #expect(earlier == sample(basis: 1 + 1440, actual: 1440 + 5, clamped: 2, daysBack: 2))
    }

    /// `Store.now` is the DST day, so this window has a 23-hour day in it.
    @Test func earlierSampleCountsCalendarDaysAcrossDST() throws {
        doneBlock(day: -11, planned: 30, actual: 30)
        doneBlock(day: -12, planned: 30, actual: 90)
        let earlier = EstimateAccuracy.earlierSample(endingOn: store.day(2), days: 14, history: try store.fetch())
        #expect(earlier == sample(basis: 30, actual: 30, daysBack: 13))
    }

    @Test func oneDayWindowHasNoEarlierDays() throws {
        doneBlock(day: -1, planned: 30, actual: 30)
        let earlier = EstimateAccuracy.earlierSample(endingOn: store.day(0), days: 1, history: try store.fetch())
        #expect(earlier == sample(basis: 0, actual: 0))
    }

    @Test func windowIsNilWithoutAnyBasis() {
        #expect(EstimateAccuracy.window(earlier: sample(basis: 0, actual: 0), current: sample(basis: 0, actual: 0)) == nil)
    }

    @Test func windowOfTheReviewedDayAloneHasNoEarlierDays() throws {
        let window = try #require(
            EstimateAccuracy.window(earlier: sample(basis: 0, actual: 0), current: sample(basis: 30, actual: 45))
        )
        #expect(!window.includesEarlierDays)
        #expect(window.daysCovered == 1)
        #expect(window.ratio == 1.5)
    }

    /// The day and the window can have the same ratio; the row still shows.
    @Test func windowWithOneEarlierBlockIncludesEarlierDays() throws {
        let window = try #require(
            EstimateAccuracy.window(earlier: sample(basis: 30, actual: 30, daysBack: 1), current: sample(basis: 60, actual: 60))
        )
        #expect(window.includesEarlierDays)
        #expect(window.ratio == 1.0)
    }

    /// No confirmed time on the reviewed day (or no reviewed day at all, as a
    /// later Plan Tomorrow caller would pass): the earlier days alone.
    @Test func windowWithAnEmptyCurrentIsTheEarlierRatio() throws {
        let window = try #require(
            EstimateAccuracy.window(earlier: sample(basis: 40, actual: 50, daysBack: 3), current: sample(basis: 0, actual: 0))
        )
        #expect(window.ratio == 1.25)
        #expect(window.includesEarlierDays)
    }

    @Test(arguments: [(2, 3), (1, 2), (13, 14)] as [(Int, Int)])
    func windowCoversFromTheEarliestDay(daysBack: Int, covered: Int) throws {
        let window = try #require(
            EstimateAccuracy.window(earlier: sample(basis: 30, actual: 30, daysBack: daysBack), current: sample(basis: 0, actual: 0))
        )
        #expect(window.daysCovered == covered)
    }

    @Test func windowAddsUpClamps() throws {
        let window = try #require(
            EstimateAccuracy.window(
                earlier: sample(basis: 30, actual: 30, clamped: 2, daysBack: 1), current: sample(basis: 30, actual: 30, clamped: 1)
            )
        )
        #expect(window.sample.clampedCount == 3)
    }

    // MARK: SummaryText

    @Test(arguments: [
        (0, 1, 0, "0 of 1 block", "Done, 0 of 1 block"),
        (1, 1, 0, "1 of 1 block", "Done, 1 of 1 block"),
        (3, 3, 0, "All 3 blocks", "Done, all 3 blocks"),
        (2, 3, 0, "2 of 3 blocks", "Done, 2 of 3 blocks"),
        (1, 3, 2, "1 of 3 blocks", "Done, 1 of 3 blocks, 2 later today"),
    ] as [(Int, Int, Int, String, String)])
    func doneLine(done: Int, count: Int, laterToday: Int, visible: String, spoken: String) {
        let line = SummaryText.done(figures(count: count, done: done), laterToday: laterToday)
        #expect(line.label == "Done")
        #expect(line.visible == visible)
        #expect(line.spoken == spoken)
        #expect(line.detail == (laterToday > 0 ? "\(laterToday) later today" : nil))
    }

    @Test func timeLineWithNothingDone() {
        let line = SummaryText.time(figures(planned: 240, count: 4))
        #expect(line == SummaryText.Line(label: "Time", visible: "4h planned", spoken: "Time, 4 hours planned"))
    }

    @Test func timeLineWithNothingConfirmed() {
        let line = SummaryText.time(figures(planned: 120, count: 3, done: 2, pending: 2))
        #expect(line.visible == "2h planned")
        #expect(line.detail == "2 still to confirm")
        #expect(line.spoken == "Time, 2 hours planned, 2 still to confirm")
    }

    @Test func timeLineWithSomeConfirmed() {
        let line = SummaryText.time(figures(planned: 135, count: 3, done: 2, pending: 1, actual: 50))
        #expect(line.visible == "50m done · 2h 15m planned")
        #expect(line.detail == "1 still to confirm")
        #expect(line.spoken == "Time, 50 minutes done, 2 hours 15 minutes planned, 1 still to confirm")
    }

    @Test func timeLineWithEverythingConfirmed() {
        let line = SummaryText.time(figures(planned: 135, count: 3, done: 2, actual: 50))
        #expect(line.visible == "50m done · 2h 15m planned")
        #expect(line.detail == nil)
        #expect(line.spoken == "Time, 50 minutes done, 2 hours 15 minutes planned")
    }

    @Test func accuracyLine() {
        let line = SummaryText.accuracy(sample(basis: 20, actual: 21))
        #expect(line.label == "Accuracy")
        #expect(line.visible == "Took 1.1× the planned time")
        #expect(line.spoken == "Accuracy, took 1.1 times the planned time")
        let tiny = SummaryText.accuracy(sample(basis: 40, actual: 1))
        #expect(tiny.visible == "Took <0.1× the planned time")
        #expect(tiny.spoken == "Accuracy, took less than 0.1 times the planned time")
    }

    @Test(arguments: [(2, "Last 3 days"), (13, "Last 14 days")] as [(Int, String)])
    func windowLineNamesTheRealSpan(daysBack: Int, label: String) throws {
        let window = try #require(
            EstimateAccuracy.window(earlier: sample(basis: 10, actual: 13, daysBack: daysBack), current: sample(basis: 0, actual: 0))
        )
        let line = SummaryText.window(window)
        #expect(line.label == label)
        #expect(line.visible == "Tasks took 1.3× the planned time")
        #expect(line.spoken == "\(label), tasks took 1.3 times the planned time")
    }

    @Test func digestWaitsForEveryTime() {
        #expect(SummaryText.digest(figures(count: 4, done: 3, pending: 1, actual: 30, basis: 30)) == nil)
    }

    @Test func digestWithoutDoneBlocks() {
        let digest = SummaryText.digest(figures(planned: 120, count: 4))
        #expect(digest == SummaryText.Digest(full: "0 of 4 done", short: "0 of 4 done", spoken: "0 of 4 done"))
    }

    @Test func digestWithARatio() {
        let digest = SummaryText.digest(figures(count: 4, done: 3, actual: 21, basis: 20))
        #expect(digest == SummaryText.Digest(
            full: "3 of 4 done · 1.1× planned", short: "3 of 4 done",
            spoken: "3 of 4 done, took 1.1 times the planned time"
        ))
    }
}
