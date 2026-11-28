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
