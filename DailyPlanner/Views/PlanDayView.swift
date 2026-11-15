import os
import SwiftData
import SwiftUI

/// Step 2 of the Plan tab: the backlog beside the planned day's timeline (today
/// or tomorrow), which sits under a capacity bar. Dragging a task onto the
/// timeline plans it, asking for an estimate if it has none. Blocks move and
/// resize as on Today, and an open one that hasn't started can be taken off the
/// plan again. The title and subtitle are `PlanView`'s.
///
/// On today the timeline also shows the now-line, missed blocks and today's
/// calendar events, new blocks start no earlier than now, and the capacity bar
/// counts what's left of the day. Still no checkboxes: Plan is for planning,
/// Today is for doing.
struct PlanDayView: View {
    /// The day planned: `clock.today` or `clock.tomorrow`.
    let day: Date

    /// A task waiting on its estimate prompt, and where it will go.
    private struct PendingDrop: Identifiable {
        let todo: Todo
        /// The unsnapped drop minute; nil appends after the day's last block.
        let minute: Double?
        let day: Date
        /// The length the waiting ghost draws, which follows the prompt.
        var minutes = PlanStyle.unknownEstimateGhostMinutes
        var id: UUID { todo.id }
    }

    @Environment(DayClock.self) private var clock
    @Environment(CalendarEventStore.self) private var calendarEvents: CalendarEventStore?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart
    @AppStorage(TimelineHours.endKey) private var endHour = TimelineHours.defaultEnd
    // All blocks, filtered in Swift: a dated predicate would freeze at init
    // and miss midnight.
    @Query private var allBlocks: [Block]
    @Query(Todo.openDescriptor) private var openTodos: [Todo]

    /// The task being dragged. A cancelled drag reports nothing, so it stays
    /// until the next drag or drop; nothing but the hover ghost reads it.
    @State private var dragged: TimelineDrop.Ghost?
    @State private var pendingDrop: PendingDrop?
    /// Counts planned tasks, for the drop haptic.
    @State private var planned = 0
    @ScaledMetric private var backlogWidth = PlanStyle.backlogWidth
    #if os(iOS)
    @State private var drawerDetent = PlanDrawerDetent.medium
    /// Where a drag's collapse found the drawer, to go back after the drop.
    @State private var detentBeforeDrag: PlanDrawerDetent?
    @State private var paneHeight: CGFloat = 0
    @ScaledMetric(relativeTo: .headline) private var drawerPeekHeight = PlanStyle.drawerPeekHeight
    #endif

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Plan")

    private var editing: BlockEditing {
        BlockEditing(context: modelContext, reduceMotion: reduceMotion, logger: Self.logger)
    }

    private var settings: TimelineHours {
        TimelineHours(start: startHour, end: endHour)
    }

    private var backlog: [Todo] {
        Todo.backlog(from: openTodos, today: clock.today)
    }

    private var isToday: Bool { day == clock.today }

    /// "Today" or "Tomorrow", for the menu items.
    private var dayName: String { isToday ? "Today" : "Tomorrow" }

    /// Now's minute on today, else nil. Read inside a `TimelineView` to redraw.
    private var nowMinute: Int? {
        isToday ? TimelineGeometry.minuteIfToday(now: clock.currentDate, today: clock.today) : nil
    }

    var body: some View {
        layout
            .sheet(item: $pendingDrop, onDismiss: restoreDrawer) { drop in
                EstimatePrompt(
                    title: drop.todo.title,
                    onChange: { pendingDrop?.minutes = $0 },
                    onConfirm: { minutes in
                        place(drop.todo, atMinute: drop.minute, on: drop.day, minutes: minutes)
                        pendingDrop = nil
                    },
                    onCancel: { pendingDrop = nil }
                )
            }
            // A prompt for a day that's now in the past can't land; one for
            // tomorrow at 23:59 is today's at 00:00, which can still be planned.
            .onChange(of: clock.today) { _, today in
                if let drop = pendingDrop, drop.day < today { pendingDrop = nil }
            }
            #if os(iOS)
            .sensoryFeedback(.impact(weight: .light), trigger: planned)
            #endif
    }

    /// The pane beside the timeline when there's room, a drawer over it when not.
    @ViewBuilder private var layout: some View {
        #if os(iOS)
        if sizeClass == .compact {
            VStack(spacing: 0) {
                allDayRow
                capacityBar
                // Ends at the peeking drawer's top rather than running under it,
                // so a drag's auto-scroll zone at the bottom edge stays exposed.
                timeline
                    .padding(.bottom, drawerPeekHeight)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paneHeight = $0 }
                    .overlay(alignment: .bottom) {
                        PlanDrawer(
                            detent: $drawerDetent, taskCount: backlog.count,
                            paneHeight: paneHeight, peekHeight: drawerPeekHeight,
                            onUserMove: { detentBeforeDrag = nil }
                        ) { backlogList }
                    }
            }
            .onAppear { if backlog.isEmpty { drawerDetent = .peek } }
            // Follows the backlog too: the tab outlives a visit, so tasks captured
            // after an empty first look would otherwise stay hidden at peek.
            .onChange(of: backlog.isEmpty) { _, isEmpty in
                detentBeforeDrag = nil
                withAnimation(PlanStyle.drawerAnimation(reduceMotion: reduceMotion)) {
                    drawerDetent = isEmpty ? .peek : .medium
                }
            }
        } else {
            twoPanes
        }
        #else
        twoPanes
        #endif
    }

    private var twoPanes: some View {
        HStack(spacing: 0) {
            backlogList
                .frame(width: backlogWidth)
            Divider()
            VStack(spacing: 0) {
                allDayRow
                capacityBar
                timeline
            }
        }
    }

    private var backlogList: some View {
        PlanBacklogList(backlog: backlog, addTitle: "Add to \(dayName)", onDragStart: beginDrag, onAdd: add)
    }

    /// Today's events, read-only as on the Today tab. Tomorrow shows none yet:
    /// the store caches only today.
    private var dayEvents: DayEvents {
        DayEvents(events: isToday ? calendarEvents?.events(on: day) ?? [] : [], on: day)
    }

    @ViewBuilder private var allDayRow: some View {
        let allDay = dayEvents.allDay
        if !allDay.isEmpty {
            AllDayEventsRow(events: allDay)
                .background(.bar)
                .overlay(alignment: .bottom) { Divider() }
        }
    }

    /// Redrawn every minute on today, for the now-line and what's left of the
    /// day. Tomorrow has nothing that changes with the time.
    @ViewBuilder
    private func ticking<Content: View>(@ViewBuilder _ content: @escaping () -> Content) -> some View {
        if isToday {
            // `clock.currentDate`, not the context's date, so a fixed preview
            // clock agrees with `clock.today`.
            TimelineView(.everyMinute) { _ in content() }
        } else {
            content()
        }
    }

    private var capacityBar: some View {
        ticking {
            CapacityBar(capacity: capacity(nowMinute: nowMinute))
        }
    }

    /// On today, the planned time still ahead against the free time from now
    /// (D10). Otherwise everything committed, anytime blocks too: work the
    /// timeline doesn't draw.
    private func capacity(nowMinute: Int?) -> DayCapacity {
        if let nowMinute {
            return DayCapacity(
                planned: Block.remaining(on: day, nowMinute: nowMinute, from: allBlocks), hours: settings,
                from: nowMinute
            )
        }
        let committed = Block.committed(on: day, from: allBlocks)
        return DayCapacity(planned: committed.map(\.plannedMinutes), hours: settings)
    }

    // The bar is a sibling above the timeline rather than a safe-area inset on
    // it: the large title went blank behind an inset on the scroll view.
    private var timeline: some View {
        let blocks = Block.timeline(on: day, from: allBlocks)
        return ticking {
            let nowMinute = nowMinute
            DayTimeline(
                // No `onToggle`, so no checkboxes: ticking tomorrow's block
                // would complete the task early (R10), and Today is where
                // today's work is ticked.
                day: day, hours: drawnHours(blocks), blocks: blocks, events: dayEvents.timed, nowMinute: nowMinute,
                onMove: editing.move, onResize: editing.resize,
                removal: BlockRemoval(
                    title: "Remove from \(dayName)",
                    allows: { $0.isRemovableFromPlan(today: clock.today, now: clock.currentDate) },
                    perform: { editing.remove($0, today: clock.today, now: clock.currentDate) }
                ),
                drop: TimelineDrop(
                    hover: dragged,
                    pending: pendingDrop.map { drop in
                        let start = startMinute(atMinute: drop.minute, on: drop.day, minutes: drop.minutes)
                        return (TimelineDrop.Ghost(title: drop.todo.title, minutes: drop.minutes), start)
                    },
                    earliestStart: nowMinute.map(BlockDrag.firstLine(atOrAfter:)),
                    perform: handleDrop
                ),
                onBlockDrag: blockDragChanged
            )
        }
        .overlay {
            // By committed, not drawn, blocks: an anytime-only day is
            // planned, as the capacity bar says. Hidden behind today's events,
            // as on the Today tab, which it would otherwise run into.
            if Block.committed(on: day, from: allBlocks).isEmpty,
               !EventLane(events: dayEvents.timed, hours: drawnHours(blocks)).isReserved {
                EmptyPlanMessage(isToday: isToday)
            }
        }
    }

    /// Widened so a block outside the Settings range is never hidden; the
    /// capacity keeps the Settings range, so a stray block doesn't change it.
    private func drawnHours(_ blocks: [Block]) -> TimelineHours {
        settings.widened(toFit: blocks.compactMap(\.minuteSpan))
    }

    // MARK: Planning

    /// Idempotent: iPad calls a row's `onDrag` twice for one drag.
    private func beginDrag(_ todo: Todo) {
        dragged = TimelineDrop.Ghost(
            title: todo.title, minutes: todo.estimateMinutes ?? PlanStyle.unknownEstimateGhostMinutes
        )
        // A drag cancelled outside the timeline reports nothing, so the drawer
        // then stays down until pulled up.
        lowerDrawer()
    }

    /// A decoded drop. A stale id (foreign text, a task planned meanwhile), or a
    /// day that's no longer the one shown, is ignored.
    private func handleDrop(todoID: UUID, minute: Double, day: Date) {
        dragged = nil
        guard day == self.day, let todo = backlog.first(where: { $0.id == todoID }) else {
            restoreDrawer()
            return
        }
        schedule(todo, atMinute: minute, on: day)
    }

    /// "Add to Today" or "Add to Tomorrow": the path without a drag.
    private func add(_ todo: Todo) {
        schedule(todo, atMinute: nil, on: day)
    }

    private func schedule(_ todo: Todo, atMinute minute: Double?, on day: Date) {
        if let minutes = todo.estimateMinutes {
            place(todo, atMinute: minute, on: day, minutes: minutes)
        } else {
            pendingDrop = PendingDrop(todo: todo, minute: minute, day: day)
        }
    }

    /// One resolved length for the slot and the block. The start is clamped
    /// with it, so a long task dropped late still fits above the last hour.
    private func place(_ todo: Todo, atMinute minute: Double?, on day: Date, minutes: Int) {
        let start = startMinute(atMinute: minute, on: day, minutes: minutes)
        if editing.plan(todo, on: day, startMinute: start, minutes: minutes, today: clock.today) {
            planned += 1
        }
        restoreDrawer()
    }

    /// The grid line nearest a drop, or the first one after the day's last
    /// block and past busy events. On today, never before the first grid line
    /// after now (D7), as the drop delegate's hover ghost places it.
    private func startMinute(atMinute minute: Double?, on day: Date, minutes: Int) -> Int {
        let blocks = Block.timeline(on: day, from: allBlocks)
        let earliest = day == clock.today
            ? TimelineGeometry.minuteIfToday(now: clock.currentDate, today: clock.today)
                .map(BlockDrag.firstLine(atOrAfter:))
            : nil
        let bounds = BlockDrag.placementBounds(hours: drawnHours(blocks), earliest: earliest)
        if let minute {
            return BlockDrag.placedStart(atMinute: minute, minutes: minutes, bounds: bounds)
        }
        // plan-calendar-events D7: Add to … steps over the day's busy events.
        // The busy spans are of this call's `day` (a pending drop's), not `self.day`.
        let busy = DayEvents(events: calendarEvents?.events(on: day) ?? [], on: day).busy
        return BlockDrag.appendedStart(after: blocks.compactMap(\.minuteSpan), avoiding: busy, minutes: minutes, bounds: bounds)
    }

    /// Drops the drawer to peek for a drag, so the timeline shows, and keeps
    /// where it was for `restoreDrawer`.
    private func lowerDrawer() {
        #if os(iOS)
        guard sizeClass == .compact, drawerDetent != .peek else { return }
        detentBeforeDrag = drawerDetent
        withAnimation(PlanStyle.drawerAnimation(reduceMotion: reduceMotion)) { drawerDetent = .peek }
        #endif
    }

    /// A lifted block's ghost and the bottom auto-scroll zone would be under
    /// the medium drawer, so it goes down for the drag and back after it.
    private func blockDragChanged(_ lifted: Bool) {
        guard lifted else { return restoreDrawer() }
        #if os(iOS)
        // Already down: a detent left by a backlog drag cancelled outside the
        // timeline isn't this drag's to restore, so the drawer stays down.
        if drawerDetent == .peek { detentBeforeDrag = nil }
        #endif
        lowerDrawer()
    }

    private func restoreDrawer() {
        #if os(iOS)
        guard pendingDrop == nil, let detent = detentBeforeDrag else { return }
        detentBeforeDrag = nil
        withAnimation(PlanStyle.drawerAnimation(reduceMotion: reduceMotion)) { drawerDetent = detent }
        #endif
    }
}

/// Shown over the grid when the planned day has no committed blocks.
private struct EmptyPlanMessage: View {
    let isToday: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text(isToday ? "Nothing planned for today" : "Nothing planned for tomorrow")
                .font(PlanStyle.emptyTitleFont)
                .foregroundStyle(.secondary)
            Text("Drag a task from the backlog onto the timeline.")
                .font(PlanStyle.emptyHintFont)
                .foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.center)
        .padding()
        .allowsHitTesting(false)
    }
}

// MARK: - Previews

#if DEBUG
/// The plan over an in-memory store. By default Friday 30 October 2026 at
/// 20:00, planning tomorrow, Saturday 31 October; with `today`, the blocks and
/// the planned day are Friday itself, at `hour:minute`. `hours` is the
/// Settings range.
private struct PlanDayPreview: View {
    typealias Sample = (title: String, start: Int?, minutes: Int, outcome: Block.Outcome?)

    let container: ModelContainer
    let clock: DayClock
    let defaults: UserDefaults
    let calendarEvents: CalendarEventStore?
    let day: Date

    init(
        hours: TimelineHours = .default, today: Bool = false, hour: Int = 20, minute: Int = 0,
        blocks: [Sample], backlog: [(title: String, estimate: Int?)] = Self.backlog, events: Bool = false
    ) {
        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: hour, minute: minute))!
        let day = calendar.startOfDay(for: today ? now : calendar.date(byAdding: .day, value: 1, to: now)!)
        self.day = day
        container = try! ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        for sample in blocks {
            let todo = Todo(title: sample.title, estimateMinutes: sample.minutes)
            container.mainContext.insert(todo)
            let block = Block(todo: todo, day: day, startMinute: sample.start, plannedMinutes: sample.minutes)
            container.mainContext.insert(block)
            if sample.outcome == .done { block.markDone(at: now) } else { block.outcome = sample.outcome }
        }
        for (index, task) in backlog.enumerated() {
            container.mainContext.insert(
                Todo(title: task.title, estimateMinutes: task.estimate, backlogSortIndex: Double(index))
            )
        }
        clock = DayClock(now: { now })
        calendarEvents = events ? CalendarEventStore(fixedEvents: SampleEvents.events(now: now)) : nil
        defaults = UserDefaults(suiteName: "PlanDayPreview.\(hours.start)-\(hours.end)")!
        defaults.set(hours.start, forKey: TimelineHours.startKey)
        defaults.set(hours.end, forKey: TimelineHours.endKey)
    }

    var body: some View {
        NavigationStack {
            PlanDayView(day: day)
                .navigationTitle(day == clock.today ? "Today" : "Tomorrow")
                .navigationSubtitle(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        }
        .environment(clock)
        .environment(calendarEvents)
        .modelContainer(container)
        .defaultAppStorage(defaults)
    }

    static let backlog: [(title: String, estimate: Int?)] = [
        ("Renew passport", nil), ("Fix the bike light", 90), ("Read chapter 4", 30),
    ]

    /// 4h 45m planned of 18h free.
    static let planned: [Sample] = [
        ("Dentist", 9 * 60, 60, nil),
        ("Write the proposal", 10 * 60 + 30, 120, nil),
        ("Call the bank", 11 * 60, 30, nil),
        ("Groceries", 16 * 60, 45, nil),
        ("Water the plants", nil, 30, nil),
    ]
}

#Preview("Planned") {
    PlanDayPreview(blocks: PlanDayPreview.planned)
}

#Preview("Planned, dark") {
    PlanDayPreview(blocks: PlanDayPreview.planned)
        .preferredColorScheme(.dark)
}

#Preview("Planned, accessibility3") {
    PlanDayPreview(blocks: PlanDayPreview.planned)
        .dynamicTypeSize(.accessibility3)
}

#Preview("Empty") {
    PlanDayPreview(blocks: [])
}

/// A fresh install: nothing to plan, so the pane points at the Backlog tab.
#Preview("Empty backlog") {
    PlanDayPreview(blocks: [], backlog: [])
}

/// 9–17 is 8h free, and 11h are planned: the bar and label turn amber.
#Preview("Over capacity") {
    PlanDayPreview(hours: TimelineHours(start: 9, end: 17), blocks: [
        ("Workshop", 9 * 60, 240, nil),
        ("Write the proposal", 13 * 60, 180, nil),
        ("Taxes", 16 * 60, 120, nil),
        ("Water the plants", nil, 60, nil),
    ])
}

/// Hold and drag to move or resize; on the Mac, right-click a block for
/// Remove from Tomorrow. Tomorrow's blocks have no checkbox; one ticked
/// elsewhere (a synced device) keeps its slot and can't be removed.
#Preview("Edit") {
    PlanDayPreview(blocks: [
        ("Dentist", 9 * 60, 60, nil),
        ("Write the proposal", 11 * 60, 120, nil),
        ("Groceries", 15 * 60, 45, .done),
    ])
}

/// The morning gate's result: yesterday's 07:00 run carried to today keeps
/// its time, so at 08:30 it's already missed. Only the 11:00 block offers
/// Remove from Today; a drop above the now-line lands at 08:30.
#Preview("Today, morning") {
    PlanDayPreview(today: true, hour: 8, minute: 30, blocks: [
        ("Morning run", 7 * 60, 45, nil),
        ("Call the bank", 11 * 60, 30, nil),
    ])
}

/// Today at 14:00 with calendar events and the all-day row: the bar counts
/// what's left from now.
#Preview("Today, events") {
    PlanDayPreview(today: true, hour: 14, blocks: [
        ("Inbox zero", 8 * 60, 30, .done),
        ("Write the proposal", 13 * 60 + 30, 90, nil),
        ("Groceries", 17 * 60, 45, nil),
        ("Water the plants", nil, 15, nil),
    ], events: true)
}

/// Late: 23:30, so a dropped 90-minute task still ends at midnight.
#Preview("Today, 23:30") {
    PlanDayPreview(today: true, hour: 23, minute: 30, blocks: [
        ("Read before bed", 22 * 60, 30, nil),
    ])
}

#Preview("Today, empty") {
    PlanDayPreview(today: true, hour: 10, blocks: [])
}
#endif
