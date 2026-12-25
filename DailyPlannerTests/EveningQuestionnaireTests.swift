import Foundation
import SwiftData
import Testing

/// The evening questionnaire's model: a task marked for a day
/// (`Todo.preferredDay`), the lightweight review (`QuickReview`) and its
/// Finish (`DayReview.finishQuick`), and the session's wording.
@Suite("Evening questionnaire")
struct EveningQuestionnaireTests {
    let store: Store

    init() throws { store = try Store() }

    var today: CalendarDay { store.today }

    func review(on offset: Int) throws -> [Block] {
        Block.review(on: store.day(offset), from: try store.fetch())
    }

    func backlog() throws -> [Todo] {
        Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today)
    }

    @discardableResult
    func doneBlock(_ todo: Todo, day offset: Int, minutes: Int = 30, actual: Int? = nil) -> Block {
        let block = store.block(todo, day: offset, plannedMinutes: minutes)
        block.markDone(at: store.instant(offset))
        block.actualMinutes = actual
        return block
    }

    /// Finishes `days` with `reviews`, Tomorrow landing on `target`.
    @discardableResult
    func finish(
        _ days: [Int], _ reviews: [Int: QuickReview] = [:], filling fill: QuickReview.Choice? = nil, target: Int = 1
    ) throws -> [CalendarDay] {
        try DayReview.finishQuick(
            days: days.map(store.day), reviews: Dictionary(uniqueKeysWithValues: reviews.map { (store.day($0), $1) }),
            filling: fill, targetDay: store.day(target), now: store.now, in: store.context
        )
    }

    // MARK: Preferred day

    @Test func preferredDayCountsFromTodayUntilTheTaskIsPlannedThere() throws {
        let todo = store.todo()
        #expect(todo.activePreferredDay(today: today) == nil)
        todo.preferredDay = store.day(1)
        #expect(todo.activePreferredDay(today: today) == store.day(1))
        // Today counts; a day gone by doesn't.
        todo.preferredDay = store.day(0)
        #expect(todo.activePreferredDay(today: today) == store.day(0))
        todo.preferredDay = store.day(-1)
        #expect(todo.activePreferredDay(today: today) == nil)
    }

    @Test func aBlockOnOrAfterThePreferredDayAnswersIt() throws {
        let before = store.todo("Before")
        before.preferredDay = store.day(1)
        store.block(before, day: -1, outcome: .moved)
        #expect(before.activePreferredDay(today: today) == store.day(1))

        for offset in [1, 2] {
            let after = store.todo("On or after")
            after.preferredDay = store.day(1)
            // Any outcome: the block was placed there, so the wish was met.
            store.block(after, day: offset, outcome: .backlog)
            #expect(after.activePreferredDay(today: today) == nil)
        }
    }

    @Test func planningOnOrAfterThePreferredDayClearsIt() throws {
        let early = store.todo("Early")
        early.preferredDay = store.day(1)
        try early.plan(on: store.day(0), startMinute: 9 * 60, minutes: 30, today: today, in: store.context)
        #expect(early.preferredDay == store.day(1))

        for offset in [1, 2] {
            let todo = store.todo()
            todo.preferredDay = store.day(1)
            try todo.plan(on: store.day(offset), startMinute: nil, minutes: 30, today: today, in: store.context)
            #expect(todo.preferredDay == nil)
        }
    }

    @Test func failedPlanKeepsThePreferredDay() throws {
        let today = CalendarDay(.now)
        let tomorrow = today.next
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Seed")
            todo.preferredDay = tomorrow
            $0.insert(todo)
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(Todo.openDescriptor).first)
        #expect(throws: (any Error).self) {
            try todo.plan(on: tomorrow, startMinute: 9 * 60, minutes: 30, today: today, in: store.context)
        }
        #expect(todo.preferredDay == tomorrow)
    }

    @Test func markedTasksComeFirstByDayThenInBacklogOrder() throws {
        let plain = store.todo("Plain", sortIndex: 0)
        let later = store.todo("Later", sortIndex: 1)
        later.preferredDay = store.day(2)
        let second = store.todo("Second", sortIndex: 3)
        second.preferredDay = store.day(1)
        let first = store.todo("First", sortIndex: 2)
        first.preferredDay = store.day(1)
        let stale = store.todo("Stale", sortIndex: 4)
        stale.preferredDay = store.day(-1)

        let bubble = Todo.bubbleSections(try backlog(), for: today, today: today, planningDay: .default)
        #expect(bubble.marked.map(\.title) == ["First", "Second", "Later"])
        #expect(bubble.other.map(\.title) == ["Plain", "Stale"])
        _ = plain

        let sections = Todo.planningSections(try backlog(), for: store.day(1), today: today, planningDay: .default)
        #expect(sections.marked.map(\.title) == ["First", "Second"])
        #expect(sections.other.map(\.title) == ["Plain", "Later", "Stale"])
    }

    // MARK: Choices

    @Test func doneBlocksCountAsTickedUntilUnticked() throws {
        let done = doneBlock(store.todo(), day: 0)
        let open = store.block(store.todo(), day: 0)
        let moved = store.block(store.todo(), day: 0, outcome: .moved)
        var review = QuickReview()
        #expect(review.choice(for: done) == .done)
        #expect(review.choice(for: open) == nil)
        #expect(review.choice(for: moved) == nil)

        review.toggleDone(done)
        #expect(review.choice(for: done) == nil)
        review.toggleDone(open)
        #expect(review.choice(for: open) == .done)
        review.toggleDone(open)
        #expect(review.choice(for: open) == nil)

        // A locked block takes no choice.
        review.setChoice(.tomorrow, for: moved)
        #expect(review.choice(for: moved) == nil)
    }

    /// A tick or untick on the Timeline after a choice asks again.
    @Test func aChoiceHoldsOnlyWhileItsBlockIsUnchanged() throws {
        let block = store.block(store.todo(), day: 0)
        var review = QuickReview()
        review.setChoice(.backlog, for: block)
        #expect(review.choice(for: block) == .backlog)
        block.markDone(at: store.now)
        #expect(review.choice(for: block) == .done)
        review.setChoice(nil, for: block)
        #expect(review.choice(for: block) == nil)
        block.reopen()
        #expect(review.choice(for: block) == nil)
    }

    /// Lets `EveningChoices`' watches run: they look at a block after it
    /// changed, from a task.
    func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    /// A tick and an untick on the Timeline put an open block back as it
    /// was; the Done chosen before them mustn't come back with it.
    @Test func aTickElsewhereEndsAChoiceEvenAfterAnUntick() async throws {
        let block = store.block(store.todo(), day: 0)
        let choices = EveningChoices()
        choices.update(today, for: block) { $0.toggleDone(block) }
        #expect(choices.review(for: today).choice(for: block) == .done)
        block.markDone(at: store.now)
        await settle()
        block.reopen()
        await settle()
        #expect(choices.review(for: today).choice(for: block) == nil)
        #expect(choices.review(for: today).tally(for: [block]).left == 1)
    }

    /// Finish ticks Done blocks itself, and a failed save rolls them back:
    /// neither is a tick elsewhere, so a choice still held is kept, and
    /// still watched.
    @Test func finishingKeepsTheChoicesItHolds() async throws {
        let block = store.block(store.todo(), day: 0)
        // Only Worked on It, no choice: still held, and still watched.
        let worked = store.block(store.todo(), day: 0)
        let choices = EveningChoices()
        choices.update(today, for: block) { $0.setChoice(.backlog, for: block) }
        choices.update(today, for: worked) { $0.toggleWorked(worked) }
        choices.finishing {
            for each in [block, worked] {
                each.markDone(at: store.now)
                each.reopen()
            }
        }
        await settle()
        #expect(choices.review(for: today).choice(for: block) == .backlog)
        #expect(choices.review(for: today).isWorked(worked))
        for each in [block, worked] { each.markDone(at: store.now) }
        await settle()
        for each in [block, worked] { each.reopen() }
        await settle()
        #expect(choices.review(for: today).choice(for: block) == nil)
        #expect(!choices.review(for: today).isWorked(worked))
    }

    @Test func tallyCountsDoneRowsOfAllAndWhatsLeft() throws {
        doneBlock(store.todo(), day: 0)
        let unticked = doneBlock(store.todo(), day: 0)
        let chosen = store.block(store.todo(), day: 0)
        store.block(store.todo(), day: 0)
        store.block(store.todo(), day: 0, outcome: .moved)
        var review = QuickReview()
        review.toggleDone(unticked)
        review.setChoice(.tomorrow, for: chosen)
        #expect(review.tally(for: try self.review(on: 0)) == QuickReview.Tally(done: 1, total: 5, left: 2))
    }

    @Test func draftUsesThePlannedTimeAsTheActualTime() throws {
        let planned = doneBlock(store.todo(), day: 0, minutes: 45)
        let confirmed = doneBlock(store.todo(), day: 0, minutes: 45, actual: 60)
        let tiny = doneBlock(store.todo(), day: 0, minutes: 1)
        let open = store.block(store.todo(), day: 0)
        let draft = QuickReview().draft(for: try review(on: 0))
        #expect(draft.choice(for: planned) == .done(actualMinutes: 45))
        #expect(draft.choice(for: confirmed) == .done(actualMinutes: 60))
        #expect(draft.choice(for: tiny) == .done(actualMinutes: ReviewChoice.actualMinutesRange.lowerBound))
        #expect(draft.choice(for: open) == nil)
        #expect(!draft.isComplete(for: try review(on: 0)))
        #expect(QuickReview().draft(for: try review(on: 0), filling: .backlog).choice(for: open) == .backlog)
    }

    // MARK: Finish

    @Test func tomorrowSendsTheTaskBackToTheBacklogMarkedForThePlannedDay() throws {
        let todo = store.todo("Call the bank")
        let block = store.block(todo, day: 0)
        var review = QuickReview()
        review.setChoice(.tomorrow, for: block)
        #expect(try finish([0], [0: review]) == [today])

        #expect(block.outcome == .moved)
        #expect(block.movedTo == store.day(1))
        #expect(todo.blocks?.count == 1)
        #expect(todo.preferredDay == store.day(1))
        #expect(try backlog().map(\.title) == ["Call the bank"])
        #expect(Todo.planningSections(try backlog(), for: store.day(1), today: today, planningDay: .default).marked == [todo])
        #expect(DayReview.unreviewedDays(
            blocks: try store.fetch(), reviews: try store.fetch(), today: today, includingToday: true
        ).isEmpty)
    }

    /// Planned later than the target already: Tomorrow brings that block to
    /// the target, as the old review did, rather than a mark the later
    /// block would answer at once.
    @Test func tomorrowMovesALaterBlockToThePlannedDay() throws {
        let todo = store.todo("Call the bank")
        let block = store.block(todo, day: 0)
        let later = store.block(todo, day: 3, startMinute: 14 * 60)
        var review = QuickReview()
        review.setChoice(.tomorrow, for: block)
        try finish([0], [0: review])

        #expect(block.outcome == .moved && block.movedTo == store.day(1))
        #expect(later.day == store.day(1) && later.startMinute == 14 * 60 && later.isOpen)
        #expect(todo.preferredDay == nil)
    }

    /// Planned before the target already: the task stays there, and the
    /// block says so.
    @Test func tomorrowLeavesAnEarlierBlockWhereItIs() throws {
        let todo = store.todo("Call the bank")
        let block = store.block(todo, day: -1)
        let planned = store.block(todo, day: 0)
        var review = QuickReview()
        review.setChoice(.tomorrow, for: block)
        try finish([-1], [-1: review])

        #expect(block.outcome == .moved && block.movedTo == today)
        #expect(planned.day == today && planned.isOpen)
        #expect(todo.preferredDay == nil)
        #expect(todo.blocks?.count == 2)
    }

    @Test func finishRecordsEveryChoice() throws {
        let done = doneBlock(store.todo("Done"), day: 0, minutes: 40)
        let ticked = store.block(store.todo("Ticked"), day: 0, plannedMinutes: 20)
        let backlog = store.block(store.todo("Backlog"), day: 0)
        let dropped = store.block(store.todo("Dropped"), day: 0)
        var review = QuickReview()
        review.toggleDone(ticked)
        review.setChoice(.backlog, for: backlog)
        review.setChoice(.drop, for: dropped)
        try finish([0], [0: review])

        #expect(done.outcome == .done && done.actualMinutes == 40)
        #expect(ticked.outcome == .done && ticked.actualMinutes == 20 && ticked.todo?.completedAt != nil)
        #expect(backlog.outcome == .backlog && backlog.todo?.preferredDay == nil)
        #expect(dropped.outcome == .dropped && dropped.todo?.cancelledAt != nil)
        #expect(try self.backlog().map(\.title) == ["Backlog"])
    }

    /// Before CloudKit: a confirmed time is kept as stored, even outside the
    /// range, so an older build re-reviewing the day can't cut it down.
    @Test(arguments: [45, 2000])
    func finishKeepsAConfirmedTime(stored: Int) throws {
        let block = doneBlock(store.todo(), day: 0, minutes: 30, actual: stored)
        try finish([0])
        #expect(block.outcome == .done && block.actualMinutes == stored)
        #expect(try store.fetch(FetchDescriptor<DayReview>()).count == 1)
    }

    /// Unticking a done block and sending it to Tomorrow reopens its task.
    @Test func untickedDoneBlockCanGoToTomorrow() throws {
        let todo = store.todo()
        let block = doneBlock(todo, day: 0)
        var review = QuickReview()
        review.toggleDone(block)
        review.setChoice(.tomorrow, for: block)
        try finish([0], [0: review])
        #expect(block.outcome == .moved && block.actualMinutes == nil)
        #expect(todo.completedAt == nil && todo.preferredDay == store.day(1))
    }

    /// Unticking a done block with a confirmed time leaves its row undecided,
    /// so the day isn't finished on the stored time.
    // Value: protects=an unticked done row keeps its day unreviewed until it gets a choice; fails_when=the quick review's draft lets the stored actual time stand in for the cleared choice; why_new=untickedDoneBlockCanGoToTomorrow always sets a choice after the untick; seam=none; no_claim=the full review's own clear path (ReviewTests covers it)
    @Test func anUntickedConfirmedBlockLeavesTheDayUnreviewed() throws {
        let block = doneBlock(store.todo(), day: 0, actual: 45)
        var review = QuickReview()
        review.toggleDone(block)
        #expect(try finish([0], [0: review]).isEmpty)
        #expect(try store.fetch(FetchDescriptor<DayReview>()).isEmpty)
        #expect(try finish([0], [0: review], filling: .backlog) == [today])
        #expect(block.outcome == .backlog)
    }

    /// Done on one block finishes the task, so Tomorrow on its other block
    /// marks nothing.
    @Test func aFinishedTaskIsntMarked() throws {
        let todo = store.todo()
        let first = store.block(todo, day: 0, startMinute: 9 * 60)
        let second = store.block(todo, day: 0, startMinute: 14 * 60)
        var review = QuickReview()
        review.toggleDone(first)
        review.setChoice(.tomorrow, for: second)
        try finish([0], [0: review])
        #expect(second.outcome == .moved)
        #expect(todo.preferredDay == nil)
        #expect(todo.completedAt != nil)
    }

    @Test func aDayWithRowsLeftStaysUnreviewedUnlessSkipped() throws {
        let open = store.block(store.todo("Open"), day: -1)
        let chosen = store.block(store.todo("Chosen"), day: 0)
        var review = QuickReview()
        review.setChoice(.tomorrow, for: chosen)
        #expect(try finish([0, -1], [0: review]) == [today])
        #expect(open.isOpen)

        #expect(try finish([-1], filling: .backlog) == [store.day(-1)])
        #expect(open.outcome == .backlog)
    }

    /// Skip keeps the choices made and sends the rest to the backlog; done
    /// rows stay done.
    @Test func skipFillsOnlyRowsWithoutAChoice() throws {
        let done = doneBlock(store.todo(), day: 0)
        let tomorrow = store.block(store.todo(), day: 0)
        let rest = store.block(store.todo(), day: 0)
        var review = QuickReview()
        review.setChoice(.tomorrow, for: tomorrow)
        try finish([0], [0: review], filling: .backlog)
        #expect(done.outcome == .done)
        #expect(tomorrow.outcome == .moved)
        #expect(rest.outcome == .backlog)
    }

    // MARK: All to Backlog

    /// All to Backlog chooses Backlog on a day's undecided rows, in the
    /// draft: the choices made stay, nothing is written to a block, and each
    /// row can still change before Next.
    @Test func allToBacklogChoosesBacklogOnTheUndecidedRowsOnly() throws {
        let done = doneBlock(store.todo(), day: -1)
        let unticked = doneBlock(store.todo(), day: -1)
        let tomorrow = store.block(store.todo(), day: -1)
        let dropped = store.block(store.todo(), day: -1)
        let worked = store.block(store.todo(), day: -1)
        let open = store.block(store.todo(), day: -1)
        let moved = store.block(store.todo(), day: -1, outcome: .moved)
        let tonight = store.block(store.todo(), day: 0)
        let yesterday = store.day(-1)
        let choices = EveningChoices()
        choices.update(yesterday, for: unticked) { $0.toggleDone(unticked) }
        choices.update(yesterday, for: tomorrow) { $0.setChoice(.tomorrow, for: tomorrow) }
        choices.update(yesterday, for: dropped) { $0.setChoice(.drop, for: dropped) }
        choices.update(yesterday, for: worked) { $0.toggleWorked(worked) }

        choices.sendAllToBacklog(yesterday, blocks: try review(on: -1))
        let review = choices.review(for: yesterday)
        #expect(review.choice(for: done) == .done)
        #expect(review.choice(for: unticked) == .backlog)
        #expect(review.choice(for: tomorrow) == .tomorrow)
        #expect(review.choice(for: dropped) == .drop)
        #expect(review.choice(for: worked) == .backlog)
        #expect(review.isWorked(worked))
        #expect(review.choice(for: open) == .backlog)
        #expect(review.choice(for: moved) == nil)
        #expect(choices.review(for: today).choice(for: tonight) == nil)
        #expect(open.isOpen)

        choices.update(yesterday, for: open) { $0.setChoice(.tomorrow, for: open) }
        #expect(choices.review(for: yesterday).choice(for: open) == .tomorrow)
    }

    /// A leftover's task is in no list to go back to, so its row has no
    /// Backlog: All to Backlog leaves it to be decided.
    @Test func allToBacklogLeavesALeftoverUndecided() throws {
        let left = leftover(day: -1)
        let open = store.block(store.todo(), day: -1)
        let choices = EveningChoices()
        let rows = try review(on: -1)
        choices.sendAllToBacklog(store.day(-1), blocks: rows)
        let review = choices.review(for: store.day(-1))
        #expect(review.choice(for: left) == nil)
        #expect(review.choice(for: open) == .backlog)
        #expect(review.tally(for: rows).left == 1)
    }

    /// All to Backlog is for a catch-up: a past day with two or more rows to
    /// decide that can go to the backlog, never tonight's review.
    @Test func allToBacklogShowsOnlyOnAPastDayWithTwoRowsToDecide() throws {
        doneBlock(store.todo(), day: -1)
        store.block(store.todo(), day: -1, outcome: .moved)
        _ = leftover(day: -1)
        store.block(store.todo(), day: -1)
        for _ in 0..<3 { store.block(store.todo(), day: 0) }
        let review = QuickReview()
        let days = [store.day(-1), today]
        #expect(!review.offersAllToBacklog(on: store.day(-1), reviewing: days, today: today, blocks: try self.review(on: -1)))
        #expect(!review.offersAllToBacklog(on: today, reviewing: days, today: today, blocks: try self.review(on: 0)))

        store.block(store.todo(), day: -1)
        #expect(review.offersAllToBacklog(on: store.day(-1), reviewing: days, today: today, blocks: try self.review(on: -1)))
        // Tonight's rows, once tonight is past.
        #expect(review.offersAllToBacklog(on: today, reviewing: days, today: store.day(1), blocks: try self.review(on: 0)))
    }

    /// With one day to review, Skip already does it: All to Backlog shows
    /// only when another day is waiting too, tonight or a second missed one.
    @Test func allToBacklogShowsOnlyWhenSeveralDaysWait() throws {
        for _ in 0..<2 { store.block(store.todo(), day: -1) }
        let yesterday = store.day(-1)
        let rows = try review(on: -1)
        func isShown(reviewing days: [CalendarDay]) -> Bool {
            QuickReview().offersAllToBacklog(on: yesterday, reviewing: days, today: today, blocks: rows)
        }
        #expect(!isShown(reviewing: [yesterday]))
        #expect(isShown(reviewing: [yesterday, today]))
        #expect(isShown(reviewing: [store.day(-2), yesterday]))
    }

    /// Once shown it stays while the rows are decided, so nothing jumps.
    @Test func allToBacklogStaysOnceItsRowsAreDecided() throws {
        let first = store.block(store.todo(), day: -1)
        let second = store.block(store.todo(), day: -1)
        let rows = try review(on: -1)
        var review = QuickReview()
        func isShown() -> Bool {
            review.offersAllToBacklog(on: store.day(-1), reviewing: [store.day(-1), today], today: today, blocks: rows)
        }
        #expect(isShown())
        review.setChoice(.tomorrow, for: first)
        #expect(isShown())
        review.toggleDone(second)
        #expect(isShown())
        #expect(review.undecidedForBacklog(in: rows).isEmpty)
        review.setChoice(nil, for: first)
        #expect(isShown())
        #expect(review.undecidedForBacklog(in: rows).map(\.id) == [first.id])
    }

    /// What Skip can't do: a past day goes to the backlog while tonight still
    /// waits for its choices. The past day ends up as Skip would leave it.
    @Test func allToBacklogClearsAPastDayAndKeepsTonightWaiting() throws {
        let past = [store.block(store.todo(), day: -1), store.block(store.todo(), day: -1)]
        let tonight = store.block(store.todo(), day: 0)
        let choices = EveningChoices()
        choices.sendAllToBacklog(store.day(-1), blocks: try review(on: -1))
        #expect(try finish([-1, 0], [-1: choices.review(for: store.day(-1))]) == [store.day(-1)])
        #expect(past.allSatisfy { $0.outcome == .backlog })
        #expect(tonight.isOpen)
    }

    // MARK: Worked on It

    /// Worked on It on a row sent to Tomorrow keeps the planned length as
    /// the moved block's effort.
    @Test func workedOnItKeepsThePlannedLengthOnAMovedBlock() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0, plannedMinutes: 60)
        var review = QuickReview()
        review.toggleWorked(block)
        review.setChoice(.tomorrow, for: block)
        try finish([0], [0: review])
        #expect(block.outcome == .moved && block.actualMinutes == 60)
        #expect(todo.preferredDay == store.day(1))
    }

    /// Backlog, chosen or filled in by Skip, keeps the effort too; without
    /// the mark nothing is kept, as before.
    @Test func workedOnItKeepsThePlannedLengthOnABacklogBlock() throws {
        let chosen = store.block(store.todo(), day: 0, plannedMinutes: 60)
        let skipped = store.block(store.todo(), day: 0, plannedMinutes: 60)
        let unmarked = store.block(store.todo(), day: 0, plannedMinutes: 60)
        var review = QuickReview()
        review.toggleWorked(chosen)
        review.setChoice(.backlog, for: chosen)
        review.toggleWorked(skipped)
        review.setChoice(.tomorrow, for: unmarked)
        try finish([0], [0: review], filling: .backlog)
        #expect(chosen.outcome == .backlog && chosen.actualMinutes == 60)
        #expect(skipped.outcome == .backlog && skipped.actualMinutes == 60)
        #expect(unmarked.outcome == .moved && unmarked.actualMinutes == nil)
    }

    /// A planned length beyond the range is kept clamped, as a done time is.
    @Test func workedOnItClampsThePlannedLength() throws {
        let block = store.block(store.todo(), day: 0, plannedMinutes: 2000)
        var review = QuickReview()
        review.toggleWorked(block)
        review.setChoice(.backlog, for: block)
        try finish([0], [0: review])
        #expect(block.actualMinutes == ReviewChoice.actualMinutesRange.upperBound)
    }

    /// Drop erases the mark, so Don't Drop leaves the row unmarked, and a
    /// dropped task keeps no effort.
    @Test func dropErasesWorkedOnIt() throws {
        let block = store.block(store.todo(), day: 0, plannedMinutes: 60)
        let dropped = store.block(store.todo(), day: 0, plannedMinutes: 60)
        var review = QuickReview()
        review.toggleWorked(block)
        #expect(review.isWorked(block))
        review.setChoice(.drop, for: block)
        #expect(!review.isWorked(block))
        review.setChoice(nil, for: block)
        #expect(!review.isWorked(block))

        review.toggleWorked(dropped)
        review.setChoice(.drop, for: dropped)
        review.setChoice(.backlog, for: block)
        try finish([0], [0: review])
        #expect(dropped.outcome == .dropped && dropped.actualMinutes == nil)
        #expect(block.outcome == .backlog && block.actualMinutes == nil)
    }

    @Test func equalitySeesWorkedOnIt() {
        let block = store.block(store.todo(), day: 0)
        var review = QuickReview()
        review.toggleWorked(block)
        #expect(review != QuickReview())
        review.toggleWorked(block)
        #expect(review == QuickReview())
    }

    /// A tick and an untick on the Timeline end the mark, as they end a
    /// choice.
    @Test func aTickElsewhereEndsWorkedOnIt() async throws {
        let block = store.block(store.todo(), day: 0)
        let choices = EveningChoices()
        choices.update(today, for: block) { $0.toggleWorked(block) }
        #expect(choices.review(for: today).isWorked(block))
        block.markDone(at: store.now)
        await settle()
        block.reopen()
        await settle()
        #expect(!choices.review(for: today).isWorked(block))
    }

    /// The morning after a missed evening: yesterday's Tomorrow marks today.
    @Test func morningReviewMarksToday() throws {
        let todo = store.todo()
        let block = store.block(todo, day: -1)
        var review = QuickReview()
        review.setChoice(.tomorrow, for: block)
        try finish([-1], [-1: review], target: 0)
        #expect(todo.preferredDay == today)
        #expect(todo.activePreferredDay(today: today) == today)
    }

    // MARK: Leftover rows

    /// An open block of a task completed two days ago: a leftover.
    func leftover(
        _ title: String = "Leftover", day offset: Int = 0, startMinute: Int? = 9 * 60, minutes: Int = 30
    ) -> Block {
        let todo = store.todo(title)
        doneBlock(todo, day: -2)
        let block = store.block(todo, day: offset, startMinute: startMinute, plannedMinutes: minutes)
        #expect(block.isLeftover)
        return block
    }

    func finish(day offset: Int, _ draft: ReviewDraft) throws {
        try DayReview.finish(
            day: store.day(offset), blocks: try store.fetch(), draft: draft, targetDay: store.day(1),
            now: store.now, in: store.context
        )
    }

    /// "· Task done" shows on an open leftover row whatever its choice, until
    /// it's ticked here, when it reads as an ordinary done row.
    @Test func theLeftoverMarkerShowsUntilTheRowIsTicked() throws {
        let block = leftover()
        var review = QuickReview()
        #expect(review.showsLeftoverMarker(for: block))
        review.setChoice(.tomorrow, for: block)
        #expect(review.showsLeftoverMarker(for: block))
        review.setChoice(.drop, for: block)
        #expect(review.showsLeftoverMarker(for: block))
        review.toggleDone(block)
        #expect(!review.showsLeftoverMarker(for: block))
        review.toggleDone(block)
        #expect(review.showsLeftoverMarker(for: block))

        let closed = leftover()
        closed.outcome = .dropped
        #expect(!review.showsLeftoverMarker(for: closed))
        #expect(!review.showsLeftoverMarker(for: store.block(store.todo(), day: 0)))
    }

    @Test func aLeftoverRowOffersDropInsteadOfBacklog() {
        #expect(QuickReview.outcomes(leftover: false) == [.tomorrow, .backlog])
        #expect(QuickReview.outcomes(leftover: true) == [.tomorrow, .drop])
    }

    /// Drop on a leftover ends only that session, as Remove does on Plan
    /// (review-lifecycle D2): the task stays done and keeps its other blocks.
    @Test func dropOnALeftoverEndsOnlyThatSession() throws {
        let block = leftover()
        block.actualMinutes = 15
        let todo = try #require(block.todo)
        let completed = todo.completedAt
        let later = store.block(todo, day: 1)
        var review = QuickReview()
        review.setChoice(.drop, for: block)
        try finish([0], [0: review])

        #expect(block.outcome == .dropped && block.actualMinutes == nil)
        #expect(block.isDroppedLeftover)
        #expect(todo.completedAt == completed && todo.cancelledAt == nil)
        #expect(try store.fetch(Todo.recentlyCompletedDescriptor(today: today)).contains { $0 === todo })
        #expect(later.isOpen)
    }

    /// Pinned: Drop on an ordinary row still cancels the task and closes
    /// every open block of it.
    @Test func dropOnAnOrdinaryRowStillCancelsTheTask() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0)
        let later = store.block(todo, day: 1)
        var review = QuickReview()
        review.setChoice(.drop, for: block)
        try finish([0], [0: review])

        #expect(todo.cancelledAt == store.now)
        #expect(block.outcome == .dropped && later.outcome == .dropped)
    }

    /// Skip fills `.backlog`, which Finish applies to a leftover as the
    /// session drop, without the effort Worked on It would keep.
    @Test func skipDropsALeftoverAndSendsAnOrdinaryRowToTheBacklog() throws {
        let block = leftover(minutes: 60)
        let todo = try #require(block.todo)
        let ordinary = store.block(store.todo("Ordinary"), day: 0)
        var review = QuickReview()
        review.toggleWorked(block)
        try finish([0], [0: review], filling: .backlog)

        #expect(block.outcome == .dropped && block.actualMinutes == nil)
        #expect(todo.completedAt != nil && todo.cancelledAt == nil)
        #expect(ordinary.outcome == .backlog)
        #expect(try backlog().map(\.title) == ["Ordinary"])
        let blocks: [Block] = try store.fetch()
        #expect(!blocks.contains { $0.outcome == .backlog && $0.todo?.completedAt != nil })
    }

    /// Finish owns the rule: a Backlog that reaches a leftover, from any
    /// path, ends only the session and keeps no effort.
    @Test func finishAppliesBacklogOnALeftoverAsTheSessionDrop() throws {
        let block = leftover()
        let todo = try #require(block.todo)
        var draft = ReviewDraft()
        draft.setChoice(.backlog, for: block)
        draft.setWorked(30, for: block)
        try finish(day: 0, draft)

        #expect(block.outcome == .dropped && block.actualMinutes == nil)
        #expect(todo.completedAt != nil && todo.cancelledAt == nil)
    }

    /// A choice is tied to the row's leftover state: a Backlog chosen on an
    /// ordinary row asks again once another block completes the task.
    @Test func aBacklogChoiceAsksAgainOnceTheTaskIsCompletedElsewhere() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 0, startMinute: 9 * 60)
        let other = store.block(todo, day: 0, startMinute: 14 * 60)
        var review = QuickReview()
        review.setChoice(.backlog, for: block)
        other.markDone(at: store.now)

        #expect(block.isLeftover)
        #expect(review.choice(for: block) == nil)
        let rows = try self.review(on: 0)
        #expect(!review.draft(for: rows).isComplete(for: rows))
    }

    /// The reverse: a Drop on a leftover would cancel the task once it
    /// reopens, so it asks again.
    @Test func aDropOnALeftoverAsksAgainOnceTheTaskReopens() throws {
        let block = leftover()
        var review = QuickReview()
        review.setChoice(.drop, for: block)
        block.todo?.blocks?.first { $0.outcome == .done }?.reopen()

        #expect(!block.isLeftover)
        #expect(review.choice(for: block) == nil)
    }

    // Value (Worked on It assertions, added by the /gstack-ship coverage audit): protects=Worked on It on a leftover's Tomorrow keeps the planned length on the moved block, and the planned copy starts without effort; fails_when=the leftover's no-effort skip (Drop/Backlog `continue`) widens to Tomorrow, or the carried copy inherits the effort; why_new=Worked on It tests cover ordinary Tomorrow rows only, which take the preferredDay branch, not the leftover's carry; seam=none; no_claim=the row's "· Worked on it" text (view only; in-memory store)
    /// Tomorrow on a leftover plans the session on the target day as a block
    /// with its start and length, rather than marking a completed task for it.
    /// Worked on It keeps the planned length on the moved block, as on an
    /// ordinary row.
    @Test func tomorrowOnALeftoverPlansABlockOnTheTarget() throws {
        let block = leftover(startMinute: 10 * 60, minutes: 45)
        let todo = try #require(block.todo)
        var review = QuickReview()
        review.toggleWorked(block)
        review.setChoice(.tomorrow, for: block)
        try finish([0], [0: review])

        #expect(block.outcome == .moved && block.movedTo == store.day(1))
        #expect(block.actualMinutes == 45)
        let planned = (todo.blocks ?? []).filter { $0.isOpen && $0.day == store.day(1) }
        #expect(planned.count == 1)
        #expect(planned.first?.startMinute == 10 * 60 && planned.first?.plannedMinutes == 45)
        #expect(planned.first?.actualMinutes == nil)
        #expect(planned.first?.isLeftover == true)
        #expect(todo.preferredDay == nil && todo.completedAt != nil)
    }

    /// Done on a leftover ticks it; the task keeps its earlier completion.
    @Test func doneOnALeftoverKeepsTheTasksEarlierCompletion() throws {
        let block = leftover()
        let todo = try #require(block.todo)
        let completed = todo.completedAt
        var review = QuickReview()
        review.toggleDone(block)
        try finish([0], [0: review])

        #expect(block.outcome == .done)
        #expect(todo.completedAt == completed)
    }

    /// One Finish over two days applies both rows as they were shown:
    /// yesterday's Backlog reopens the task, and today's Drop still ends only
    /// the session rather than cancelling it or going stale.
    @Test func backlogYesterdayAndDropOnTodaysLeftoverFinishBothDays() throws {
        let todo = store.todo("X")
        let yesterday = doneBlock(todo, day: -1)
        let block = store.block(todo, day: 0)
        #expect(block.isLeftover)
        var older = QuickReview()
        older.toggleDone(yesterday)
        older.setChoice(.backlog, for: yesterday)
        var current = QuickReview()
        current.setChoice(.drop, for: block)
        let finished = try finish([-1, 0], [-1: older, 0: current])

        #expect(finished == [store.day(-1), today])
        #expect(yesterday.outcome == .backlog && block.outcome == .dropped)
        #expect(todo.completedAt == nil && todo.cancelledAt == nil)
        #expect(try backlog().contains { $0 === todo })
    }

    /// The same on one day: leftover state is read before the Backlog row
    /// reopens the task.
    @Test func backlogOnTheDoneBlockAndDropOnTheLeftoverOfOneDay() throws {
        let todo = store.todo("X")
        let done = doneBlock(todo, day: 0)
        let block = store.block(todo, day: 0, startMinute: 14 * 60)
        #expect(block.isLeftover)
        var draft = ReviewDraft()
        draft.setChoice(.backlog, for: done)
        draft.setChoice(.drop, for: block)
        try finish(day: 0, draft)

        #expect(done.outcome == .backlog && block.outcome == .dropped)
        #expect(todo.completedAt == nil && todo.cancelledAt == nil)
        #expect(try backlog().contains { $0 === todo })
    }

    /// One Finish over two days, where the older day's Done completes the
    /// task: the later day's open block of it is then a leftover, as if the
    /// older day had been reviewed first on its own, so Tomorrow plans the
    /// session on the target day rather than marking a completed task (#159).
    @Test func doneOnAnOlderDayThenTomorrowPlansTheLaterSession() throws {
        let todo = store.todo("X")
        let older = store.block(todo, day: -2)
        let later = store.block(todo, day: -1, startMinute: 15 * 60, plannedMinutes: 45)
        var first = QuickReview()
        first.toggleDone(older)
        var second = QuickReview()
        second.setChoice(.tomorrow, for: later)
        let finished = try finish([-2, -1], [-2: first, -1: second])

        #expect(finished == [store.day(-2), store.day(-1)])
        #expect(older.outcome == .done)
        #expect(todo.completedAt != nil && todo.cancelledAt == nil)
        #expect(later.outcome == .moved && later.movedTo == store.day(1))
        let planned = (todo.blocks ?? []).filter { $0.isOpen && $0.day == store.day(1) }
        #expect(planned.count == 1)
        #expect(planned.first?.id == Block.carryID(from: later.id))
        #expect(planned.first?.startMinute == 15 * 60 && planned.first?.plannedMinutes == 45)
        #expect(todo.preferredDay == nil)
    }

    /// The same, with Drop or Backlog on the later day: it ends only that
    /// session as dropped, keeping no effort, and the task stays done rather
    /// than being cancelled. (Drop erases Worked on It by design, so the
    /// effort check bites for Backlog.)
    @Test(arguments: [QuickReview.Choice.drop, .backlog])
    func doneOnAnOlderDayThenDropOrBacklogEndsOnlyTheLaterSession(_ choice: QuickReview.Choice) throws {
        let todo = store.todo("X")
        let older = store.block(todo, day: -2)
        let later = store.block(todo, day: -1, startMinute: 15 * 60, plannedMinutes: 45)
        var first = QuickReview()
        first.toggleDone(older)
        var second = QuickReview()
        second.toggleWorked(later)
        second.setChoice(choice, for: later)
        let finished = try finish([-2, -1], [-2: first, -1: second])

        #expect(finished == [store.day(-2), store.day(-1)])
        #expect(later.outcome == .dropped && later.actualMinutes == nil)
        #expect(todo.completedAt != nil && todo.cancelledAt == nil)
    }

    // MARK: Failed saves

    /// Finish over the day before `today` on a store whose saves fail,
    /// Tomorrow landing on the day after it.
    func finishFails(_ review: QuickReview, today: CalendarDay, in store: ReadOnlyStore) {
        #expect(throws: (any Error).self) {
            try DayReview.finishQuick(
                days: [today.previous], reviews: [today.previous: review], targetDay: today.next, now: .now,
                in: store.context
            )
        }
    }

    /// The other screens' alert said the app keeps trying, so Finish's own
    /// failure may not drop what they left pending.
    // Value: protects=an edit and a Delete whose save failed on another screen stay pending when Finish fails too; fails_when=finish rolls the shared context back with other screens' changes in it; why_new=no test fails a Finish with another change pending; seam=none; no_claim=a first save that works before Finish's own fails (ReadOnlyStore fails every save)
    @Test func aFailedFinishKeepsAnotherScreensPendingEditAndDelete() throws {
        let today = CalendarDay(.now)
        let store = try ReadOnlyStore {
            for title in ["Reviewed", "Edited", "Deleted"] { $0.insert(Todo(title: title)) }
            let reviewed = try #require(try $0.fetch(FetchDescriptor<Todo>()).first { $0.title == "Reviewed" })
            $0.insert(Block(todo: reviewed, day: today.previous, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let todos = try store.fetch(FetchDescriptor<Todo>())
        let edited = try #require(todos.first { $0.title == "Edited" })
        let deleted = try #require(todos.first { $0.title == "Deleted" })
        let block = try #require(try store.fetch(FetchDescriptor<Block>()).first)
        edited.notes = "Pending"
        #expect(throws: BacklogUndo.SaveFailed.self) {
            try deleted.deleteUndoably(today: today, now: .now, in: store.context)
        }
        var review = QuickReview()
        review.setChoice(.backlog, for: block)

        finishFails(review, today: today, in: store)

        #expect(edited.notes == "Pending")
        #expect(deleted.isDeleted)
        #expect(store.context.hasChanges)
        #expect(block.isOpen)
        #expect(store.context.insertedModelsArray.isEmpty)
    }

    /// Saving works again by the time Finish starts, then its own save fails.
    /// What another screen left pending is saved by then, so only the review
    /// is taken back, and Next again saves it once.
    // Value: protects=another screen's change saved at Finish's start survives Finish's own failed save, and Next again saves the review once with one carried block; fails_when=the rollback undoes or is skipped after that first save, or the retry adds a second block or review; why_new=ReadOnlyStore fails every save, so no test gets past a working first save or retries with one; seam=none; no_claim=real disk-full or CloudKit errors (a SQLite trigger stands in), or PlanView's alert
    @Test func aPendingChangeSavedFirstSurvivesFinishsOwnFailure() throws {
        let today = CalendarDay(.now)
        let yesterday = today.previous
        let store = try ReviewRefusingStore {
            $0.insert(Todo(title: "Edited"))
            let todo = Todo(title: "Leftover")
            $0.insert(todo)
            let earlier = Block(todo: todo, day: yesterday.previous, startMinute: 600, plannedMinutes: 30)
            $0.insert(earlier)
            earlier.markDone(at: yesterday.previous.start().addingTimeInterval(11 * 3600))
            $0.insert(Block(todo: todo, day: yesterday, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let edited = try #require(try store.context.fetch(FetchDescriptor<Todo>()).first { $0.title == "Edited" })
        let leftover = try #require(try store.context.fetch(FetchDescriptor(predicate: Block.onDay(yesterday))).first)
        #expect(leftover.isLeftover)
        var review = QuickReview()
        review.setChoice(.tomorrow, for: leftover)
        func finish() throws {
            try DayReview.finishQuick(
                days: [yesterday], reviews: [yesterday: review], targetDay: today.next, now: .now, in: store.context
            )
        }
        /// What's in the store, not in `store.context`.
        func stored() throws -> (notes: String?, blocks: Int, reviews: Int) {
            let fresh = ModelContext(store.container)
            return (
                try fresh.fetch(FetchDescriptor<Todo>()).first { $0.title == "Edited" }?.notes,
                try fresh.fetchCount(FetchDescriptor<Block>()), try fresh.fetchCount(FetchDescriptor<DayReview>())
            )
        }

        edited.notes = "Pending"
        #expect(store.context.hasChanges)
        #expect(throws: (any Error).self) { try finish() }

        #expect(edited.notes == "Pending")
        #expect(try stored() == ("Pending", 2, 0))
        #expect(leftover.isOpen && leftover.movedTo == nil)
        #expect(leftover.todo?.blocks?.count == 2)
        #expect(!store.context.hasChanges)

        // The same Finish works once the trigger is gone, so that is what failed it.
        try store.acceptReviews()
        try finish()

        #expect(try stored() == ("Pending", 3, 1))
        #expect(leftover.outcome == .moved && leftover.movedTo == today.next)
    }

    /// Backlog on a done row opens the task again, which moves it off its
    /// closed goal (`Todo.leaveClosedGoal`). A failed Finish puts it back, and
    /// leaves nothing pending: the next Finish saves what is, before its own
    /// changes.
    // Value: protects=a failed Finish leaves a reopened task on its closed goal, in memory and for the next save; fails_when=finish relies on rollback() to put the goal back, or puts it back after the rollback; why_new=no test fails a Finish that changes a relationship; seam=none; no_claim=what the app's @Query shows
    @Test func aFailedFinishLeavesAReopenedTaskOnItsGoal() throws {
        let today = CalendarDay(.now)
        let store = try ReadOnlyStore {
            let month = Goal(title: "Month", horizon: .month, periodStart: today)
            let week = Goal(title: "Week", horizon: .week, periodStart: today)
            $0.insert(month)
            $0.insert(week)
            week.parent = month
            week.outcome = .achieved
            let todo = Todo(title: "Task")
            $0.insert(todo)
            todo.goal = week
            let block = Block(todo: todo, day: today.previous, startMinute: 600, plannedMinutes: 30)
            $0.insert(block)
            block.markDone(at: today.previous.start().addingTimeInterval(11 * 3600))
        }
        defer { store.remove() }
        let todo = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        let block = try #require(todo.blocks?.first)
        let goals = try store.fetch(FetchDescriptor<Goal>())
        let month = try #require(goals.first { $0.title == "Month" })
        let week = try #require(goals.first { $0.title == "Week" })
        var review = QuickReview()
        review.toggleDone(block)
        review.setChoice(.backlog, for: block)

        // Else the save of what's pending fails first, and nothing is rolled back.
        #expect(!store.context.hasChanges)
        finishFails(review, today: today, in: store)

        #expect(todo.goal === week)
        #expect(week.todos?.map(\.title) == ["Task"])
        #expect(month.todos?.isEmpty == true)
        #expect(todo.completedAt != nil && block.outcome == .done)
        #expect(!store.context.hasChanges)
    }

    /// One row of each other kind Finish writes: a tick, a mark for a day, a
    /// cancelled task and, for a leftover's Tomorrow, a new block. Left in
    /// memory, that block would make the next Finish see the session as
    /// planned already (`isPlannedOnTarget`) and add none.
    // Value: protects=a failed Finish takes back its tick, day mark, cancel and inserted block, so Try Next again starts clean; fails_when=rollback or refresh leaves one of them in memory or pending; why_new=the failed-Finish tests in ReviewTests cover D16's delete, an untick and a moved block only; seam=none; no_claim=a retry that saves (ReadOnlyStore fails every save)
    @Test func aFailedFinishLeavesNoneOfItsOwnChanges() throws {
        let today = CalendarDay(.now)
        let yesterday = today.previous
        let store = try ReadOnlyStore {
            for title in ["Done", "Tomorrow", "Drop", "Leftover"] {
                let todo = Todo(title: title)
                $0.insert(todo)
                if title == "Leftover" {
                    let earlier = Block(todo: todo, day: yesterday.previous, startMinute: 600, plannedMinutes: 30)
                    $0.insert(earlier)
                    earlier.markDone(at: yesterday.previous.start().addingTimeInterval(11 * 3600))
                }
                $0.insert(Block(todo: todo, day: yesterday, startMinute: 600, plannedMinutes: 30))
            }
        }
        defer { store.remove() }
        let rows = try store.fetch(FetchDescriptor(predicate: Block.onDay(yesterday)))
        func row(_ title: String) throws -> Block { try #require(rows.first { $0.todo?.title == title }) }
        let done = try row("Done"), tomorrow = try row("Tomorrow"), drop = try row("Drop"), leftover = try row("Leftover")
        #expect(leftover.isLeftover)
        var review = QuickReview()
        review.toggleDone(done)
        review.setChoice(.tomorrow, for: tomorrow)
        review.setChoice(.drop, for: drop)
        review.setChoice(.tomorrow, for: leftover)

        // Else the save of what's pending fails first, and nothing is rolled back.
        #expect(!store.context.hasChanges)
        finishFails(review, today: today, in: store)

        #expect(rows.allSatisfy { $0.isOpen && $0.movedTo == nil && $0.actualMinutes == nil })
        #expect(done.todo?.completedAt == nil)
        #expect(tomorrow.todo?.preferredDay == nil)
        #expect(drop.todo?.cancelledAt == nil)
        #expect(leftover.todo?.blocks?.count == 2)
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 5)
        #expect(try store.fetch(FetchDescriptor<DayReview>()).isEmpty)
        #expect(!store.context.hasChanges)
    }

    // MARK: Words

    func words(review: [Int], plan: Int) -> EveningWords {
        EveningWords(reviewDays: review.map(store.day), planDay: store.day(plan), today: today)
    }

    @Test func headlineNamesTheDays() {
        #expect(words(review: [0], plan: 1).headline == "Let's review today and plan tomorrow.")
        #expect(words(review: [-1], plan: 0).headline == "Let's review yesterday and plan today.")
        #expect(words(review: [-1, 0], plan: 1).headline == "Let's review yesterday and today and plan tomorrow.")
        #expect(words(review: [-3, -1, 0], plan: 1).headline == "Let's review 3 days and plan tomorrow.")
        #expect(words(review: [], plan: 1).headline == "Let's plan tomorrow.")
        let weekday = store.day(-2).formatted(.dateTime.weekday(.wide))
        #expect(words(review: [-2], plan: 0).reviewPhrase == weekday)
    }

    func weeklyWords(review: [Int], plan: Int) -> EveningWords {
        EveningWords(
            reviewDays: review.map(store.day), planDay: store.day(plan), today: today, setsWeekGoals: true
        )
    }

    /// The planning day's headline, with and without a review.
    @Test func headlineNamesTheWeeksGoalsWhenTheWeeklySessionIsDue() {
        #expect(weeklyWords(review: [0], plan: 1).headline
            == "Let's review today, set the week's goals and plan tomorrow.")
        #expect(weeklyWords(review: [-1], plan: 0).headline
            == "Let's review yesterday, set the week's goals and plan today.")
        #expect(weeklyWords(review: [], plan: 1).headline == "Let's set the week's goals and plan tomorrow.")
    }

    /// A month's first planned week names both.
    @Test func headlineNamesTheMonthsGoalsAtAMonthsFirstWeek() {
        var words = weeklyWords(review: [0], plan: 1)
        words.setsMonthGoals = true
        #expect(words.headline == "Let's review today, set the month's and week's goals and plan tomorrow.")
        #expect(words.introDetail(waiting: 1) == "1 task to review, then the month's and week's goals and tomorrow's plan.")
        #expect(words.cue == "Review today, set the month's and week's goals, then plan tomorrow")
        // Without the weekly session there's no month either.
        var off = self.words(review: [0], plan: 1)
        off.setsMonthGoals = true
        #expect(off.headline == "Let's review today and plan tomorrow.")
    }

    @Test func introDetailCountsTheTasksAndSaysWhatFollows() {
        #expect(words(review: [0], plan: 1).introDetail(waiting: 3) == "3 tasks to review, then tomorrow's plan.")
        #expect(words(review: [-1], plan: 0).introDetail(waiting: 1) == "1 task to review, then today's plan.")
        #expect(weeklyWords(review: [0], plan: 1).introDetail(waiting: 2)
            == "2 tasks to review, then the week's goals and tomorrow's plan.")
    }

    /// The Timeline's cue: the headline in short.
    @Test func cueSaysTheSameInShort() {
        #expect(words(review: [0], plan: 1).cue == "Review today, then plan tomorrow")
        #expect(words(review: [-1], plan: 1).cue == "Review yesterday, then plan tomorrow")
        #expect(words(review: [-1, 0], plan: 1).cue == "Review 2 days, then plan tomorrow")
        #expect(weeklyWords(review: [0], plan: 1).cue == "Review today, set the week's goals, then plan tomorrow")
        #expect(weeklyWords(review: [], plan: 1).cue == "Set the week's goals, then plan tomorrow")
        #expect(words(review: [], plan: 1).cue == "Plan tomorrow")
    }

    @Test func titlesNameTheDays() {
        #expect(words(review: [0], plan: 1).reviewTitle == "Review Today")
        #expect(words(review: [-1], plan: 0).reviewTitle == "Review Yesterday")
        #expect(words(review: [-1, 0], plan: 1).reviewTitle == "Review 2 Days")
        #expect(words(review: [], plan: 1).planTitle == "Plan Tomorrow")
        #expect(words(review: [], plan: 0).planTitle == "Plan Today")
        #expect(words(review: [], plan: 0).carryTitle == "Today")
    }
}
