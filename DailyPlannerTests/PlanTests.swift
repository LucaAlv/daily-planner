import Foundation
import SwiftData
import Testing

@Suite("Plan")
struct PlanTests {
    let store: Store

    init() throws { store = try Store() }

    var today: CalendarDay { store.day(0) }
    var tomorrow: CalendarDay { store.day(1) }

    func backlog() throws -> [Todo] {
        Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today)
    }

    @discardableResult
    func plan(
        _ todo: Todo, day: CalendarDay? = nil, start: Int = 9 * 60, minutes: Int = 30
    ) throws -> Block? {
        try todo.plan(on: day ?? tomorrow, startMinute: start, minutes: minutes, today: today, in: store.context)
    }

    @discardableResult
    func planAnytime(_ todo: Todo, day: CalendarDay? = nil, minutes: Int = 30) throws -> Block? {
        try todo.plan(on: day ?? tomorrow, startMinute: nil, minutes: minutes, today: today, in: store.context)
    }

    /// Today at `hour:minute`.
    func at(_ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.localGregorian.date(bySettingHour: hour, minute: minute, second: 0, of: today.start())!
    }

    // MARK: isPlannable

    /// The backlog lists exactly the plannable todos, since it filters with
    /// `isPlannable`; the concrete cases pin what that is.
    @Test func isPlannableMatchesBacklogMembership() throws {
        let none = store.todo("None")
        let todayBlock = store.todo("Today")
        store.block(todayBlock, day: 0)
        let tomorrowBlock = store.todo("Tomorrow")
        store.block(tomorrowBlock, day: 1)
        let past = store.todo("Past")
        store.block(past, day: -2)
        let closedBlock = store.todo("Closed block")
        store.block(closedBlock, day: 1, outcome: .moved)
        let completed = store.todo("Completed")
        completed.completedAt = store.now
        let cancelled = store.todo("Cancelled")
        cancelled.cancelledAt = store.now

        #expect(Set(try backlog().map(\.title)) == ["None", "Past", "Closed block"])
        #expect(none.isPlannable(today: today))
        #expect(past.isPlannable(today: today))
        #expect(closedBlock.isPlannable(today: today))
        #expect(!todayBlock.isPlannable(today: today))
        #expect(!tomorrowBlock.isPlannable(today: today))
        #expect(!completed.isPlannable(today: today))
        #expect(!cancelled.isPlannable(today: today))
    }

    // MARK: plan

    @Test func planWithEstimateCreatesOneBlockAndKeepsTheEstimate() throws {
        let todo = store.todo()
        todo.estimateMinutes = 45
        let block = try #require(try plan(todo, start: 10 * 60, minutes: 45))
        #expect(block.day == tomorrow)
        #expect(block.startMinute == 10 * 60)
        #expect(block.plannedMinutes == 45)
        #expect(block.isOpen)
        #expect(todo.estimateMinutes == 45)
        #expect(todo.blocks?.count == 1)
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 1)
        #expect(try backlog().isEmpty)
        #expect(!store.context.hasChanges)
    }

    @Test func planWithoutEstimateSetsItToTheBlockLength() throws {
        let todo = store.todo()
        let block = try #require(try plan(todo, minutes: 90))
        #expect(block.plannedMinutes == 90)
        #expect(todo.estimateMinutes == 90)
    }

    /// O4: the estimate changed while the prompt was open. The block keeps the
    /// length the slot was placed with, and the new estimate is kept.
    @Test func planKeepsAnEstimateThatDiffersFromTheGivenLength() throws {
        let todo = store.todo()
        todo.estimateMinutes = 120
        let block = try #require(try plan(todo, minutes: 30))
        #expect(block.plannedMinutes == 30)
        #expect(todo.estimateMinutes == 120)
    }

    @Test func planAgainReturnsNilAndCreatesNoDuplicate() throws {
        let todo = store.todo()
        try plan(todo)
        #expect(try plan(todo, start: 11 * 60) == nil)
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 1)
    }

    @Test func planAllowsATodoWhoseOnlyOpenBlockIsInThePast() throws {
        let todo = store.todo()
        store.block(todo, day: -2)
        #expect(try plan(todo) != nil)
    }

    /// R9/D16: planned for tomorrow, then the old block's review says Done.
    /// The finished task must not stay drawn or counted on tomorrow.
    @Test func planThenDoneInReviewLeavesNothingOnTomorrow() throws {
        let todo = store.todo()
        let old = store.block(todo, day: -1)
        let planned = try #require(try plan(todo))
        #expect(Block.committed(on: tomorrow, from: try store.fetch()).map(\.id) == [planned.id])

        var draft = ReviewDraft()
        draft.setChoice(.done(actualMinutes: 30), for: old)
        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(), draft: draft, targetDay: tomorrow,
            now: store.now, in: store.context
        )
        #expect(todo.completedAt == store.now)
        #expect(!todo.hasOpenBlock(onOrAfter: tomorrow))
        #expect(Block.committed(on: tomorrow, from: try store.fetch()).isEmpty)
    }

    @Test(arguments: [-1, -3])
    func planRejectsAPastDay(offset: Int) throws {
        let todo = store.todo()
        #expect(try plan(todo, day: store.day(offset)) == nil)
        #expect(todo.estimateMinutes == nil)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }

    /// Plan Today: the start isn't checked against now, the caller places it.
    @Test func planOnTodayCreatesABlock() throws {
        let todo = store.todo()
        let block = try #require(try plan(todo, day: today, start: 8 * 60))
        #expect(block.day == today)
        #expect(block.startMinute == 8 * 60)
        #expect(!todo.isPlannable(today: today))
    }

    /// Start below midnight, a block past midnight (00:30, the night after),
    /// one ending past the day after (`TimelineHours.latestMinute`), and the
    /// exact fit. Typed explicitly: the literal times out type-checking.
    @Test(arguments: [(-15, 30, false), (1470, 30, true), (2865, 30, false), (2850, 30, true), (0, 30, true)] as [(Int, Int, Bool)])
    func planRequiresTheBlockToFitTheDay(start: Int, minutes: Int, fits: Bool) throws {
        let todo = store.todo()
        #expect((try plan(todo, start: start, minutes: minutes) != nil) == fits)
        #expect(todo.estimateMinutes == (fits ? minutes : nil))
    }

    @Test(arguments: [0, -15])
    func planRejectsANonPositiveLength(minutes: Int) throws {
        let todo = store.todo()
        #expect(try plan(todo, minutes: minutes) == nil)
        #expect(todo.estimateMinutes == nil)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }

    /// A corrupt synced estimate must be refused, not trap on overflow.
    @Test func planRejectsAHugeLengthWithoutTrapping() throws {
        let todo = store.todo()
        #expect(try plan(todo, minutes: .max) == nil)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }

    /// An open block today holds the todo, as it does for the backlog.
    @Test func planReturnsNilWhenTheTodoHasAnOpenBlockToday() throws {
        let todo = store.todo()
        store.block(todo, day: 0)
        #expect(try plan(todo) == nil)
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 1)
        #expect(todo.estimateMinutes == nil)
    }

    @Test func planRejectsAClosedTodo() throws {
        let completed = store.todo()
        completed.completedAt = store.now
        let cancelled = store.todo()
        cancelled.cancelledAt = store.now
        #expect(try plan(completed) == nil)
        #expect(try plan(cancelled) == nil)
    }

    // MARK: plan, anytime

    @Test func planAnytimeCreatesAnOpenAnytimeBlockOnTodayAndTomorrow() throws {
        for day in [today, tomorrow] {
            let todo = store.todo()
            let block = try #require(try planAnytime(todo, day: day, minutes: 45))
            #expect(block.isAnytime && block.isOpen)
            #expect(block.day == day)
            #expect(block.plannedMinutes == 45)
            #expect(todo.estimateMinutes == 45)
            #expect(!todo.isPlannable(today: today))
        }
        #expect(try backlog().isEmpty)
    }

    @Test func planAnytimeKeepsAnExistingEstimate() throws {
        let todo = store.todo()
        todo.estimateMinutes = 20
        #expect(try planAnytime(todo, minutes: 45) != nil)
        #expect(todo.estimateMinutes == 20)
    }

    /// An anytime block has no start to fit, but still at most a day.
    @Test(arguments: [(0, false), (-15, false), (1440, true), (1441, false), (Int.max, false)] as [(Int, Bool)])
    func planAnytimeRequiresALengthWithinADay(minutes: Int, plans: Bool) throws {
        let todo = store.todo()
        #expect((try planAnytime(todo, minutes: minutes) != nil) == plans)
        #expect(todo.estimateMinutes == (plans ? minutes : nil))
    }

    @Test func anOpenAnytimeBlockTodayHoldsTheTodo() throws {
        let todo = store.todo()
        _ = try #require(try planAnytime(todo, day: today))
        #expect(!todo.isPlannable(today: today))
        #expect(try plan(todo, day: today) == nil)
        #expect(try planAnytime(todo, day: today) == nil)
        #expect(try planAnytime(todo) == nil)
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 1)
    }

    @Test func planAnytimeRejectsAPastDay() throws {
        let todo = store.todo()
        #expect(try planAnytime(todo, day: store.day(-1)) == nil)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }

    // MARK: Failed saves

    /// The todo has to stay in the backlog and keep no estimate after a failed
    /// save, or it would vanish from the only place it can be planned from.
    @Test func failedPlanLeavesTheTodoInTheBacklogWithoutAnEstimate() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Seed", backlogSortIndex: 0)) }
        defer { store.remove() }
        let today = CalendarDay(.now)
        let tomorrow = today.next
        let todo = try #require(try store.fetch(Todo.openDescriptor).first)

        #expect(throws: (any Error).self) {
            try todo.plan(on: tomorrow, startMinute: 9 * 60, minutes: 30, today: today, in: store.context)
        }
        #expect(todo.estimateMinutes == nil)
        #expect((todo.blocks ?? []).isEmpty)
        #expect(todo.isPlannable(today: today))
        #expect(Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today).count == 1)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }

    @Test func failedAnytimePlanLeavesTheTodoInTheBacklog() throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Seed", backlogSortIndex: 0)) }
        defer { store.remove() }
        let today = CalendarDay(.now)
        let tomorrow = today.next
        let todo = try #require(try store.fetch(Todo.openDescriptor).first)
        #expect(throws: (any Error).self) {
            try todo.plan(on: tomorrow, startMinute: nil, minutes: 30, today: today, in: store.context)
        }
        #expect(todo.estimateMinutes == nil)
        #expect((todo.blocks ?? []).isEmpty)
        #expect(todo.isPlannable(today: today))
        #expect(Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today).count == 1)
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
    }

    @Test func failedPlanRestoresAnExistingEstimate() throws {
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Seed", backlogSortIndex: 0)
            todo.estimateMinutes = 20
            $0.insert(todo)
        }
        defer { store.remove() }
        let today = CalendarDay(.now)
        let tomorrow = today.next
        let todo = try #require(try store.fetch(Todo.openDescriptor).first)
        #expect(throws: (any Error).self) {
            try todo.plan(on: tomorrow, startMinute: 600, minutes: 45, today: today, in: store.context)
        }
        #expect(todo.estimateMinutes == 20)
    }

    /// A failed `plan` undoes only its own changes. Another todo's unsaved
    /// tick, pending in the shared context, survives; `rollback()` would lose
    /// it. The other todo is ticked because ticking the planned one would
    /// complete it, and `plan` would return nil without saving.
    @Test func failedPlanKeepsAnotherTodosPendingTick() throws {
        let today = CalendarDay(.now)
        let tomorrow = today.next
        let store = try ReadOnlyStore {
            $0.insert(Todo(title: "Plan me", backlogSortIndex: 0))
            let other = Todo(title: "Ticked", backlogSortIndex: 1)
            $0.insert(other)
            $0.insert(Block(todo: other, day: today, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let otherBlock = try #require(try store.fetch(FetchDescriptor<Block>()).first)
        otherBlock.markDone(at: .now)
        let todo = try #require(try store.fetch(Todo.openDescriptor).first { $0.title == "Plan me" })

        #expect(throws: (any Error).self) {
            try todo.plan(on: tomorrow, startMinute: 9 * 60, minutes: 30, today: today, in: store.context)
        }
        #expect(otherBlock.outcome == .done)
        #expect(otherBlock.todo?.completedAt != nil)
    }

    /// A failed save leaves the removal pending, as Today and Backlog leave
    /// theirs: the todo is back in the backlog, and another todo's unsaved
    /// tick survives because nothing is rolled back.
    @Test func failedRemoveLeavesTheRemovalPendingAndOtherEditsAlone() throws {
        let today = CalendarDay(.now)
        let tomorrow = today.next
        let store = try ReadOnlyStore {
            let planned = Todo(title: "Planned", backlogSortIndex: 0)
            $0.insert(planned)
            $0.insert(Block(todo: planned, day: tomorrow, startMinute: 600, plannedMinutes: 30))
            let other = Todo(title: "Ticked", backlogSortIndex: 1)
            $0.insert(other)
            $0.insert(Block(todo: other, day: today, startMinute: 600, plannedMinutes: 30))
        }
        defer { store.remove() }
        let blocks = try store.fetch(FetchDescriptor<Block>())
        let block = try #require(blocks.first { $0.todo?.title == "Planned" })
        let otherBlock = try #require(blocks.first { $0.todo?.title == "Ticked" })
        otherBlock.markDone(at: .now)
        let todo = try #require(block.todo)

        #expect(throws: (any Error).self) { try block.removeFromPlan(today: today, now: .now, in: store.context) }
        store.context.processPendingChanges()
        #expect(todo.isPlannable(today: today))
        #expect(Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today).map(\.id) == [todo.id])
        #expect(otherBlock.outcome == .done)
    }

    // MARK: committed

    @Test func committedIncludesTimedAndAnytimeOpenAndDoneBlocks() throws {
        store.block(store.todo("Timed"), day: 1, startMinute: 600)
        store.block(store.todo("Anytime"), day: 1, startMinute: nil)
        store.block(store.todo("Done"), day: 1, startMinute: 700, outcome: .done)
        let titles = Block.committed(on: tomorrow, from: try store.fetch()).compactMap(\.todo?.title)
        #expect(Set(titles) == ["Timed", "Anytime", "Done"])
        #expect(titles.count == 3)
    }

    @Test(arguments: [Block.Outcome.moved, .backlog, .dropped])
    func committedExcludesReviewedOutcomes(outcome: Block.Outcome) throws {
        store.block(store.todo(), day: 1, outcome: outcome)
        #expect(Block.committed(on: tomorrow, from: try store.fetch()).isEmpty)
    }

    /// Review's Tomorrow plans a task done once that needs more work; that
    /// open block on a completed todo is committed work.
    @Test func committedKeepsATomorrowBlockOfACompletedTodo() throws {
        let todo = store.todo()
        let done = store.block(todo, day: -2, outcome: .done)
        done.completedAt = store.instant(-2)
        todo.completedAt = store.instant(-2)
        let reviewed = store.block(todo, day: -1)
        var draft = ReviewDraft()
        draft.setChoice(.tomorrow, for: reviewed)
        try DayReview.finish(
            day: store.day(-1), blocks: try store.fetch(), draft: draft, targetDay: tomorrow,
            now: store.now, in: store.context
        )
        #expect(Block.committed(on: tomorrow, from: try store.fetch()).count == 1)
    }

    @Test func committedExcludesOtherDaysUnknownOutcomesAndOrphans() throws {
        store.block(store.todo("Today"), day: 0)
        store.block(store.todo("Day after"), day: 2)
        store.block(store.todo("Future"), day: 1).outcomeRaw = "postponed"
        store.block(store.todo("Orphan"), day: 1).todo = nil
        #expect(Block.committed(on: tomorrow, from: try store.fetch()).isEmpty)
    }

    // MARK: removeFromPlan

    @Test func removeDeletesAnOpenFutureBlockAndTheTodoIsBackInTheBacklog() throws {
        let todo = store.todo()
        let block = try #require(try plan(todo))
        #expect(try backlog().isEmpty)
        #expect(try block.removeFromPlan(today: today, now: .now, in: store.context))
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
        #expect(try backlog().map(\.id) == [todo.id])
        #expect(!store.context.hasChanges)
        // Planned again from scratch, and not refused as a duplicate.
        #expect(try plan(todo) != nil)
    }

    @Test func removeIgnoresPastTodayAndClosedBlocks() throws {
        let todo = store.todo()
        let past = store.block(todo, day: -1)
        let current = store.block(todo, day: 0)
        let done = store.block(todo, day: 1, outcome: .done)
        let moved = store.block(todo, day: 1, outcome: .moved)
        for block in [past, current, done, moved] {
            #expect(try !block.removeFromPlan(today: today, now: store.now, in: store.context))
        }
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 4)
    }

    /// Review-lifecycle D2: a completed task's leftover block goes, and the task
    /// stays completed, so it's in no list rather than back in the backlog.
    @Test func removeLeavesACompletedTaskCompletedAndOutOfTheBacklog() throws {
        let todo = store.todo()
        store.block(todo, day: -1).markDone(at: store.instant(-1))
        let leftover = store.block(todo, day: 1)
        #expect(try leftover.removeFromPlan(today: today, now: store.now, in: store.context))
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 1)
        #expect(todo.completedAt == store.instant(-1))
        #expect(Todo.backlog(from: try store.fetch(), today: today).isEmpty)
    }

    // MARK: Plan today

    /// `store.now` is noon on today.
    @Test func removeOnTodayTakesOnlyABlockThatHasntStarted() throws {
        let later = store.block(store.todo("Later"), day: 0, startMinute: 13 * 60)
        let started = store.block(store.todo("Started"), day: 0, startMinute: 11 * 60 + 59)
        let atNow = store.block(store.todo("At now"), day: 0, startMinute: 12 * 60)
        let missed = store.block(store.todo("Missed"), day: 0, startMinute: 8 * 60)
        let anytime = store.block(store.todo("Anytime"), day: 0, startMinute: nil)
        let doneLater = store.block(store.todo("Done later"), day: 0, startMinute: 15 * 60, outcome: .done)
        let doneAnytime = store.block(store.todo("Done anytime"), day: 0, startMinute: nil, outcome: .done)
        for block in [started, missed, doneLater, doneAnytime] {
            #expect(!block.isRemovableFromPlan(today: today, now: store.now))
            #expect(try !block.removeFromPlan(today: today, now: store.now, in: store.context))
        }
        // Mid-minute: still the same minute, so still not started.
        #expect(atNow.isRemovableFromPlan(today: today, now: store.now.addingTimeInterval(59)))
        for block in [later, atNow, anytime] {
            #expect(block.isRemovableFromPlan(today: today, now: store.now))
            #expect(try block.removeFromPlan(today: today, now: store.now, in: store.context))
        }
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 4)
    }

    /// D5: an anytime block isn't missed until the day ends, so it can be
    /// removed from today at any hour; yesterday's goes to the review.
    @Test func anOpenAnytimeBlockOnTodayIsRemovableAllDay() {
        let anytime = store.block(store.todo(), day: 0, startMinute: nil)
        #expect(anytime.isRemovableFromPlan(today: today, now: at(8)))
        #expect(anytime.isRemovableFromPlan(today: today, now: at(23, 59)))
        let done = store.block(store.todo(), day: 0, startMinute: nil, outcome: .done)
        #expect(!done.isRemovableFromPlan(today: today, now: at(8)))
        let yesterday = store.block(store.todo(), day: -1, startMinute: nil)
        #expect(!yesterday.isRemovableFromPlan(today: today, now: at(8)))
        let tomorrows = store.block(store.todo(), day: 1, startMinute: nil)
        #expect(tomorrows.isRemovableFromPlan(today: today, now: at(8)))
    }

    /// E3: only while now is on today. After midnight, until the clock
    /// refreshes, `today` is still the old day, and after a time-zone change
    /// now can be before it.
    @Test func todaysAnytimeBlockStaysWhenTheClockIsBehind() {
        let anytime = store.block(store.todo(), day: 0, startMinute: nil)
        let calendar = Calendar.localGregorian
        let nextDay = calendar.date(byAdding: .minute, value: 5, to: tomorrow.start(in: calendar))!
        let dayBefore = calendar.date(byAdding: .minute, value: -5, to: today.start(in: calendar))!
        #expect(!anytime.isRemovableFromPlan(today: today, now: nextDay))
        #expect(!anytime.isRemovableFromPlan(today: today, now: dayBefore))
    }

    @Test func removingTodaysAnytimeBlockReturnsTheTodoToTheBacklog() throws {
        let todo = store.todo()
        let anytime = try #require(try planAnytime(todo, day: today))
        #expect(try backlog().isEmpty)
        #expect(try anytime.removeFromPlan(today: today, now: at(23, 59), in: store.context))
        #expect(try store.fetch(FetchDescriptor<Block>()).isEmpty)
        #expect(try backlog().map(\.id) == [todo.id])
    }

    /// Any open block on a later day goes, started or not by the clock.
    @Test func removeOnALaterDayIgnoresTheTime() throws {
        let early = store.block(store.todo(), day: 1, startMinute: 6 * 60)
        let anytime = store.block(store.todo(), day: 1, startMinute: nil)
        #expect(early.isRemovableFromPlan(today: today, now: store.now))
        #expect(anytime.isRemovableFromPlan(today: today, now: store.now))
    }

    func capacity(
        on day: CalendarDay, timeline: TimelineHours = .default, working: WorkingHours = .default,
        busy: [Range<Int>] = []
    ) throws -> DayCapacity {
        Block.capacity(
            on: day, from: try store.fetch(), today: today, now: store.now, timeline: timeline, working: working,
            busy: busy, calendar: .localGregorian
        )
    }

    /// On today (it's 12:00) open blocks count what's left of them inside
    /// the working hours, from now. Done blocks are work already behind.
    @Test func capacityOnTodayCountsWhatsLeftOfOpenBlocks() throws {
        store.block(store.todo("Spans now"), day: 0, startMinute: 11 * 60 + 30, plannedMinutes: 60)
        store.block(store.todo("Ended"), day: 0, startMinute: 9 * 60, plannedMinutes: 60)
        store.block(store.todo("Ends at now"), day: 0, startMinute: 11 * 60, plannedMinutes: 60)
        store.block(store.todo("Later"), day: 0, startMinute: 15 * 60, plannedMinutes: 45)
        store.block(store.todo("Evening"), day: 0, startMinute: 19 * 60, plannedMinutes: 60)
        store.block(store.todo("Anytime"), day: 0, startMinute: nil, plannedMinutes: 20)
        store.block(store.todo("Done"), day: 0, startMinute: 14 * 60, plannedMinutes: 30, outcome: .done)
        store.block(store.todo("Moved"), day: 0, startMinute: 14 * 60, outcome: .moved)
        store.block(store.todo("Backlog"), day: 0, startMinute: 14 * 60, outcome: .backlog)
        store.block(store.todo("Dropped"), day: 0, startMinute: nil, outcome: .dropped)
        store.block(store.todo("Tomorrow"), day: 1, startMinute: 14 * 60)
        let capacity = try capacity(on: today)
        #expect(capacity.plannedMinutes == 30 + 45 + 20)
        #expect(capacity.freeMinutes == 6 * 60)
    }

    /// Another day counts every committed block, done ones too, inside the
    /// working hours, and the whole working day as free.
    @Test func capacityOnAnotherDayCountsEveryCommittedBlock() throws {
        store.block(store.todo("Morning"), day: 1, startMinute: 10 * 60, plannedMinutes: 60)
        store.block(store.todo("Done"), day: 1, startMinute: 14 * 60, plannedMinutes: 30, outcome: .done)
        store.block(store.todo("Across the end"), day: 1, startMinute: 17 * 60 + 30, plannedMinutes: 60)
        store.block(store.todo("Evening"), day: 1, startMinute: 19 * 60, plannedMinutes: 60)
        store.block(store.todo("Anytime"), day: 1, startMinute: nil, plannedMinutes: 20)
        store.block(store.todo("Moved"), day: 1, startMinute: 11 * 60, outcome: .moved)
        store.block(store.todo("Today"), day: 0, startMinute: 15 * 60)
        let capacity = try capacity(on: tomorrow, busy: [12 * 60..<13 * 60])
        #expect(capacity.plannedMinutes == 60 + 30 + 30 + 20)
        #expect(capacity.freeMinutes == 8 * 60)
    }

    /// Only the working hours the timeline shows count.
    @Test func capacityCountsTheWorkingHoursOnTheTimeline() throws {
        store.block(store.todo("Early"), day: 1, startMinute: 9 * 60, plannedMinutes: 60)
        let capacity = try capacity(on: tomorrow, timeline: TimelineHours(start: 10, end: 16))
        #expect(capacity.plannedMinutes == 0)
        #expect(capacity.freeMinutes == 6 * 60)
        #expect(try self.capacity(on: tomorrow, timeline: TimelineHours(start: 19, end: 24)).hours == .hidden)
    }

    /// Past the working hours on today, before the evening start.
    @Test func capacityAfterTheWorkingHoursOnToday() throws {
        store.block(store.todo("Anytime"), day: 0, startMinute: nil, plannedMinutes: 20)
        let capacity = try capacity(on: today, working: WorkingHours(start: 8, end: 12))
        #expect(capacity.hours == .over)
        #expect(capacity.plannedMinutes == 20)
        #expect(!capacity.isOver)
    }

    // MARK: moveAnytime

    /// An open anytime block of 45 minutes on `day`, days from today.
    func anytime(day: Int = 0, _ todo: Todo? = nil) -> Block {
        let block = store.block(todo ?? store.todo(), day: day, startMinute: nil)
        block.plannedMinutes = 45
        return block
    }

    /// Whether the move was refused with the day, start and length kept.
    func refuses(_ block: Block, to target: CalendarDay, start: Int? = nil, today: CalendarDay, now: Date) -> Bool {
        let before = (block.day, block.startMinute, block.plannedMinutes)
        let moved = block.moveAnytime(to: target, startMinute: start, today: today, now: now, calendar: .localGregorian)
        return !moved && before == (block.day, block.startMinute, block.plannedMinutes)
    }

    // Value: protects=an anytime row dropped on another day moves its own block there, timed or still anytime, forward or back, keeping its id and length; fails_when=the move copies the block, resets its length or drops the start; why_new=no drag moved a block to another day (#129); seam=Block; no_claim=where on the grid the drop puts it
    @Test(arguments: [(0, 1, 600), (0, 1, nil), (3, 0, nil), (2, 1, 1470)] as [(Int, Int, Int?)])
    func anAnytimeBlockMovesToAnotherDay(from: Int, to: Int, start: Int?) throws {
        let block = anytime(day: from)
        let id = block.id
        #expect(block.moveAnytime(
            to: store.day(to), startMinute: start, today: today, now: store.now, calendar: .localGregorian
        ))
        #expect(block.day == store.day(to))
        #expect(block.startMinute == start)
        #expect(block.plannedMinutes == 45)
        #expect(block.isOpen)
        #expect(block.id == id)
        #expect(try store.fetch(FetchDescriptor<Block>()).count == 1)
    }

    // Value: protects=a row that was closed, timed or passed since the drag began stays as it is, and no row goes to a day gone by, to its own day, or past the day's latest minute; fails_when=the drop trusts what the drag began with; why_new=the drop decodes later, and another window or device can act meanwhile; seam=Block; no_claim=the target's hover
    @Test func aMoveIsRefusedWhereTheRowCantGo() {
        let now = store.now
        #expect(refuses(anytime(), to: store.day(-1), today: today, now: now))
        #expect(refuses(anytime(), to: today, today: today, now: now))
        #expect(refuses(anytime(day: -1), to: tomorrow, today: today, now: now))
        #expect(refuses(anytime(), to: tomorrow, start: TimelineHours.latestMinute - 30, today: today, now: now))
        #expect(refuses(anytime(), to: tomorrow, start: -15, today: today, now: now))
        let timed = store.block(store.todo(), day: 0, startMinute: 15 * 60)
        #expect(refuses(timed, to: tomorrow, start: 600, today: today, now: now))
        for outcome in [Block.Outcome.done, .moved, .backlog, .dropped] {
            let closed = store.block(store.todo(), day: 0, startMinute: nil, outcome: outcome)
            #expect(refuses(closed, to: tomorrow, today: today, now: now))
        }
    }

    // Value: protects=a task never gets a second open block on one day, which sync repair would delete; a closed one there is no plan; fails_when=only the hover checks, or a closed block counts; why_new=a move can meet a plan already there; seam=Block; no_claim=the merge itself
    @Test func aMoveIsRefusedOntoADayTheTaskIsOpenOn() {
        let todo = store.todo()
        let row = anytime(day: 0, todo)
        let there = store.block(todo, day: 1)
        #expect(refuses(row, to: tomorrow, today: today, now: store.now))
        #expect(refuses(row, to: tomorrow, start: 600, today: today, now: store.now))
        there.outcome = .moved
        #expect(row.moveAnytime(to: tomorrow, startMinute: nil, today: today, now: store.now, calendar: .localGregorian))
    }

    // Value: protects=at 00:30 the evening's row still moves on the Timeline, whose day runs on, but on Plan, which turned at midnight, it goes through the review; so too while Plan's date still lags; fails_when=the move reads one fixed midnight, or the page's stale date; why_new=windows on both pages can take one row; seam=Block; no_claim=how the page finds the later today
    @Test func afterMidnightARowMovesOnlyWhileItsDayIsStillToday() {
        let halfPastMidnight = Calendar.localGregorian.date(byAdding: .minute, value: 30, to: tomorrow.start(in: .localGregorian))!
        // Plan, and a Plan page that lags: its caller passes the clock's day.
        #expect(refuses(anytime(), to: tomorrow, today: tomorrow, now: halfPastMidnight))
        #expect(refuses(anytime(day: 2), to: today, today: tomorrow, now: halfPastMidnight))
        // The Timeline.
        #expect(anytime().moveAnytime(
            to: tomorrow, startMinute: nil, today: today, now: halfPastMidnight, calendar: .localGregorian
        ))
    }

    // Value: protects=a move answers the day the review marked the task for, as planning it does, and a move to an earlier day leaves the mark; fails_when=the mark outlives the move, or any move clears it; why_new=plan() cleared it, moves didn't exist; seam=Block; no_claim=what the mark shows
    @Test(arguments: [(1, true), (2, true), (3, false)])
    func aMoveOnOrAfterThePreferredDayClearsIt(preferred: Int, clears: Bool) {
        let todo = store.todo()
        todo.preferredDay = store.day(preferred)
        let row = anytime(day: 0, todo)
        #expect(row.moveAnytime(
            to: store.day(2), startMinute: nil, today: today, now: store.now, calendar: .localGregorian
        ))
        #expect(todo.preferredDay == (clears ? nil : store.day(preferred)))
    }
}
