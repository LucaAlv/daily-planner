import os
import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(DayClock.self) private var clock
    // Optional: nil (previews, `RootView`'s preview) means no events and no prompt.
    @Environment(CalendarEventStore.self) private var calendarEvents: CalendarEventStore?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart
    @AppStorage(TimelineHours.endKey) private var endHour = TimelineHours.defaultEnd
    /// The task a tapped block opened, pushed on Today's stack.
    @State private var openedTodo: Todo?
    /// The block that opened it, for the detail's Move to Anytime.
    @State private var openedBlockID: UUID?
    /// The block that just landed in the strip, which scrolls to it.
    @State private var landingID: UUID?
    /// A timeline block held over the strip, which lights for it.
    @State private var liftedOverStrip: TimelineDrop.Ghost?
    /// The block Move to Timeline just placed, which the timeline scrolls to.
    @State private var revealedID: UUID?
    #if os(iOS)
    @State private var showsSettings = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Today")

    private var editing: BlockEditing {
        BlockEditing(context: modelContext, reduceMotion: reduceMotion, logger: Self.logger)
    }

    var body: some View {
        // Today's blocks only, from a predicate rebuilt whenever `clock.today`
        // changes, so it follows midnight.
        BlockQuery(Block.onDay(clock.today)) { dayBlocks in
            content(dayBlocks)
        }
    }

    @ViewBuilder
    private func content(_ dayBlocks: [Block]) -> some View {
        let blocks = Block.timeline(on: clock.today, from: dayBlocks)
        let anytime = Block.anytime(on: clock.today, from: dayBlocks)
        // Widened so a block outside the Settings range is never hidden.
        let settings = TimelineHours(start: startHour, end: endHour)
        let hours = settings.widened(toFit: blocks.compactMap(\.minuteSpan))
        // Fetched here, not in `.task`: an all-day row arriving after the first
        // layout would push the now-line down after the scroll to now.
        let dayEvents = DayEvents(events: calendarEvents?.events(on: clock.today) ?? [], on: clock.today)
        // A stack, not `.safeAreaInset`: over a scroll view that reaches the nav
        // bar, iOS 26 draws the title under the content, so the inset's bar blurs
        // it, and the grid scrolls up between the title and the inset. Here the
        // grid ends at the inset.
        VStack(spacing: 0) {
            if pinsTitle || !dayEvents.allDay.isEmpty || !anytime.isEmpty {
                VStack(spacing: 0) {
                    if pinsTitle { pinnedTitle }
                    if !dayEvents.allDay.isEmpty { AllDayEventsRow(events: dayEvents.allDay, opensEvents: true) }
                    if !anytime.isEmpty {
                        // Every minute, so Move to Timeline follows the clock.
                        TimelineView(.everyMinute) { _ in
                            AnytimeStrip(
                                blocks: anytime, landing: landingID, lifted: liftedOverStrip,
                                actions: AnytimeStrip.Actions(
                                    toggle: { editing.toggle($0, at: clock.currentDate) },
                                    open: open,
                                    moveToTimeline: MoveToTimeline(
                                        start: { timelineStart(for: $0, hours: hours, blocks: blocks, events: dayEvents) },
                                        perform: { block in
                                            guard let start = timelineStart(
                                                for: block, hours: hours, blocks: blocks, events: dayEvents
                                            ) else { return nil }
                                            let result = editing.makeTimed(block, at: start)
                                            if result.changed { revealedID = block.id }
                                            return (start, result)
                                        },
                                        busy: dayEvents.busyTimed
                                    )
                                )
                            )
                        }
                    }
                }
                .background(.bar)
                .overlay(alignment: .bottom) { Divider() }
            }
            TimelineView(.everyMinute) { _ in
                // `clock.currentDate`, not the context's date, so a fixed preview
                // clock agrees with `clock.today`.
                let nowMinute = TimelineGeometry.minuteIfToday(now: clock.currentDate, today: clock.today)
                let missed = Block.firstMissed(in: blocks, nowMinute: nowMinute)
                DayTimeline(
                    day: clock.today, hours: hours, settings: settings, blocks: blocks, events: dayEvents.timed,
                    nowMinute: nowMinute,
                    onToggle: { editing.toggle($0, at: clock.currentDate) },
                    onMove: editing.move, onResize: editing.resize, onOpen: open,
                    // The strip takes a dragged block only while it shows;
                    // empty, it's hidden, and there's nothing to drop on.
                    anytimeMove: AnytimeMove(
                        perform: moveToAnytime, onHover: anytime.isEmpty ? nil : { liftedOverStrip = $0 }
                    ),
                    opensEvents: true,
                    revealing: $revealedID
                )
                .environment(\.blockMoveTipAnchor, BlockMoveTipAnchor(blockID: showsMoveTip ? missed?.id : nil))
                .onChange(of: missed != nil, initial: true) { _, hasMissed in
                    BlockMoveTip.todayHasMissedBlock = hasMissed
                }
            }
            .overlay {
                // An all-day event doesn't plan the day, and a timed one outside
                // the hour range draws nothing, so neither hides the hint.
                if blocks.isEmpty, anytime.isEmpty, !EventLane(events: dayEvents.timed, hours: hours).isReserved {
                    EmptyDayMessage()
                }
            }
        }
        // Keyed by the todo, so a second open never reuses the first's drafts.
        .navigationDestination(item: $openedTodo) { todo in
            TodoDetailView(todo: todo, blockActions: detailAction(in: dayBlocks).map { [$0] } ?? []).id(todo.persistentModelID)
        }
        // The timeline's `onHover` is nil once the strip is empty, so a block
        // held over the strip as its last row went can't report leaving it.
        .onChange(of: anytime.isEmpty) { _, isEmpty in
            if isEmpty { liftedOverStrip = nil }
        }
        // Closed at midnight: it was opened from a block that's now
        // yesterday's, which Today no longer shows or acts on.
        .onChange(of: clock.today) { openedTodo = nil }
        .navigationTitle("Today")
        // The day comes only from `clock.today`, so it rolls over at midnight.
        // Weekday, day and month, as on Plan.
        .navigationSubtitle(clock.today.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        #if os(iOS)
        // Inline on iPhone, with the date under it: the timeline is the
        // screen, so the title doesn't take a row of its own. A large title
        // also switched to inline and back as the rows above the grid came
        // and went (the grid then reached the bar or not), and mid-switch it
        // ran under the Settings button. On iPad the floating tab bar holds
        // the bar's centre, where the inline title and date go unseen, so
        // they're repeated above the grid (`pinnedTitle`), as Review does.
        // Not the system large title: with no rows above the grid, the scroll
        // to now collapsed it into the bar, taking the title out of sight.
        .navigationBarTitleDisplayMode(.inline)
        // Here because the hour range is Today's; the Mac has a Settings window.
        // Leading, so the timeline's Now button can come and go without
        // moving it.
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Settings", systemImage: "gearshape") { showsSettings = true }
            }
        }
        .sheet(isPresented: $showsSettings) { SettingsSheet() }
        #endif
    }

    /// iPad: the title and date as a row above the grid, which never
    /// scrolls, since the bar's own title sits under the floating tab bar.
    private var pinsTitle: Bool {
        #if os(iOS)
        sizeClass == .regular
        #else
        false
        #endif
    }

    private var pinnedTitle: some View {
        VStack(alignment: .leading, spacing: Spacing.half) {
            Text("Today")
                .font(TypeScale.largeTitle)
                .accessibilityAddTraits(.isHeader)
            Text(clock.today.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(TypeScale.subhead)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.s)
    }

    /// The move-and-resize tip describes gestures; VoiceOver and Switch
    /// Control users move and resize with the blocks' actions instead, and
    /// the tip would only be one more stop in their way through the timeline.
    private var showsMoveTip: Bool { !voiceOver && !switchControl }

    private func open(_ block: Block) {
        openedBlockID = block.id
        openedTodo = block.todo
    }

    /// "Move to Anytime" for the open timed block the detail was opened from:
    /// on iPhone and iPad a timeline block has no menu, since its long press
    /// lifts it. Gone once it's anytime; the detail stays open.
    private func detailAction(in dayBlocks: [Block]) -> TodoDetailView.BlockAction? {
        guard let block = dayBlocks.first(where: { $0.id == openedBlockID }), block.isReschedulable else { return nil }
        return TodoDetailView.BlockAction(title: "Move to Anytime") {
            let name = block.todo?.title ?? ""
            if let message = moveToAnytime(block).announcement("\(name) moved to anytime") { announceEdit(message) }
        }
    }

    /// Sends an open timed block to the strip, which shows it landing.
    private func moveToAnytime(_ block: Block) -> EditResult {
        guard TimelineGeometry.minuteIfToday(now: clock.currentDate, today: clock.today) != nil else {
            Self.logger.debug("Move to Anytime refused: the clock hasn't caught up with midnight")
            return .unchanged
        }
        let result = editing.makeAnytime(block)
        if result.changed { landingID = block.id }
        return result
    }

    /// Where Move to Timeline puts an anytime block: after the later of the
    /// day's last block and now, past busy events where it can (as Add to …
    /// on Plan), or nil when it wouldn't fit before midnight.
    private func timelineStart(for block: Block, hours: TimelineHours, blocks: [Block], events: DayEvents) -> Int? {
        guard let nowMinute = TimelineGeometry.minuteIfToday(now: clock.currentDate, today: clock.today) else {
            return nil
        }
        return BlockDrag.appendedStartIfFits(
            after: blocks.compactMap(\.minuteSpan), avoiding: events.busy, minutes: block.plannedMinutes,
            hours: hours, earliest: BlockDrag.firstLine(atOrAfter: nowMinute)
        )
    }
}

// MARK: - Previews

#if DEBUG
/// Today over an in-memory store with `blocks` on `day`, at a fixed time.
private struct TodayPreview: View {
    typealias Sample = (title: String, start: Int?, minutes: Int, outcome: Block.Outcome?)

    let container: ModelContainer
    let clock: DayClock
    let defaults: UserDefaults
    /// Nil without events, like a Today with no store.
    let calendarEvents: CalendarEventStore?

    init(
        day: DateComponents = DateComponents(year: 2026, month: 10, day: 30),
        hour: Int, minute: Int = 0, hours: TimelineHours = .default, blocks: [Sample],
        decorate: ([Todo]) -> Void = { _ in },
        events: (Date) -> [CalendarEvent] = { _ in [] }
    ) {
        var components = day
        components.hour = hour
        components.minute = minute
        let now = Calendar.current.date(from: components)!
        container = try! ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        var todos: [Todo] = []
        for sample in blocks {
            let todo = Todo(title: sample.title)
            container.mainContext.insert(todo)
            let block = Block(todo: todo, day: now, startMinute: sample.start, plannedMinutes: sample.minutes)
            container.mainContext.insert(block)
            if sample.outcome == .done { block.markDone(at: now) } else { block.outcome = sample.outcome }
            todos.append(todo)
        }
        decorate(todos)
        let samples = events(now)
        calendarEvents = samples.isEmpty ? nil : CalendarEventStore(fixedEvents: samples)
        clock = DayClock(now: { now })
        defaults = UserDefaults(suiteName: "TodayPreview.\(hours.start)-\(hours.end)")!
        defaults.set(hours.start, forKey: TimelineHours.startKey)
        defaults.set(hours.end, forKey: TimelineHours.endKey)
    }

    var body: some View {
        NavigationStack { TodayView() }
            .environment(clock)
            .environment(calendarEvents)
            .modelContainer(container)
            .defaultAppStorage(defaults)
    }

    /// Missed, done, current and upcoming around 14:10.
    static let pastAndDone: [Sample] = [
        ("Morning run", 7 * 60, 45, .done),
        ("Write weekly review", 13 * 60, 45, nil),
        ("Call the bank", 13 * 60 + 15, 30, nil),
        ("Gym", 13 * 60 + 45, 45, .done),
        ("Draft proposal", 14 * 60, 90, nil),
        ("Groceries", 16 * 60, 30, nil),
    ]

    /// Anytime rows in backlog order, so they read top to bottom. The
    /// strip stops at three rows (two on iPhone), or fewer at accessibility
    /// sizes.
    static let anytimeRows: [Sample] = [
        ("Buy stamps", nil, 15, nil),
        ("Read a chapter", nil, 30, .done),
        ("Call the plumber", nil, 60, nil),
    ]

    /// More than the strip shows at any size. The zero-length row must read "1m".
    static let anytimeOverflow: [Sample] = anytimeRows + [
        ("Renew library card", nil, 15, nil),
        ("Corrupt row", nil, 0, nil),
        ("Book a long train journey somewhere with a very long title indeed", nil, 150, nil),
    ]

    /// A meeting overlapping `pastAndDone`, a free lunch and an all-day event.
    static func sampleEvents(_ now: Date) -> [CalendarEvent] {
        [
            SampleEvents.event("Team sync", on: now, start: 13 * 60 + 30, minutes: 60),
            SampleEvents.event("Lunch with Sam", calendar: SampleEvents.home, on: now, start: 12 * 60, minutes: 60, availability: .free),
            SampleEvents.allDayEvent("Founders' Day", calendar: SampleEvents.holidays, on: now),
        ]
    }
}

// Must show Friday, 30 October 2026 at 14:10.
#Preview("Past and done") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone)
}

#Preview("Past and done, dark") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone)
        .preferredColorScheme(.dark)
}

#Preview("Past and done, xxxLarge") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone)
        .dynamicTypeSize(.xxxLarge)
}

#Preview("Past and done, accessibility1") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone)
        .dynamicTypeSize(.accessibility1)
}

/// A three-way overlap, two touching blocks sharing a column, and a chain.
#Preview("Overlaps") {
    TodayPreview(hour: 8, blocks: [
        ("Standup", 9 * 60, 90, nil),
        ("Review PR", 9 * 60 + 15, 60, nil),
        ("Reply to email", 9 * 60 + 30, 30, nil),
        ("Lunch", 12 * 60, 30, nil),
        ("Walk", 12 * 60 + 30, 30, nil),
        ("Design sync", 14 * 60, 60, nil),
        ("Write notes", 14 * 60 + 30, 60, nil),
        ("Plan sprint", 15 * 60, 60, nil),
    ])
}

/// 15-minute titles must be unclipped, and four columns degrade to checkboxes.
#Preview("Short blocks") {
    TodayPreview(hour: 8, blocks: [
        ("Water the plants", 9 * 60, 15, nil),
        ("Take out the trash", 9 * 60 + 15, 15, .done),
        ("Stretch", 9 * 60 + 30, 20, nil),
        ("Pay rent", 10 * 60, 15, nil),
        ("Call mum", 10 * 60, 15, nil),
        ("Book dentist", 10 * 60, 15, nil),
        ("Order filters", 10 * 60, 15, nil),
        ("Read", 11 * 60, 35, nil),
        ("Zero minutes", 11 * 60 + 45, 0, nil),
    ])
}

/// Settings say 9–17, but blocks at 8:30 and 16:45–17:15 widen it to 8–18.
#Preview("Edge of range") {
    TodayPreview(hour: 12, hours: TimelineHours(start: 9, end: 17), blocks: [
        ("Early swim", 8 * 60 + 30, 45, nil),
        ("Wrap up", 16 * 60 + 45, 30, nil),
    ])
}

/// Hold and drag to try moving and resizing: a short block (no touch resize
/// zone), a long one, a missed one that turns blue past now, and a done one
/// that doesn't lift.
#Preview("Drag") {
    TodayPreview(hour: 14, minute: 10, blocks: [
        ("Water the plants", 9 * 60, 15, nil),
        ("Write weekly review", 12 * 60, 60, nil),
        ("Gym", 13 * 60, 45, .done),
        ("Draft proposal", 15 * 60, 120, nil),
    ])
}

/// Tap "Draft proposal" to push its detail, with notes and a checklist.
#Preview("Open task") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone) { todos in
        guard let todo = todos.first(where: { $0.title == "Draft proposal" }),
              let context = todo.modelContext
        else { return }
        todo.notes = "Send to the team before the Friday review."
        for title in ["Outline the sections", "Write the budget", "Ask Sam for feedback"] {
            todo.addChecklistItem(title: title, in: context)
        }
        todo.sortedChecklist.first?.isDone = true
    }
}

#Preview("Events") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone, events: TodayPreview.sampleEvents)
}

#Preview("Events, dark") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone, events: TodayPreview.sampleEvents)
        .preferredColorScheme(.dark)
}

#Preview("Events, accessibility1") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone, events: TodayPreview.sampleEvents)
        .dynamicTypeSize(.accessibility1)
}

/// Clipped at midnight, but its times still read 10:00 PM – 1:00 AM.
#Preview("Event across midnight") {
    TodayPreview(hour: 21, blocks: [], events: { now in
        [SampleEvents.event("Night flight", on: now, start: 22 * 60, minutes: 180)]
    })
}

/// A 9–17 event takes the lane, so the blocks keep their columns.
#Preview("Long event") {
    TodayPreview(hour: 11, blocks: [
        ("Standup", 9 * 60, 30, .done),
        ("Write weekly review", 10 * 60, 60, nil),
        ("Draft proposal", 13 * 60, 90, nil),
    ], events: { now in
        [SampleEvents.event("Work", on: now, start: 9 * 60, minutes: 8 * 60)]
    })
}

/// Timed events on the grid, so no empty message.
#Preview("Events only") {
    TodayPreview(hour: 14, minute: 10, blocks: [], events: TodayPreview.sampleEvents)
}

/// An all-day event doesn't plan the day, so the empty message stays.
#Preview("All-day only") {
    TodayPreview(hour: 14, minute: 10, blocks: [], events: { now in
        [SampleEvents.allDayEvent("Founders' Day", calendar: SampleEvents.holidays, on: now)]
    })
}

/// More than one line holds: the row shows "+n" and expands to all of them.
#Preview("Many all-day events") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone, events: { now in
        ["Founders' Day", "Team offsite", "Sam's visit", "Book fair"].map { SampleEvents.allDayEvent($0, on: now) }
    })
}

#Preview("Anytime") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone + TodayPreview.anytimeRows)
}

#Preview("Anytime, dark") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone + TodayPreview.anytimeRows)
        .preferredColorScheme(.dark)
}

#Preview("Anytime, accessibility1") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone + TodayPreview.anytimeRows)
        .dynamicTypeSize(.accessibility1)
}

/// Stops at three and a half rows (two and a half on iPhone), fades the cut-off
/// row and scrolls; the grid still scrolls on its own.
#Preview("Anytime overflow") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone + TodayPreview.anytimeOverflow)
}

/// The anytime rows are the day's plan, so no empty message.
#Preview("Anytime only") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.anytimeRows)
}

/// Both rows of the inset at their caps: the most they take from the grid.
#Preview("All-day and Anytime overflow") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone + TodayPreview.anytimeOverflow, events: { now in
        ["Founders' Day", "Team offsite", "Sam's visit", "Book fair"].map { SampleEvents.allDayEvent($0, on: now) }
    })
}

/// The same at the largest size the timeline scales to.
#Preview("All-day and Anytime overflow, accessibility1") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone + TodayPreview.anytimeOverflow, events: { now in
        ["Founders' Day", "Team offsite", "Sam's visit", "Book fair"].map { SampleEvents.allDayEvent($0, on: now) }
    })
    .dynamicTypeSize(.accessibility1)
}

#Preview("Empty day") {
    TodayPreview(hour: 14, minute: 10, blocks: [])
}

// The subtitle must show Sunday, 29 March 2026 (the EU DST day), proving the
// date comes from `DayClock` and not from the system clock.
#Preview("Fixed day") {
    TodayPreview(day: DateComponents(year: 2026, month: 3, day: 29), hour: 12, blocks: TodayPreview.pastAndDone)
}
#endif
