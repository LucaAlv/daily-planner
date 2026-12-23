import Foundation
import SwiftData
import Testing

/// The action layer Siri, Shortcuts and the MCP server share
/// (`PlannerActions`): its write gate, save policy, lookup and orders.
@Suite("Planner actions")
struct PlannerActionsTests {
    /// Stand-in for the system clock, moved by each test.
    final class FakeNow {
        var date: Date
        init(_ date: Date) { self.date = date }
    }

    /// Counts the context's saves.
    final class SaveCounter {
        private(set) var count = 0
        nonisolated(unsafe) private var observer: NSObjectProtocol?

        init(_ context: ModelContext) {
            observer = NotificationCenter.default.addObserver(
                forName: ModelContext.didSave, object: context, queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.count += 1 }
            }
        }

        deinit { observer.map(NotificationCenter.default.removeObserver) }
    }

    /// Stand-in for the calendar: its access, its events, and how often
    /// they were fetched.
    final class FakeCalendar {
        var access: CalendarAccess = .notDetermined
        var events: [CalendarEvent] = []
        private(set) var fetches = 0

        var seam: PlannerCalendar {
            PlannerCalendar(access: { [unowned self] in access }, events: { [unowned self] _, _ in
                fetches += 1
                return events
            })
        }
    }

    /// A 6:00 day, working 9–23, the evening from 18:00.
    static let settings = PlannerSettings(
        timeline: .day(startingAt: 6), working: WorkingHours(start: 9, end: 23), evening: EveningTime(minuteOfDay: 18 * 60)
    )
    static let english = Locale(identifier: "en_GB")

    let store: Store
    let fakeNow: FakeNow
    let clock: DayClock
    let calendar = FakeCalendar()

    init() throws {
        store = try Store()
        fakeNow = FakeNow(store.now)
        clock = DayClock(now: { [fakeNow] in fakeNow.date }, dayStartHour: { 6 }, notificationCenter: NotificationCenter())
    }

    func actions(
        isImportHolding: @escaping () -> Bool = { false },
        sleep: @escaping (Duration) async throws -> Void = { _ in },
        settings: @escaping () -> PlannerSettings = { Self.settings }, sync: PlannerSync = PlannerSync(nil)
    ) -> PlannerActions {
        PlannerActions(
            context: store.context, clock: clock, isImportHolding: isImportHolding, sleep: sleep,
            settings: settings, calendar: calendar.seam, sync: sync
        )
    }

    /// `hour:minute` on the day `offset` days from today.
    func at(_ offset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.localGregorian.date(bySettingHour: hour, minute: minute, second: 0, of: store.instant(offset))!
    }

    /// What Siri says for `plan` on an English device with a Gregorian
    /// calendar, whatever this Mac's settings.
    func spoken(_ plan: DayPlan) -> String {
        String(localized: plan.spokenSummary(locale: Self.english, calendar: .localGregorian))
    }

    // MARK: Add Task

    @Test func addTaskTrimsTheTitleAndSavesItsNotesInTheSameSave() async throws {
        let saves = SaveCounter(store.context)
        let task = try await actions().addTask(
            title: "  Call the bank \n", estimateMinutes: 30, notes: "  Ask about the fee\n"
        )
        #expect(task.title == "Call the bank")
        #expect(task.estimateMinutes == 30)
        #expect(task.notes == "Ask about the fee")
        #expect(task.status == .backlog)
        #expect(saves.count == 1)
        #expect(!store.context.hasChanges)
        let stored = try store.fetch(Todo.openDescriptor)
        #expect(stored.map(\.id) == [task.id])
        #expect(stored.map(\.notes) == ["Ask about the fee"])
    }

    @Test(arguments: ["", "   ", " \t\n "])
    func addTaskRefusesABlankTitleAndAddsNothing(title: String) async throws {
        // Refused before the write gate: Siri asks again at once, not after
        // waiting out a held import.
        var sleeps = 0
        let actions = actions(isImportHolding: { true }, sleep: { _ in sleeps += 1 })
        await #expect(throws: PlannerError.blankTitle) {
            try await actions.addTask(title: title, estimateMinutes: nil, notes: "Notes")
        }
        #expect(sleeps == 0)
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
        #expect(!store.context.hasChanges)
    }

    // MARK: Write gate

    /// A point on both clocks the import watch reads, moved by the fake sleep.
    final class FakeMoment {
        var moment: LaunchImport.Moment
        /// Every sleep so far, in order.
        var slept: [Duration] = []
        init(_ moment: LaunchImport.Moment) { self.moment = moment }

        func advance(by duration: Duration) {
            slept.append(duration)
            let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
            moment = LaunchImport.Moment(
                date: moment.date.addingTimeInterval(seconds), instant: moment.instant + duration
            )
        }

        var totalSlept: Duration { slept.reduce(.zero, +) }
    }

    /// A real watch in a build that syncs, armed at the fake moment's start
    /// and still checking for an account, so it holds.
    func armedWatch(_ fake: FakeMoment) -> LaunchImportWatch {
        let watch = LaunchImportWatch(syncs: true, center: NotificationCenter(), now: { fake.moment })
        watch.arm(at: fake.moment)
        return watch
    }

    @Test func aWriteWaitsWhileTheImportWatchHoldsAndGoesAheadWhenAnImportEnds() async throws {
        let fake = FakeMoment(LaunchImport.Moment(date: store.now, instant: .now))
        let launch = fake.moment
        let watch = armedWatch(fake)
        var titlesWhileWaiting: [[String]] = []
        let actions = actions(isImportHolding: { watch.isHolding }, sleep: { [store] duration in
            titlesWhileWaiting.append(try store.fetch(Todo.openDescriptor).map(\.title))
            fake.advance(by: duration)
            if fake.slept.count == 2 { watch.importEnded(startedAt: launch.date, endedAt: fake.moment.date) }
        })

        _ = try await actions.addTask(title: "Call the bank", estimateMinutes: nil, notes: nil)

        #expect(titlesWhileWaiting == [[], []])
        #expect(try store.fetch(Todo.openDescriptor).map(\.title) == ["Call the bank"])
    }

    @Test func aWriteGoesAheadWhenTheHoldTimesOut() async throws {
        let fake = FakeMoment(LaunchImport.Moment(date: store.now, instant: .now))
        let watch = armedWatch(fake)
        let actions = actions(isImportHolding: { watch.isHolding }, sleep: { fake.advance(by: $0) })

        _ = try await actions.addTask(title: "Call the bank", estimateMinutes: nil, notes: nil)

        #expect(try store.fetch(Todo.openDescriptor).map(\.title) == ["Call the bank"])
        #expect(fake.totalSlept >= LaunchImport.cap)
        #expect(fake.totalSlept <= LaunchImport.cap + .seconds(1))
    }

    /// A hold that never lets go, its cap's own wake missed: the write stops
    /// waiting on its own.
    @Test func aWriteStopsWaitingOnAHoldThatNeverEnds() async throws {
        let fake = FakeMoment(LaunchImport.Moment(date: store.now, instant: .now))
        // Slept but never moved: the hold can't see time pass.
        let actions = actions(isImportHolding: { true }, sleep: { fake.slept.append($0) })

        _ = try await actions.addTask(title: "Call the bank", estimateMinutes: nil, notes: nil)

        #expect(try store.fetch(Todo.openDescriptor).map(\.title) == ["Call the bank"])
        #expect(fake.totalSlept >= LaunchImport.cap)
        #expect(fake.totalSlept <= LaunchImport.cap + .seconds(1))
    }

    /// Siri or a shortcut giving up during the wait writes nothing.
    @Test func aWriteCancelledWhileWaitingWritesNothing() async throws {
        let actions = actions(isImportHolding: { true }, sleep: { _ in throw CancellationError() })

        await #expect(throws: CancellationError.self) {
            try await actions.addTask(title: "Call the bank", estimateMinutes: nil, notes: nil)
        }
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
    }

    // Added by the ship coverage audit (Claude).
    // Value: protects=a request Siri or a shortcut gave up on before the write writes nothing, even with no hold to wait out; fails_when=prepareWrite's final Task.checkCancellation() goes or moves before the wait; why_new=the cancel test above only covers a sleep that throws, which never runs without a hold; seam=none; no_claim=cancellation after Todo.capture has saved
    @Test func aRequestCancelledBeforeItsWriteWritesNothing() async throws {
        let actions = actions()
        // On the main actor, so it can't start before the cancel.
        let request = Task { try await actions.addTask(title: "Call the bank", estimateMinutes: nil, notes: nil) }
        request.cancel()

        await #expect(throws: CancellationError.self) { try await request.value }
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
    }

    // MARK: Get Backlog

    @Test func getBacklogListsMarkedTasksFirstThenBacklogOrderWithoutPlannedOrClosedTasks() throws {
        store.todo("Inbox", sortIndex: 0)
        store.todo("Marked for the day after", sortIndex: 1).preferredDay = store.day(2)
        store.todo("Marked for tomorrow", sortIndex: 2).preferredDay = store.day(1)
        store.block(store.todo("Planned today", sortIndex: 3), day: 0)
        store.todo("Done", sortIndex: 4).completedAt = store.now
        store.todo("Dropped", sortIndex: 5).cancelledAt = store.now
        store.todo("Someday", sortIndex: 6)
        try store.context.save()

        let backlog = try actions().backlog(limit: nil).tasks

        #expect(backlog.map(\.title) == ["Marked for tomorrow", "Marked for the day after", "Inbox", "Someday"])
        #expect(backlog.map(\.markedFor) == [store.day(1), store.day(2), nil, nil])
        #expect(backlog.allSatisfy { $0.status == .backlog })
        #expect(try actions().backlog(limit: 3).tasks.map(\.title) == ["Marked for tomorrow", "Marked for the day after", "Inbox"])
        #expect(try actions().backlog(limit: 0).tasks.isEmpty)
        // Added by the ship coverage audit (Claude).
        // Value: protects=a negative limit (the MCP server passes limits unchecked) gives no tasks and the full count instead of trapping, and a limit past the end gives all; fails_when=the max(0, ...) clamp goes, so prefix(-1) traps; why_new=only nil, 0 and 3 were asserted; seam=none; no_claim=Shortcuts' own 1...1000 range
        let negative = try actions().backlog(limit: -1)
        #expect(negative.tasks.isEmpty)
        #expect(negative.total == 4)
        #expect(try actions().backlog(limit: 100).tasks.count == 4)
    }

    /// No notification when the day turns in the background: the read asks
    /// the clock itself.
    @Test func getBacklogReadsTheDateAfresh() throws {
        store.block(store.todo("Missed"), day: 0)
        try store.context.save()
        #expect(try actions().backlog(limit: nil).tasks.isEmpty)

        fakeNow.date = store.instant(1)

        #expect(try actions().backlog(limit: nil).tasks.map(\.title) == ["Missed"])
    }

    /// The limit trims the list, not the count Siri says.
    @Test func getBacklogCountsTheWholeBacklogWhenALimitTrimsIt() throws {
        for index in 0..<7 { store.todo("Task \(index)", sortIndex: Double(index)) }
        store.block(store.todo("Planned today", sortIndex: 7), day: 0)
        try store.context.save()

        let page = try actions().backlog(limit: 3)

        #expect(page.tasks.map(\.title) == ["Task 0", "Task 1", "Task 2"])
        #expect(page.total == 7)
        let summary = String(localized: page.spokenSummary)
        #expect(summary.hasPrefix("7 tasks in your backlog, starting with Task 0"))
        #expect(summary.contains("Task 2"))
        #expect(String(localized: try actions().backlog(limit: 0).spokenSummary) == "7 tasks in your backlog.")
        // Added by the ship coverage audit (Claude).
        // Value: protects=with no limit Siri still names five tasks at most and says "starting with"; fails_when=the prefix(5) cap goes, so Siri reads out the whole backlog; why_new=the limit-3 case above never reaches the cap; seam=none; no_claim=the list's exact separators
        let unlimited = String(localized: try actions().backlog(limit: nil).spokenSummary)
        #expect(unlimited.hasPrefix("7 tasks in your backlog, starting with Task 0"))
        #expect(unlimited.contains("Task 4"))
        #expect(!unlimited.contains("Task 5"))
    }

    @Test func getBacklogSaysTheWholeBacklogWhenItFits() throws {
        #expect(String(localized: try actions().backlog(limit: nil).spokenSummary) == "Your backlog is empty.")

        store.todo("Inbox", sortIndex: 0)
        try store.context.save()
        #expect(String(localized: try actions().backlog(limit: nil).spokenSummary) == "1 task in your backlog: Inbox.")
        // Added by the ship coverage audit (Claude).
        // Value: protects=a one-task backlog with limit 0 is said in the singular; fails_when=the (1, 0) case goes and "1 tasks in your backlog." is said; why_new=no test hit total 1 with no names; seam=none; no_claim=other languages' plurals
        #expect(String(localized: try actions().backlog(limit: 0).spokenSummary) == "1 task in your backlog.")

        store.todo("Someday", sortIndex: 1)
        try store.context.save()
        let both = String(localized: try actions().backlog(limit: nil).spokenSummary)
        #expect(both.hasPrefix("2 tasks in your backlog: Inbox"))
        #expect(both.hasSuffix("Someday."))
    }

    // MARK: Get Day Plan

    /// With no day, the Timeline's today; at 00:30 that is still the
    /// evening's day, which is over by the calendar, so it has no free time.
    @Test(arguments: [(0, 15, 0, 0, 480, DayCapacity.Hours.open), (0, 20, 0, 0, 180, .open), (1, 0, 30, 0, 0, .over)])
    func getDayPlanListsTheTimelinesTodayAndCountsFreeTimeOnTheCalendarsToday(
        offset: Int, hour: Int, minute: Int, listedOffset: Int, free: Int, hours: DayCapacity.Hours
    ) throws {
        fakeNow.date = at(offset, hour, minute)

        let plan = try actions().dayPlan(on: nil)

        #expect(plan.day == store.day(listedOffset))
        #expect(plan.capacity.freeMinutes == free)
        #expect(plan.capacity.hours == hours)
    }

    @Test func getDayPlanListsTimedBlocksByTimeThenAnytimeBlocksWithoutReviewedOnes() throws {
        let report = store.todo("Write report", sortIndex: 0)
        report.estimateMinutes = 60
        store.block(report, day: 1, startMinute: 9 * 60, plannedMinutes: 60)
        store.block(store.todo("Night owl", sortIndex: 1), day: 1, startMinute: 1470)
        store.block(store.todo("Groceries", sortIndex: 2), day: 1, startMinute: nil)
        store.block(store.todo("Stretch", sortIndex: 3), day: 1, startMinute: 7 * 60, outcome: .done)
        store.block(store.todo("Moved on", sortIndex: 4), day: 1, startMinute: 8 * 60, outcome: .moved)
        store.block(store.todo("Another day", sortIndex: 5), day: 2)
        try store.context.save()

        let items = try actions().dayPlan(on: store.day(1)).items

        #expect(items.map(\.task.title) == ["Stretch", "Write report", "Night owl", "Groceries"])
        #expect(items.map(\.outcome) == [.done, .open, .open, .open])
        #expect(items.map(\.startMinute) == [7 * 60, 9 * 60, 1470, nil])
        #expect(items.map(\.minutes) == [30, 60, 30, 30])
        #expect(items.allSatisfy { $0.day == store.day(1) })
        #expect(items[1].task.estimateMinutes == 60)
        // After midnight: at its time on the next date, still on the evening's day.
        #expect(items[2].start == at(2, 0, 30))
        #expect(items[3].start == nil)
    }

    /// Copies of one block on two days, as sync can leave them: listed on
    /// the day of the copy `SyncRepair` keeps (the smallest `copyID`), and
    /// looked up as that copy.
    @Test func aBlockCopiedOntoTwoDaysIsListedOnTheKeptCopysDayOnly() throws {
        let todo = store.todo("Write report")
        let other = store.block(todo, day: 1)
        other.copyID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let kept = store.block(todo, day: 2)
        kept.copyID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        other.id = kept.id
        try store.context.save()

        #expect(try actions().dayPlan(on: store.day(1)).items.isEmpty)
        #expect(try actions().dayPlan(on: store.day(2)).items.map(\.id) == [kept.id])
        #expect(try actions().planItems(ids: [kept.id]).map(\.day) == [store.day(2)])
    }

    // Added by the ship coverage audit (Claude).
    // Value: protects=Get Day Plan leaves out a block whose task hasn't synced yet (CloudKit can deliver a block before its todo): it isn't listed, spoken or counted as planned, and nothing crashes; fails_when=dayPlan force-unwraps block.todo, lists a block with no task, or counts its minutes in plannedMinutes; why_new=every day-plan test gives each block a task, so planItem's nil guard and the todo filters never ran through the action; seam=none; no_claim=what planItems(ids:) does with such a block
    @Test func getDayPlanLeavesOutABlockWhoseTaskHasntArrived() throws {
        calendar.access = .granted
        let report = store.todo("Write report", sortIndex: 0)
        store.block(report, day: 1, startMinute: 9 * 60, plannedMinutes: 60)
        store.block(store.todo("Timed orphan", sortIndex: 1), day: 1, startMinute: 11 * 60, plannedMinutes: 60).todo = nil
        store.block(store.todo("Anytime orphan", sortIndex: 2), day: 1, startMinute: nil, plannedMinutes: 45).todo = nil
        try store.context.save()

        let plan = try actions().dayPlan(on: store.day(1))

        #expect(plan.items.map(\.task.title) == ["Write report"])
        #expect(plan.capacity.plannedMinutes == 60)
        #expect(plan.capacity.freeMinutes == 14 * 60)
        #expect(spoken(plan) == "Monday 30 March: Write report at 9:00. 1 hour planned, 14 hours free.")
    }

    // Added by the ship coverage audit (Claude).
    // Value: protects=a saved shortcut's blocks are found by id in the order asked, whatever their outcome, with unknown and deleted ids left out, and an outcome a newer build wrote reads as unknown, not open; fails_when=planItems loses the ids' order or keeps a deleted block, or PlanItemOutcome derives open from `outcome == nil` instead of `isOpen`; why_new=planItems was only called with one id, and no test sees a backlog, dropped or unknown outcome; seam=none; no_claim=PlanItemEntity's own mapping, which the test target can't reach
    @Test func planItemsLooksBlocksUpByIdInOrderWhateverTheirOutcome() throws {
        let open = store.block(store.todo("Open", sortIndex: 0), day: 1)
        let sentBack = store.block(store.todo("Sent back", sortIndex: 1), day: 0, outcome: .backlog)
        let dropped = store.block(store.todo("Dropped", sortIndex: 2), day: 0, outcome: .dropped)
        let newer = store.block(store.todo("Newer build", sortIndex: 3), day: 0)
        newer.outcomeRaw = "postponed"
        let deleted = store.block(store.todo("Deleted", sortIndex: 4), day: 1)
        let deletedID = deleted.id
        try store.context.save()
        store.context.delete(deleted)
        try store.context.save()

        let items = try actions().planItems(ids: [newer.id, UUID(), deletedID, dropped.id, open.id, sentBack.id])

        #expect(items.map(\.id) == [newer.id, dropped.id, open.id, sentBack.id])
        #expect(items.map(\.outcome) == [.unknown, .dropped, .open, .backlog])
        #expect(items.map(\.task.title) == ["Newer build", "Dropped", "Open", "Sent back"])
    }

    // Added by the ship coverage audit (Claude).
    // Value: protects=Siri and Shortcuts read the day start, working hours and evening start Settings stored, and the default for each one not stored, as DayPage's @AppStorage does; fails_when=stored(in:) reads a missing hour as 0 (integer(forKey:)), so a stored start alone loses to the default pair, or reads a wrong key; why_new=every other actions test passes fixed settings; seam=none; no_claim=what Settings writes
    @Test func plannerSettingsReadWhatIsStoredAndDefaultTheRest() throws {
        let suite = "PlannerActionsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(PlannerSettings.stored(in: defaults) == PlannerSettings(
            timeline: .day(startingAt: TimelineHours.defaultStart), working: .default, evening: .default
        ))

        defaults.set(0, forKey: WorkingHours.startKey)
        #expect(PlannerSettings.stored(in: defaults).working == WorkingHours(start: 0, end: WorkingHours.defaultEnd))

        defaults.set(8, forKey: WorkingHours.endKey)
        defaults.set(5, forKey: TimelineHours.startKey)
        defaults.set(19 * 60, forKey: EveningTime.key)
        #expect(PlannerSettings.stored(in: defaults) == PlannerSettings(
            timeline: .day(startingAt: 5), working: WorkingHours(start: 0, end: 8), evening: EveningTime(minuteOfDay: 19 * 60)
        ))
    }

    @Test func withCalendarAccessBusyEventsTakeFreeTime() throws {
        calendar.access = .granted
        calendar.events = [
            CalendarEvent(
                id: "standup", title: "Standup", calendarTitle: "Work", calendarColor: nil,
                start: at(1, 10), end: at(1, 11), isAllDay: false, availability: .busy
            ),
        ]

        let plan = try actions().dayPlan(on: store.day(1))

        #expect(plan.capacity.freeMinutes == 14 * 60 - 60)
        #expect(plan.eventsCounted)
        #expect(!spoken(plan).contains("Calendar"))
    }

    /// An intent never asks for access; without it, events aren't read.
    @Test(arguments: [CalendarAccess.notDetermined, .unavailable(.denied), .unavailable(.writeOnly)])
    func withoutCalendarAccessEventsAreLeftOutAndTheSummarySaysSo(access: CalendarAccess) throws {
        calendar.access = access
        calendar.events = [
            CalendarEvent(
                id: "standup", title: "Standup", calendarTitle: "Work", calendarColor: nil,
                start: at(1, 10), end: at(1, 11), isAllDay: false, availability: .busy
            ),
        ]

        let plan = try actions().dayPlan(on: store.day(1))

        #expect(calendar.fetches == 0)
        #expect(plan.capacity.freeMinutes == 14 * 60)
        #expect(!plan.eventsCounted)
        #expect(spoken(plan).hasSuffix(
            "Calendar events aren't counted: Daily Planner can't read your calendar."
        ))
    }

    // Added by the ship coverage audit (Claude).
    // Value: protects=PlannerActions built without a calendar (the default, PlannerCalendar.unavailable) reports no calendar access: free time has no events taken off, eventsCounted is false and Siri says events aren't counted; fails_when=the default calendar reports .granted (or the init's default changes to a calendar that does), so a caller that passes none claims events were counted when none were read; why_new=every other actions test injects FakeCalendar, so the default value never ran; seam=none; no_claim=the app's own calendar wiring in DailyPlannerApp, which passes CalendarEventStore explicitly
    @Test func withoutACalendarTheDayPlanSaysEventsArentCounted() throws {
        let actions = PlannerActions(
            context: store.context, clock: clock, isImportHolding: { false }, settings: { Self.settings }
        )

        let plan = try actions.dayPlan(on: store.day(1))

        #expect(plan.capacity.freeMinutes == 14 * 60)
        #expect(!plan.eventsCounted)
        #expect(spoken(plan).hasSuffix(
            "Calendar events aren't counted: Daily Planner can't read your calendar."
        ))
    }

    @Test func getDayPlanNamesTheDayItsBlocksAndItsCapacity() throws {
        calendar.access = .granted
        let report = store.todo("Write report", sortIndex: 0)
        store.block(report, day: 1, startMinute: 9 * 60, plannedMinutes: 60)
        store.block(store.todo("Call the bank", sortIndex: 1), day: 1, startMinute: 11 * 60 + 30)
        store.block(store.todo("Groceries", sortIndex: 2), day: 1, startMinute: nil)
        store.block(store.todo("Night owl", sortIndex: 3), day: 1, startMinute: 1470)
        store.block(store.todo("Missed", sortIndex: 4), day: -2)
        try store.context.save()

        let planned = spoken(try actions().dayPlan(on: store.day(1)))
        let empty = spoken(try actions().dayPlan(on: store.day(2)))
        let past = spoken(try actions().dayPlan(on: store.day(-1)))
        // Added by the ship coverage audit (Claude).
        // Value: protects=a past day with blocks names them, then says its working hours are over, with no free time; fails_when=the isPast branch replaces the list (as it does for an empty day) or speaks the capacity bar's words for a past day; why_new=the past case above has no blocks, so only the empty-past branch ran; seam=none; no_claim=the block's outcome on that day
        #expect(spoken(try actions().dayPlan(on: store.day(-2))) == "Friday 27 March: Missed at 9:00. Working hours are over.")

        #expect(planned == """
            Monday 30 March: Write report at 9:00, Call the bank at 11:30, Night owl at 0:30 on Tuesday \
            and Groceries. 2 hours planned, 14 hours free.
            """)
        #expect(empty == "Tuesday 31 March: Nothing planned, 14 hours free.")
        // A day before today has no free time to speak of.
        #expect(past == "Saturday 28 March: Nothing planned. Working hours are over.")
    }

    // MARK: Plan Task

    func blocks() throws -> [Block] { try store.fetch(FetchDescriptor<Block>()) }

    @discardableResult
    func estimated(_ title: String, _ minutes: Int? = 30, sortIndex: Double = 0) -> Todo {
        let todo = store.todo(title, sortIndex: sortIndex)
        todo.estimateMinutes = minutes
        return todo
    }

    /// The standard day: today before the evening start, tomorrow from it,
    /// and at 00:30 the new date, which is today by then.
    @Test(arguments: [(0, 15, 0, 0), (0, 20, 0, 1), (1, 0, 30, 1)])
    func planTaskWithoutADayPlansOnTheStandardDay(offset: Int, hour: Int, minute: Int, plannedOffset: Int) async throws {
        let todo = estimated("Write report")
        try store.context.save()
        fakeNow.date = at(offset, hour, minute)

        let item = try await actions().planTask(id: todo.id, on: nil, startMinute: nil, minutes: nil)

        #expect(item.day == store.day(plannedOffset))
        #expect(try blocks().map(\.day) == [store.day(plannedOffset)])
    }

    /// Only the day's own 24 hours from its 6:00 start, as a drag allows.
    @Test(arguments: [5 * 60, 30 * 60, 31 * 60])
    func aTimeOutsideTheDaysHoursIsRefused(startMinute: Int) async throws {
        let todo = estimated("Write report")
        try store.context.save()

        await #expect(throws: PlannerError.outsideDay(store.day(1), .day(startingAt: 6))) {
            try await actions().planTask(id: todo.id, on: store.day(1), startMinute: startMinute, minutes: nil)
        }
        #expect(try blocks().isEmpty)
    }

    /// 00:30 on Tuesday is the night of Monday's timeline: 1470 on Monday.
    @Test func aLateNightTimeMapsToTheNextDateAndBack() async throws {
        let todo = estimated("Night owl")
        try store.context.save()
        let monday = store.day(1).start(in: .current)
        let actions = actions()

        let fromStart = try actions.placement(day: nil, start: at(2, 0, 30))
        let agreeing = try actions.placement(day: monday, start: at(2, 0, 30))
        #expect(fromStart.day == store.day(1) && fromStart.startMinute == 1470)
        #expect(agreeing.day == store.day(1) && agreeing.startMinute == 1470)
        #expect(try actions.placement(day: monday, start: nil).day == store.day(1))
        #expect(try actions.placement(day: monday, start: nil).startMinute == nil)
        #expect(throws: PlannerError.dayMismatch(store.day(1), startDay: store.day(2))) {
            try actions.placement(day: monday, start: at(2, 9))
        }

        let item = try await actions.planTask(id: todo.id, on: fromStart.day, startMinute: fromStart.startMinute, minutes: nil)

        #expect(item.day == store.day(1))
        #expect(item.startMinute == 1470)
        #expect(item.start == at(2, 0, 30))
        #expect(try blocks().map(\.day) == [store.day(1)])
        #expect(try blocks().map(\.startMinute) == [1470])
    }

    /// At 00:30 the night still belongs to the evening's day, as on the Today
    /// page: 1:00 is still ahead, so it's planned there.
    @Test func aStartLaterTonightIsPlannedOnTheEveningsDay() async throws {
        let todo = estimated("Night owl")
        try store.context.save()
        fakeNow.date = at(1, 0, 30)
        let actions = actions()

        let placed = try actions.placement(day: nil, start: at(1, 1))
        let item = try await actions.planTask(id: todo.id, on: placed.day, startMinute: placed.startMinute, minutes: nil)

        #expect(item.day == store.day(0))
        #expect(item.startMinute == 1500)
        #expect(item.start == at(1, 1))
        #expect(item.task.status == .planned)
        #expect(try blocks().map(\.day) == [store.day(0)])

        await #expect(throws: PlannerError.alreadyPlanned("Night owl", on: store.day(0))) {
            try await actions.planTask(id: todo.id, on: placed.day, startMinute: placed.startMinute, minutes: nil)
        }
        #expect(try blocks().count == 1)
    }

    /// At 00:30, 00:15 and the evening's 22:00 are behind on the evening's day.
    @Test(arguments: [1455, 22 * 60])
    func aStartEarlierThatNightHasPassed(startMinute: Int) async throws {
        let todo = estimated("Night owl")
        try store.context.save()
        fakeNow.date = at(1, 0, 30)

        await #expect(throws: PlannerError.startPassed(minute: startMinute)) {
            try await actions().planTask(id: todo.id, on: store.day(0), startMinute: startMinute, minutes: nil)
        }
        #expect(try blocks().isEmpty)
    }

    /// With a 12:00 day start, the morning is still the day before's night.
    @Test func aStartBeforeALateDayStartIsPlannedOnTheDayBefore() async throws {
        let todo = estimated("Write report")
        try store.context.save()
        fakeNow.date = at(1, 10)
        let clock = DayClock(now: { [fakeNow] in fakeNow.date }, dayStartHour: { 12 }, notificationCenter: NotificationCenter())
        var settings = Self.settings
        settings.timeline = .day(startingAt: 12)
        let actions = PlannerActions(
            context: store.context, clock: clock, isImportHolding: { false }, settings: { settings }
        )

        let placed = try actions.placement(day: nil, start: at(1, 11))
        let item = try await actions.planTask(id: todo.id, on: placed.day, startMinute: placed.startMinute, minutes: nil)

        #expect(item.day == store.day(0))
        #expect(item.startMinute == 2100)
        #expect(item.start == at(1, 11))
    }

    /// At 00:30 only a start on the evening's day is still ahead there: the
    /// new date with 1:00 names two days, and anytime on the evening's day is over.
    @Test func atNightTheNewDateWithALateStartAndTheEveningsDayAnytimeAreRefused() async throws {
        let todo = estimated("Night owl")
        try store.context.save()
        fakeNow.date = at(1, 0, 30)
        let actions = actions()

        #expect(throws: PlannerError.dayMismatch(store.day(1), startDay: store.day(0))) {
            try actions.placement(day: store.day(1).start(in: .current), start: at(1, 1))
        }
        await #expect(throws: PlannerError.dayOver(store.day(0))) {
            try await actions.planTask(id: todo.id, on: store.day(0), startMinute: nil, minutes: nil)
        }
        #expect(try blocks().isEmpty)
    }

    /// At 00:30 the evening's missed block doesn't hold its task: the backlog
    /// lists it again, so it's planned on the new date.
    @Test func atNightATaskMissedInTheEveningIsPlannedOnTheNewDate() async throws {
        let todo = estimated("Write report")
        store.block(todo, day: 0, startMinute: 23 * 60)
        try store.context.save()
        fakeNow.date = at(1, 0, 30)

        let item = try await actions().planTask(id: todo.id, on: store.day(1), startMinute: 9 * 60, minutes: nil)

        #expect(item.day == store.day(1))
        #expect(try blocks().count == 2)
    }

    /// At 00:30 a block still ahead tonight holds its task, as one later today
    /// does by day: a second plan for the new date would leave two open blocks.
    @Test(arguments: [9 * 60, nil] as [Int?])
    func atNightATaskPlannedForLaterTonightIsNotPlannedAgain(startMinute: Int?) async throws {
        let todo = estimated("Night owl")
        store.block(todo, day: 0, startMinute: 1500)
        try store.context.save()
        fakeNow.date = at(1, 0, 30)

        await #expect(throws: PlannerError.alreadyPlanned("Night owl", on: store.day(0))) {
            try await actions().planTask(id: todo.id, on: store.day(1), startMinute: startMinute, minutes: nil)
        }
        #expect(try blocks().count == 1)
    }

    /// A block that started before 00:30 and still runs holds its task too.
    @Test func atNightATaskInProgressIsNotPlannedAgain() async throws {
        let todo = estimated("Night owl")
        store.block(todo, day: 0, startMinute: 1455, plannedMinutes: 45)
        try store.context.save()
        fakeNow.date = at(1, 0, 30)

        await #expect(throws: PlannerError.alreadyPlanned("Night owl", on: store.day(0))) {
            try await actions().planTask(id: todo.id, on: store.day(1), startMinute: nil, minutes: nil)
        }
    }

    /// What can't be planned again isn't offered either: the backlog and the
    /// status agree with the refusal. A block that has ended, or one for any
    /// time on the evening's day, leaves its task in the backlog.
    @Test(arguments: [(1500, false), (1455, false), (23 * 60, true), (nil, true)] as [(Int?, Bool)])
    func atNightTheBacklogLeavesOutWhatTonightStillHolds(startMinute: Int?, isInBacklog: Bool) throws {
        let todo = estimated("Night owl")
        store.block(todo, day: 0, startMinute: startMinute)
        try store.context.save()
        fakeNow.date = at(1, 0, 30)
        let actions = actions()

        #expect(try actions.backlog(limit: nil).tasks.map(\.id) == (isInBacklog ? [todo.id] : []))
        #expect(try actions.tasks(ids: [todo.id]).map(\.status) == [isInBacklog ? .backlog : .planned])
    }

    /// The day can turn at the day start while a write waits for the import:
    /// the evening's day is over then, whatever it was before the wait.
    @Test func aNightThatEndsWhileTheImportHoldsIsOver() async throws {
        let todo = estimated("Night owl", 1)
        try store.context.save()
        fakeNow.date = at(1, 5, 59)
        var polls = 0
        let actions = actions(isImportHolding: { polls < 1 }, sleep: { [fakeNow, end = at(1, 6)] _ in
            polls += 1
            fakeNow.date = end
        })

        await #expect(throws: PlannerError.dayOver(store.day(0))) {
            try await actions.planTask(id: todo.id, on: store.day(0), startMinute: 29 * 60 + 59, minutes: nil)
        }
        #expect(polls == 1)
        #expect(try blocks().isEmpty)
    }

    /// The estimate counts toward estimate accuracy: never made up.
    @Test func planTaskNeverWritesAnEstimateItWasntGiven() async throws {
        let unestimated = estimated("Call the bank", nil, sortIndex: 0)
        let estimatedTask = estimated("Write report", 30, sortIndex: 1)
        try store.context.save()
        let saves = SaveCounter(store.context)
        let actions = actions()

        await #expect(throws: PlannerError.needsMinutes) {
            try await actions.planTask(id: unestimated.id, on: store.day(1), startMinute: 9 * 60, minutes: nil)
        }
        #expect(try blocks().isEmpty)
        #expect(unestimated.estimateMinutes == nil)
        #expect(saves.count == 0)

        let given = try await actions.planTask(id: unestimated.id, on: store.day(1), startMinute: 9 * 60, minutes: 45)
        #expect(given.minutes == 45)
        #expect(unestimated.estimateMinutes == 45)

        let longer = try await actions.planTask(id: estimatedTask.id, on: store.day(1), startMinute: nil, minutes: 60)
        #expect(longer.minutes == 60)
        #expect(estimatedTask.estimateMinutes == 30)
    }

    @Test func planningAnAlreadyPlannedTaskNamesItsDay() async throws {
        let todo = estimated("Write report")
        store.block(todo, day: 2)
        try store.context.save()

        await #expect(throws: PlannerError.alreadyPlanned("Write report", on: store.day(2))) {
            try await actions().planTask(id: todo.id, on: store.day(1), startMinute: nil, minutes: nil)
        }
        #expect(try blocks().count == 1)
    }

    // Added by the ship coverage audit (Claude).
    // Value: protects=a task whose only open block is on a past day (missed), or whose block today was sent back by review, is planned, as the backlog lists it; a task with two open blocks is refused with the earlier day; fails_when=checked(...) drops `$0.day >= today` or `$0.isOpen` from its already-planned test, or names a later day than the earliest; why_new=the already-planned test has one open future block, and no test plans a missed or reviewed task; seam=none; no_claim=which copy of a synced block is the task's
    @Test func aMissedOrSentBackTaskIsPlannedAndATwicePlannedOneNamesItsEarliestDay() async throws {
        let missed = estimated("Missed", sortIndex: 0)
        store.block(missed, day: -1)
        let sentBack = estimated("Sent back", sortIndex: 1)
        store.block(sentBack, day: 0, outcome: .backlog)
        let twice = estimated("Twice", sortIndex: 2)
        store.block(twice, day: 3)
        store.block(twice, day: 2)
        try store.context.save()
        let actions = actions()

        let replanned = try await actions.planTask(id: missed.id, on: store.day(1), startMinute: nil, minutes: nil)
        let resent = try await actions.planTask(id: sentBack.id, on: store.day(1), startMinute: 10 * 60, minutes: nil)

        #expect(replanned.day == store.day(1))
        #expect(resent.day == store.day(1))
        #expect(resent.startMinute == 10 * 60)
        await #expect(throws: PlannerError.alreadyPlanned("Twice", on: store.day(2))) {
            try await actions.planTask(id: twice.id, on: store.day(1), startMinute: nil, minutes: nil)
        }
    }

    // Added by the ship coverage audit (Claude).
    // Value: protects=what Siri says when Plan Task refuses names the right task, state and days; fails_when=the taskClosed done and cancelled cases swap, or dayMismatch says the asked day where the start's day belongs; why_new=every refusal test compares PlannerError cases, never their words; seam=none; no_claim=translations
    @Test func planTaskRefusalsSayTheTaskTheStateAndTheDays() {
        func said(_ error: PlannerError) -> String { String(localized: error.localizedStringResource) }
        let saturday = SpokenDay.name(store.day(-1))
        let monday = SpokenDay.name(store.day(1))
        let tuesday = SpokenDay.name(store.day(2))

        #expect(said(.taskClosed("Write report", done: true)) == "“Write report” is already done.")
        #expect(said(.taskClosed("Write report", done: false)) == "“Write report” was cancelled.")
        #expect(said(.alreadyPlanned("Write report", on: store.day(2))) == "“Write report” is already planned on \(tuesday).")
        #expect(said(.dayMismatch(store.day(1), startDay: store.day(2))) == "That time is on \(tuesday), not \(monday).")
        #expect(said(.dayOver(store.day(-1))) == "\(saturday) is over. Plan on today or a later day.")
        // Not "today": at 00:30 the evening's 22:00 has passed, today's hasn't.
        #expect(said(.startPassed(minute: 22 * 60)) == "\(TimelineHours.label(forMinute: 22 * 60)) has already passed.")
    }

    /// A task (or its estimate) can arrive in the import a write waits for.
    @Test func aTaskThatArrivesWhileTheImportHoldsIsPlanned() async throws {
        let id = UUID()
        var polls = 0
        let actions = actions(isImportHolding: { polls < 2 }, sleep: { [store] _ in
            polls += 1
            if polls == 1 {
                let todo = Todo(title: "From iCloud", estimateMinutes: 20)
                todo.id = id
                store.context.insert(todo)
                try store.context.save()
            }
        })

        let item = try await actions.planTask(id: id, on: store.day(1), startMinute: 10 * 60, minutes: nil)

        #expect(item.task.title == "From iCloud")
        #expect(item.minutes == 20)
    }

    /// The evening start syncs through iCloud, so it can change in the
    /// import a write waits for: the day is decided with the Settings after
    /// the wait. At 18:30, an evening moved from 18:00 to 19:00 makes the
    /// standard day today, not tomorrow.
    @Test func settingsThatChangeWhileTheImportHoldsDecideTheDay() async throws {
        let todo = estimated("Write report")
        try store.context.save()
        fakeNow.date = at(0, 18, 30)
        var settings = Self.settings
        var polls = 0
        let actions = actions(
            isImportHolding: { polls < 1 },
            sleep: { _ in
                polls += 1
                settings.evening = EveningTime(minuteOfDay: 19 * 60)
            },
            settings: { settings }
        )

        let item = try await actions.planTask(id: todo.id, on: nil, startMinute: nil, minutes: nil)

        #expect(item.day == store.day(0))
        #expect(try blocks().map(\.day) == [store.day(0)])
    }

    @Test func planTaskRefusesWhatTheAppWouldnt() async throws {
        let todo = estimated("Write report")
        let done = estimated("Done", sortIndex: 1)
        done.completedAt = store.now
        let dropped = estimated("Dropped", sortIndex: 2)
        dropped.cancelledAt = store.now
        let corrupt = estimated("Corrupt", 2000, sortIndex: 3)
        try store.context.save()
        let actions = actions()
        let hours = TimelineHours.day(startingAt: 6)

        await #expect(throws: PlannerError.dayOver(store.day(-1))) {
            try await actions.planTask(id: todo.id, on: store.day(-1), startMinute: nil, minutes: nil)
        }
        // It's 12:00: 9:00 has passed, 13:00 hasn't; anytime is fine.
        await #expect(throws: PlannerError.startPassed(minute: 9 * 60)) {
            try await actions.planTask(id: todo.id, on: store.day(0), startMinute: 9 * 60, minutes: nil)
        }
        await #expect(throws: PlannerError.runsPastDayEnd(store.day(1), hours)) {
            try await actions.planTask(id: todo.id, on: store.day(1), startMinute: 29 * 60 + 45, minutes: nil)
        }
        for minutes in [0, -5, 1441] {
            await #expect(throws: PlannerError.invalidMinutes) {
                try await actions.planTask(id: todo.id, on: store.day(1), startMinute: nil, minutes: minutes)
            }
        }
        await #expect(throws: PlannerError.invalidMinutes) {
            try await actions.planTask(id: corrupt.id, on: store.day(1), startMinute: nil, minutes: nil)
        }
        await #expect(throws: PlannerError.taskClosed("Done", done: true)) {
            try await actions.planTask(id: done.id, on: store.day(1), startMinute: nil, minutes: nil)
        }
        await #expect(throws: PlannerError.taskClosed("Dropped", done: false)) {
            try await actions.planTask(id: dropped.id, on: store.day(1), startMinute: nil, minutes: nil)
        }
        await #expect(throws: PlannerError.taskNotFound) {
            try await actions.planTask(id: UUID(), on: store.day(1), startMinute: nil, minutes: nil)
        }
        #expect(try blocks().isEmpty)

        let ending = try await actions.planTask(id: todo.id, on: store.day(0), startMinute: 29 * 60 + 30, minutes: nil)
        #expect(ending.startMinute == 29 * 60 + 30)
    }

    /// Refused before the write gate: a bad request isn't held up by an import.
    @Test func aBadRequestIsRefusedBeforeTheWriteGate() async throws {
        var sleeps = 0
        let actions = actions(isImportHolding: { true }, sleep: { _ in sleeps += 1 })

        await #expect(throws: PlannerError.invalidMinutes) {
            try await actions.planTask(id: UUID(), on: store.day(1), startMinute: nil, minutes: 0)
        }
        await #expect(throws: PlannerError.dayOver(store.day(-1))) {
            try await actions.planTask(id: UUID(), on: store.day(-1), startMinute: nil, minutes: nil)
        }
        await #expect(throws: PlannerError.outsideDay(store.day(1), .day(startingAt: 6))) {
            try await actions.planTask(id: UUID(), on: store.day(1), startMinute: 0, minutes: nil)
        }
        #expect(sleeps == 0)
    }

    /// What Siri says once it's planned; after midnight, with the date's
    /// weekday, so 0:30 isn't heard as the start of Monday.
    @Test func planTaskConfirmsTheDayAndTimeItPlanned() async throws {
        let night = estimated("Night owl", sortIndex: 0)
        let morning = estimated("Write report", sortIndex: 1)
        let anytime = estimated("Groceries", sortIndex: 2)
        try store.context.save()
        let actions = actions()
        func said(_ item: PlanItemInfo) -> String {
            String(localized: item.spokenConfirmation(locale: Self.english, calendar: .localGregorian))
        }

        let late = try await actions.planTask(id: night.id, on: store.day(1), startMinute: 1470, minutes: nil)
        let timed = try await actions.planTask(id: morning.id, on: store.day(1), startMinute: 9 * 60, minutes: nil)
        let loose = try await actions.planTask(id: anytime.id, on: store.day(1), startMinute: nil, minutes: nil)

        #expect(said(late) == "Planned “Night owl” for Monday 30 March, at 0:30 on Tuesday.")
        #expect(said(timed) == "Planned “Write report” for Monday 30 March at 9:00.")
        #expect(said(loose) == "Planned “Groceries” for Monday 30 March, anytime.")
    }

    @Test func getDayPlanNamesFiveBlocksAtMost() throws {
        for index in 0..<7 { store.block(store.todo("Task \(index)", sortIndex: Double(index)), day: 1, startMinute: nil) }
        try store.context.save()

        #expect(spoken(try actions().dayPlan(on: store.day(1))).hasPrefix(
            "Monday 30 March: Task 0, Task 1, Task 2, Task 3, Task 4 and 2 more. 3 hours 30 minutes planned"
        ))
    }

    // MARK: Lookup

    /// A task restored by undo under its old id while another device still
    /// has the original: the earliest copy is the task.
    @Test func aDuplicatedIdResolvesToTheEarliestCopy() throws {
        let original = store.todo("Original", sortIndex: 0, createdAt: store.instant(-2))
        store.todo("Restored copy", sortIndex: 1, createdAt: store.instant(-1)).id = original.id
        let other = store.todo("Other", sortIndex: 2)
        try store.context.save()

        let found = try actions().tasks(ids: [other.id, original.id, UUID()])

        #expect(found.map(\.title) == ["Other", "Original"])
        #expect(try actions().backlog(limit: nil).tasks.map(\.title) == ["Original", "Other"])
    }

    /// The earliest copy is the task even when it was done before the undo
    /// restored an open copy: every query then sees the done task, none of
    /// them the open copy. The copy is inserted first, so keeping whichever
    /// copy comes first fails.
    @Test func aDuplicatedIdWhoseEarliestCopyIsClosedIsClosedEverywhere() throws {
        let copy = store.todo("Restored copy", sortIndex: 0, createdAt: store.instant(-1))
        let original = store.todo("Original", sortIndex: 1, createdAt: store.instant(-2))
        original.completedAt = store.now
        copy.id = original.id
        try store.context.save()

        let found = try actions().tasks(ids: [original.id])
        #expect(found.map(\.title) == ["Original"])
        #expect(found.map(\.status) == [.done])
        #expect(try actions().backlog(limit: nil).tasks.isEmpty)
        #expect(try actions().backlog(limit: nil).total == 0)
        #expect(try actions().suggestedTasks().isEmpty)
        #expect(try actions().tasks(matching: "copy").isEmpty)
    }

    @Test func aDeletedTaskIsNotReturned() throws {
        let deleted = store.todo("Deleted")
        try store.context.save()
        store.context.delete(deleted)
        try store.context.save()

        #expect(try actions().tasks(ids: [deleted.id]).isEmpty)
    }

    /// The earliest copy deleted, here before the save: the other is the task.
    @Test func aDeletedCopyOfADuplicateIsSkipped() throws {
        let original = store.todo("Original", createdAt: store.instant(-2))
        store.todo("Restored copy", createdAt: store.instant(-1)).id = original.id
        try store.context.save()
        store.context.delete(original)

        #expect(try actions().tasks(ids: [original.id]).map(\.title) == ["Restored copy"])
        #expect(try actions().backlog(limit: nil).tasks.map(\.title) == ["Restored copy"])
    }

    // Added by the ship coverage audit (Claude).
    // Value: protects=a saved shortcut's task, looked up by id, reports its status (backlog, planned, done, cancelled), mark, estimate and notes; fails_when=info() maps a cancelled task to done (cancelled checked after completed), or drops the planned branch, estimate or notes; why_new=lookup tests assert done only, and no test returns a cancelled task; seam=none; no_claim=TodoEntity's own mapping, which the test target can't reach
    @Test func lookupByIdReportsEachTasksStatus() throws {
        let inbox = store.todo("Inbox", sortIndex: 0)
        inbox.estimateMinutes = 45
        inbox.notes = "Ask about the fee"
        let marked = store.todo("Marked", sortIndex: 1)
        marked.preferredDay = store.day(1)
        let planned = store.todo("Planned", sortIndex: 2)
        store.block(planned, day: 0)
        let done = store.todo("Done", sortIndex: 3)
        done.completedAt = store.now
        let dropped = store.todo("Dropped", sortIndex: 4)
        dropped.cancelledAt = store.now
        dropped.completedAt = store.now // both stamps, as a sync merge can leave: dropped wins
        try store.context.save()

        let found = try actions().tasks(ids: [dropped.id, done.id, planned.id, marked.id, inbox.id])

        #expect(found.map(\.title) == ["Dropped", "Done", "Planned", "Marked", "Inbox"])
        #expect(found.map(\.status) == [.cancelled, .done, .planned, .backlog, .backlog])
        #expect(found.map(\.markedFor) == [nil, nil, nil, store.day(1), nil])
        #expect(found.last?.estimateMinutes == 45)
        #expect(found.last?.notes == "Ask about the fee")
    }

    // Added by the ship coverage audit (Claude).
    // Value: protects=two copies of an id created at the same moment, one closed: lookup and the backlog pick the same copy, so the task is closed everywhere or nowhere; fails_when=canonical(_:) drops its persistentModelID tie-break and keeps whichever copy its fetch returned first; why_new=the duplicate tests above all give the copies different createdAt; seam=none; no_claim=which copy wins
    @Test func aDuplicatedIdWithTiedCreationTimesResolvesTheSameEverywhere() throws {
        let created = store.instant(-1)
        // The closed copy inserted first, so a lookup in fetch order keeps it
        // while the backlog, fetching open copies first, keeps the other.
        let closed = store.todo("Closed copy", sortIndex: 0, createdAt: created)
        closed.completedAt = store.now
        let open = store.todo("Open copy", sortIndex: 1, createdAt: created)
        open.id = closed.id
        try store.context.save()

        let found = try actions().tasks(ids: [closed.id])
        let isOpen = found.first?.status == .backlog

        #expect(found.count == 1)
        #expect(try actions().backlog(limit: nil).tasks.map(\.id).contains(closed.id) == isOpen)
        #expect(try actions().suggestedTasks().map(\.id).contains(closed.id) == isOpen)
        #expect(try actions().tasks(matching: "copy").map(\.id).contains(closed.id) == isOpen)
    }

    @Test func tasksMatchingFindOpenTasksByPartOfTheTitleInAnyCase() throws {
        store.todo("Buy milk", sortIndex: 0)
        store.block(store.todo("Bank transfer", sortIndex: 1), day: 0)
        store.todo("Call the bank", sortIndex: 2)
        store.todo("Bank statement", sortIndex: 3).completedAt = store.now
        store.todo("Café run", sortIndex: 4)
        try store.context.save()

        let found = try actions().tasks(matching: "BANK")

        // The backlog first, as suggested, then the planned ones.
        #expect(found.map(\.title) == ["Call the bank", "Bank transfer"])
        #expect(found.map(\.status) == [.backlog, .planned])
        // Diacritics aside too.
        #expect(try actions().tasks(matching: "cafe").map(\.title) == ["Café run"])
    }

    /// Every open task, once: today's plan in the Timeline's order, then the
    /// backlog as Get Backlog lists it, then the later days', by day and
    /// then in backlog order, so Siri finds the tasks you'd tick off first.
    @Test func suggestedTasksListTodaysPlanThenTheBacklogThenLaterDays() throws {
        store.block(store.todo("Anytime today", sortIndex: 0), day: 0, startMinute: nil)
        store.block(store.todo("Afternoon", sortIndex: 1), day: 0, startMinute: 14 * 60)
        store.block(store.todo("Morning", sortIndex: 2), day: 0, startMinute: 9 * 60)
        store.todo("Inbox", sortIndex: 3)
        store.block(store.todo("Missed", sortIndex: 4), day: -1)
        store.todo("Marked", sortIndex: 5).preferredDay = store.day(1)
        store.block(store.todo("Day after", sortIndex: 6), day: 2)
        store.block(store.todo("Tomorrow", sortIndex: 7), day: 1, startMinute: 9 * 60)
        store.block(store.todo("Also tomorrow", sortIndex: 8), day: 1, startMinute: 8 * 60)
        store.todo("Done", sortIndex: 9).completedAt = store.now
        store.todo("Dropped", sortIndex: 10).cancelledAt = store.now
        let ticked = store.todo("Ticked", sortIndex: 11)
        store.block(ticked, day: 0, outcome: .done)
        ticked.completedAt = store.now
        try store.context.save()

        #expect(try actions().suggestedTasks().map(\.title) == [
            "Morning", "Afternoon", "Anytime today",
            "Marked", "Inbox", "Missed",
            "Tomorrow", "Also tomorrow", "Day after",
        ])
    }

    /// At 00:30 the Timeline is still on the evening's day: its planned task
    /// comes first, once, though it is back in the calendar date's backlog;
    /// one planned on the new date comes with the later days.
    @Test func atNightTheEveningsPlannedTaskIsSuggestedFirstAndOnce() throws {
        store.todo("Inbox", sortIndex: 0)
        store.block(store.todo("Evening", sortIndex: 1), day: 0, startMinute: 23 * 60)
        store.block(store.todo("New date", sortIndex: 2), day: 1)
        try store.context.save()
        fakeNow.date = at(1, 0, 30)

        #expect(try actions().suggestedTasks().map(\.title) == ["Evening", "Inbox", "New date"])
    }

    // Value: protects=a task planned today and later is listed once, in today's group, and a later-only task sorts by its earliest day; fails_when=dedup or min-day logic changes (listed twice, last day used); why_new=existing tests give each task one block; seam=none; no_claim=backlog order
    @Test func aTaskWithSeveralOpenBlocksIsSuggestedOnceByItsEarliestDay() throws {
        store.block(store.todo("Third", sortIndex: 0), day: 3)
        let spread = store.todo("Spread", sortIndex: 1)
        store.block(spread, day: 4)
        store.block(spread, day: 2)
        let both = store.todo("Today and later", sortIndex: 2)
        store.block(both, day: 2)
        store.block(both, day: 0)
        // Between the groups, so a task in the wrong one is out of order.
        store.todo("Inbox", sortIndex: 3)
        try store.context.save()

        #expect(try actions().suggestedTasks().map(\.title) == ["Today and later", "Inbox", "Spread", "Third"])
    }

    // MARK: Complete Task

    // Value: protects=a task missed earlier and planned on two later days is refused naming the earliest later day, never completed from the backlog path; fails_when=max/first block day used, or missed block lets it complete; why_new=existing refusal test has one block; seam=none; no_claim=wording
    @Test func aTaskMissedAndPlannedOnTwoLaterDaysIsRefusedNamingTheEarliest() async throws {
        let todo = store.todo("Write report")
        store.block(todo, day: -1)
        store.block(todo, day: 3)
        store.block(todo, day: 2)
        try store.context.save()

        await #expect(throws: PlannerError.plannedLater("Write report", on: store.day(2))) {
            try await actions().completeTask(id: todo.id)
        }
        #expect(todo.completedAt == nil)
    }


    @Test func completeTaskTicksTodaysOpenBlockAndSaves() async throws {
        let todo = store.todo("Write report")
        let block = store.block(todo, day: 0)
        try store.context.save()
        let saves = SaveCounter(store.context)

        let completed = try await actions().completeTask(id: todo.id)

        #expect(block.outcome == .done)
        #expect(todo.completedAt == store.now)
        #expect(saves.count == 1)
        #expect(!store.context.hasChanges)
        #expect(completed.tickedOn == store.day(0))
        #expect(completed.task.title == "Write report")
        #expect(completed.task.status == .done)
    }

    /// At 00:30 the Timeline's checkbox ticks the evening's block, though the
    /// task is back in the calendar date's backlog: Complete does the same.
    @Test func atNightCompleteTaskTicksTheEveningsBlock() async throws {
        let todo = store.todo("Night shift")
        let block = store.block(todo, day: 0, startMinute: 23 * 60)
        try store.context.save()
        fakeNow.date = at(1, 0, 30)

        let completed = try await actions().completeTask(id: todo.id)

        #expect(block.outcome == .done)
        #expect(todo.completedAt == at(1, 0, 30))
        #expect(completed.tickedOn == store.day(0))
    }

    @Test func completeTaskCompletesABacklogTask() async throws {
        let todo = store.todo("Call the bank")
        try store.context.save()
        let saves = SaveCounter(store.context)

        let completed = try await actions().completeTask(id: todo.id)

        #expect(todo.completedAt == store.now)
        #expect((todo.blocks ?? []).isEmpty)
        #expect(saves.count == 1)
        #expect(!store.context.hasChanges)
        #expect(completed.tickedOn == nil)
        #expect(completed.task.status == .done)
    }

    /// A missed block on an earlier, unreviewed day stays open, so that
    /// day's review still sees the miss (`Todo.complete`).
    @Test func completeTaskLeavesAMissedBlockOpenForItsReview() async throws {
        let todo = store.todo("Write report")
        let missed = store.block(todo, day: -1)
        try store.context.save()

        let completed = try await actions().completeTask(id: todo.id)

        #expect(todo.completedAt == store.now)
        #expect(missed.isOpen)
        #expect(completed.tickedOn == nil)
    }

    /// Later days have no checkbox. At 00:30 the new calendar date is a later
    /// day than the Timeline's.
    @Test(arguments: [(0, 12, 0, 2), (1, 0, 30, 1)])
    func aTaskPlannedOnALaterDayIsRefusedNamingTheDay(offset: Int, hour: Int, minute: Int, plannedOffset: Int) async throws {
        let todo = store.todo("Write report")
        let block = store.block(todo, day: plannedOffset)
        try store.context.save()
        fakeNow.date = at(offset, hour, minute)
        let saves = SaveCounter(store.context)

        await #expect(throws: PlannerError.plannedLater("Write report", on: store.day(plannedOffset))) {
            try await actions().completeTask(id: todo.id)
        }
        #expect(block.isOpen)
        #expect(todo.completedAt == nil)
        #expect(saves.count == 0)
        #expect(!store.context.hasChanges)
    }

    @Test func completeTaskRefusesAClosedOrUnknownTask() async throws {
        let done = store.todo("Done", sortIndex: 0)
        done.completedAt = store.instant(-1)
        let dropped = store.todo("Dropped", sortIndex: 1)
        dropped.cancelledAt = store.instant(-1)
        try store.context.save()
        let saves = SaveCounter(store.context)
        let actions = actions()

        await #expect(throws: PlannerError.taskClosed("Done", done: true)) {
            try await actions.completeTask(id: done.id)
        }
        await #expect(throws: PlannerError.taskClosed("Dropped", done: false)) {
            try await actions.completeTask(id: dropped.id)
        }
        await #expect(throws: PlannerError.taskNotFound) {
            try await actions.completeTask(id: UUID())
        }
        #expect(done.completedAt == store.instant(-1))
        #expect(saves.count == 0)
    }

    /// Two open blocks on today (a plan from a stale store, #150): the first
    /// in the Timeline's order is ticked, the other left for the review.
    @Test func withTwoOpenBlocksTodayTheFirstInTheTimelinesOrderIsTicked() async throws {
        let todo = store.todo("Write report")
        let anytime = store.block(todo, day: 0, startMinute: nil)
        let afternoon = store.block(todo, day: 0, startMinute: 14 * 60)
        let morning = store.block(todo, day: 0, startMinute: 9 * 60)
        try store.context.save()

        _ = try await actions().completeTask(id: todo.id)

        #expect(morning.outcome == .done)
        #expect(afternoon.isOpen)
        #expect(anytime.isOpen)
    }

    /// A task can arrive in the import a write waits for.
    @Test func aTaskThatArrivesWhileTheImportHoldsIsCompleted() async throws {
        let id = UUID()
        var polls = 0
        let actions = actions(isImportHolding: { polls < 2 }, sleep: { [store] _ in
            polls += 1
            if polls == 1 {
                let todo = Todo(title: "From iCloud", backlogSortIndex: 0)
                todo.id = id
                store.context.insert(todo)
                store.block(todo, day: 0)
                try store.context.save()
            }
        })

        let completed = try await actions.completeTask(id: id)

        #expect(polls == 2)
        #expect(completed.task.title == "From iCloud")
        #expect(completed.tickedOn == store.day(0))
    }

    @Test func completeTaskSaysWhatItDidAndWhyItRefused() async throws {
        let planned = store.todo("Write report", sortIndex: 0)
        store.block(planned, day: 0)
        let inbox = store.todo("Call the bank", sortIndex: 1)
        try store.context.save()
        let actions = actions()
        func said(_ completed: CompletedTask) -> String {
            String(localized: completed.spokenConfirmation(
                today: clock.today, locale: Self.english, calendar: .localGregorian
            ))
        }

        let ticked = try await actions.completeTask(id: planned.id)
        let completed = try await actions.completeTask(id: inbox.id)

        #expect(said(ticked) == "Ticked off “Write report” on Sunday 29 March.")
        #expect(said(completed) == "Completed “Call the bank”.")
        let tuesday = SpokenDay.name(store.day(2))
        #expect(String(localized: PlannerError.plannedLater("Write report", on: store.day(2)).localizedStringResource)
            == "“Write report” is planned for \(tuesday), so it can't be ticked off yet. You can tick it off that day.")
    }

    /// At 00:30 the block ticked off is the evening's: "on Sunday 29 March"
    /// would sound like a tick dated back to yesterday.
    @Test func afterMidnightCompleteTaskSaysWhosePlanTheTaskWasIn() async throws {
        let todo = store.todo("Write report")
        store.block(todo, day: 0, startMinute: 21 * 60)
        try store.context.save()
        fakeNow.date = at(1, 0, 30)

        let ticked = try await actions().completeTask(id: todo.id)

        #expect(ticked.tickedOn == store.day(0))
        let said = ticked.spokenConfirmation(today: clock.today, locale: Self.english, calendar: .localGregorian)
        #expect(String(localized: said) == "Ticked off “Write report” in Sunday's plan.")
    }
}

/// An Add Task whose save throws, on a real read-only store.
@Suite("Planner actions, save fails")
struct FailedPlannerActionsTests {
    @Test func aFailedAddTaskThrowsNotSavedAndTheBacklogLeavesItOut() async throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Seed", backlogSortIndex: 0)) }
        defer { store.remove() }
        let actions = PlannerActions(
            context: store.context, clock: DayClock(notificationCenter: NotificationCenter()),
            isImportHolding: { false }
        )

        await #expect(throws: PlannerError.notSaved) {
            try await actions.addTask(title: "New", estimateMinutes: 30, notes: "Notes")
        }
        // The first fetch after a failed save still returns the insert
        // (`FailedCaptureTests`): the read leaves it out anyway.
        let titles = try actions.backlog(limit: nil).tasks.map(\.title)
        #expect(titles == ["Seed"])
    }

    @Test func aFailedPlanTaskThrowsNotSavedAndLeavesTheTaskInTheBacklog() async throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Seed", backlogSortIndex: 0)) }
        defer { store.remove() }
        let actions = PlannerActions(
            context: store.context, clock: DayClock(notificationCenter: NotificationCenter()),
            isImportHolding: { false }
        )
        let id = try #require(try actions.backlog(limit: nil).tasks.first?.id)

        await #expect(throws: PlannerError.notSaved) {
            try await actions.planTask(id: id, on: nil, startMinute: nil, minutes: 30)
        }
        let backlog = try actions.backlog(limit: nil).tasks
        #expect(backlog.map(\.title) == ["Seed"])
        #expect(backlog.map(\.estimateMinutes) == [nil])
    }

    /// The completion stays pending in memory after a failed save: a retry
    /// tries the save again rather than calling the task already done. A
    /// task done before still says so.
    @Test func aFailedCompleteTaskThrowsNotSavedAgainOnARetry() async throws {
        let store = try ReadOnlyStore {
            $0.insert(Todo(title: "Seed", backlogSortIndex: 0))
            let done = Todo(title: "Done", backlogSortIndex: 1)
            done.completedAt = .now
            $0.insert(done)
        }
        defer { store.remove() }
        let actions = PlannerActions(
            context: store.context, clock: DayClock(notificationCenter: NotificationCenter()),
            isImportHolding: { false }
        )
        let todos = try store.fetch(FetchDescriptor<Todo>())
        let seed = try #require(todos.first { $0.title == "Seed" })
        let done = try #require(todos.first { $0.title == "Done" })

        await #expect(throws: PlannerError.notSaved) {
            try await actions.completeTask(id: seed.id)
        }
        await #expect(throws: PlannerError.notSaved) {
            try await actions.completeTask(id: seed.id)
        }
        await #expect(throws: PlannerError.taskClosed("Done", done: true)) {
            try await actions.completeTask(id: done.id)
        }
    }

    // Value: protects=a failed tick of today's block stays pending, so Siri's retry retries the save; fails_when=block branch stops recording the pending completion and retry says "already done"; why_new=existing retry test covers only the backlog branch; seam=none; no_claim=retry success path (store stays read-only)
    @Test func aFailedTickOfTodaysBlockThrowsNotSavedAgainOnARetry() async throws {
        let clock = DayClock(notificationCenter: NotificationCenter())
        let today = clock.timelineToday
        let store = try ReadOnlyStore {
            let todo = Todo(title: "Seed", backlogSortIndex: 0)
            $0.insert(todo)
            $0.insert(Block(todo: todo, day: today, startMinute: nil, plannedMinutes: 30))
        }
        defer { store.remove() }
        let actions = PlannerActions(context: store.context, clock: clock, isImportHolding: { false })
        let seed = try #require(try store.fetch(FetchDescriptor<Todo>()).first)

        await #expect(throws: PlannerError.notSaved) {
            try await actions.completeTask(id: seed.id)
        }
        await #expect(throws: PlannerError.notSaved) {
            try await actions.completeTask(id: seed.id)
        }
    }

    /// A completion whose save failed is retried only while the task still
    /// reads as done: once it's undone in the app (here cancelled instead),
    /// a retry is a fresh Complete, never a reported success.
    @Test func aRetryOfAFailedCompletionUndoneMeanwhileIsAFreshComplete() async throws {
        let store = try ReadOnlyStore { $0.insert(Todo(title: "Seed", backlogSortIndex: 0)) }
        defer { store.remove() }
        let actions = PlannerActions(
            context: store.context, clock: DayClock(notificationCenter: NotificationCenter()),
            isImportHolding: { false }
        )
        let seed = try #require(try store.fetch(FetchDescriptor<Todo>()).first)
        await #expect(throws: PlannerError.notSaved) {
            try await actions.completeTask(id: seed.id)
        }

        seed.completedAt = nil
        seed.cancelledAt = .now

        await #expect(throws: PlannerError.taskClosed("Seed", done: false)) {
            try await actions.completeTask(id: seed.id)
        }
    }

    // Value: protects=once any later save has stored a completion whose own save failed, "Complete X" says it's already done; fails_when=the pending completion outlives that save, so Siri confirms again and names the old day (#193); why_new=the retry tests above never save; seam=none (a pending insert the store refuses fails every save); no_claim=a retry whose own save succeeds
    @Test(arguments: [false, true]) func aFailedCompletionStoredByALaterSaveIsAlreadyDone(planned: Bool) async throws {
        let clock = DayClock(notificationCenter: NotificationCenter())
        let today = clock.timelineToday
        let store = try InsertRefusingStore(refusing: "ZCHECKLISTTEMPLATE") {
            let todo = Todo(title: "Seed", backlogSortIndex: 0)
            $0.insert(todo)
            if planned { $0.insert(Block(todo: todo, day: today, startMinute: nil, plannedMinutes: 30)) }
        }
        defer { store.remove() }
        let actions = PlannerActions(context: store.context, clock: clock, isImportHolding: { false })
        let seed = try #require(try store.context.fetch(FetchDescriptor<Todo>()).first)
        store.context.insert(ChecklistTemplate(name: "Refused"))
        await #expect(throws: PlannerError.notSaved) {
            try await actions.completeTask(id: seed.id)
        }

        try store.acceptInserts()
        try store.context.save()

        await #expect(throws: PlannerError.taskClosed("Seed", done: true)) {
            try await actions.completeTask(id: seed.id)
        }
    }

    /// A retry whose save then works says what the first try did: a tick
    /// belongs to the day it was made on, even when the retry comes the next
    /// morning; a backlog task was in no day's plan.
    // Value: protects=a retried Complete Task answers with the day of the original tick and stores that tick; fails_when=the retry reports the Timeline's day now, or ticks again; why_new=the retry tests above never save (#193); seam=none (a file-backed store that refuses saves, then takes them); no_claim=a real disk-full
    @Test(arguments: [false, true]) func aRetriedCompletionThatSavesSaysTheDayItWasTickedOn(planned: Bool) async throws {
        let evening = Calendar.localGregorian.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 21))!
        let fakeNow = PlannerActionsTests.FakeNow(evening)
        let clock = DayClock(now: { fakeNow.date }, dayStartHour: { 6 }, notificationCenter: NotificationCenter())
        let day = clock.timelineToday
        let store = try FaultyStore {
            let todo = Todo(title: "Seed", backlogSortIndex: 0)
            $0.insert(todo)
            if planned { $0.insert(Block(todo: todo, day: day, startMinute: nil, plannedMinutes: 30)) }
        }
        defer { store.remove() }
        let actions = PlannerActions(
            context: store.context, clock: clock, isImportHolding: { false }, settings: { PlannerActionsTests.settings }
        )
        let id = try #require(try store.fetch(FetchDescriptor<Todo>()).first?.id)
        try store.refuseSaves()
        await #expect(throws: PlannerError.notSaved) { try await actions.completeTask(id: id) }

        try store.acceptSaves()
        fakeNow.date = evening.addingTimeInterval(12 * 3600)
        let completed = try await actions.completeTask(id: id)

        #expect(clock.timelineToday == day.next)
        #expect(completed.tickedOn == (planned ? day : nil))
        #expect(completed.task.status == .done)
        let fresh = ModelContext(store.container)
        #expect(try fresh.fetch(FetchDescriptor<Todo>()).map(\.completedAt) == [evening])
        #expect(try fresh.fetch(FetchDescriptor<Block>()).map(\.outcome) == (planned ? [.done] : []))
        await #expect(throws: PlannerError.taskClosed("Seed", done: true)) { try await actions.completeTask(id: id) }
    }
}
