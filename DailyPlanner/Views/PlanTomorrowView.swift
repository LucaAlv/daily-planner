import os
import SwiftData
import SwiftUI

/// Step 2 of the evening session: the backlog beside tomorrow's timeline, which
/// sits under a capacity bar. Dragging a task onto the timeline plans it, asking
/// for an estimate if it has none. Blocks move and resize as on Today, and an
/// open one can be taken off tomorrow again. The title and subtitle are
/// `PlanView`'s.
struct PlanTomorrowView: View {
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
            // The prompt's day is about to become today, where nothing can be
            // planned: drop it rather than land on a day the tab no longer shows.
            .onChange(of: clock.today) { pendingDrop = nil }
            #if os(iOS)
            .sensoryFeedback(.impact(weight: .light), trigger: planned)
            #endif
    }

    /// The pane beside the timeline when there's room, a drawer over it when not.
    @ViewBuilder private var layout: some View {
        #if os(iOS)
        if sizeClass == .compact {
            VStack(spacing: 0) {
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
                capacityBar
                timeline
            }
        }
    }

    private var backlogList: some View {
        PlanBacklogList(backlog: backlog, onDragStart: beginDrag, onAdd: add)
    }

    private var capacityBar: some View {
        // Counts anytime blocks too: committed work the timeline doesn't draw.
        let committed = Block.committed(on: clock.tomorrow, from: allBlocks)
        return CapacityBar(capacity: DayCapacity(planned: committed.map(\.plannedMinutes), hours: settings))
    }

    // No `TimelineView`: tomorrow has no now-line to redraw. The bar is a sibling
    // above the timeline rather than a safe-area inset on it: the large title
    // went blank behind an inset on the scroll view.
    private var timeline: some View {
        let day = clock.tomorrow
        let blocks = Block.timeline(on: day, from: allBlocks)
        return DayTimeline(
            // No `onToggle`, so no checkboxes: ticking tomorrow's block
            // would complete the task early (R10).
            day: day, hours: drawnHours(blocks), blocks: blocks, nowMinute: nil,
            onMove: editing.move, onResize: editing.resize,
            removal: BlockRemoval(title: "Remove from Tomorrow") { editing.remove($0, today: clock.today) },
            drop: TimelineDrop(
                hover: dragged,
                pending: pendingDrop.map { drop in
                    let start = startMinute(atMinute: drop.minute, on: drop.day, minutes: drop.minutes)
                    return (TimelineDrop.Ghost(title: drop.todo.title, minutes: drop.minutes), start)
                },
                perform: handleDrop
            ),
            onBlockDrag: blockDragChanged
        )
        .overlay {
            // By committed, not drawn, blocks: an anytime-only day is
            // planned, as the capacity bar says.
            if Block.committed(on: day, from: allBlocks).isEmpty { EmptyTomorrowMessage() }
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
    /// day that's no longer tomorrow because the decode crossed midnight, is ignored.
    private func handleDrop(todoID: UUID, minute: Double, day: Date) {
        dragged = nil
        guard day == clock.tomorrow, let todo = backlog.first(where: { $0.id == todoID }) else {
            restoreDrawer()
            return
        }
        schedule(todo, atMinute: minute, on: day)
    }

    /// "Add to Tomorrow": the path without a drag.
    private func add(_ todo: Todo) {
        schedule(todo, atMinute: nil, on: clock.tomorrow)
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

    /// The grid line nearest a drop, or the first one after the day's last block.
    private func startMinute(atMinute minute: Double?, on day: Date, minutes: Int) -> Int {
        let blocks = Block.timeline(on: day, from: allBlocks)
        let hours = drawnHours(blocks)
        let bounds = hours.startMinute..<hours.endMinute
        if let minute {
            return BlockDrag.placedStart(atMinute: minute, minutes: minutes, bounds: bounds)
        }
        return BlockDrag.appendedStart(after: blocks.compactMap(\.minuteSpan), minutes: minutes, bounds: bounds)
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

/// Shown over the grid when tomorrow has no committed blocks.
private struct EmptyTomorrowMessage: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("Nothing planned for tomorrow")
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
/// Tomorrow's plan over an in-memory store, Friday 30 October 2026 at 20:00,
/// so tomorrow is Saturday 31 October. `hours` is the Settings range.
private struct PlanTomorrowPreview: View {
    typealias Sample = (title: String, start: Int?, minutes: Int, outcome: Block.Outcome?)

    let container: ModelContainer
    let clock: DayClock
    let defaults: UserDefaults

    init(hours: TimelineHours = .default, blocks: [Sample], backlog: [(title: String, estimate: Int?)] = Self.backlog) {
        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: 20))!
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        container = try! ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        for sample in blocks {
            let todo = Todo(title: sample.title, estimateMinutes: sample.minutes)
            container.mainContext.insert(todo)
            let block = Block(todo: todo, day: tomorrow, startMinute: sample.start, plannedMinutes: sample.minutes)
            container.mainContext.insert(block)
            if sample.outcome == .done { block.markDone(at: now) } else { block.outcome = sample.outcome }
        }
        for (index, task) in backlog.enumerated() {
            container.mainContext.insert(
                Todo(title: task.title, estimateMinutes: task.estimate, backlogSortIndex: Double(index))
            )
        }
        clock = DayClock(now: { now })
        defaults = UserDefaults(suiteName: "PlanTomorrowPreview.\(hours.start)-\(hours.end)")!
        defaults.set(hours.start, forKey: TimelineHours.startKey)
        defaults.set(hours.end, forKey: TimelineHours.endKey)
    }

    var body: some View {
        NavigationStack {
            PlanTomorrowView()
                .navigationTitle("Tomorrow")
                .navigationSubtitle(clock.tomorrow.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        }
        .environment(clock)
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
    PlanTomorrowPreview(blocks: PlanTomorrowPreview.planned)
}

#Preview("Planned, dark") {
    PlanTomorrowPreview(blocks: PlanTomorrowPreview.planned)
        .preferredColorScheme(.dark)
}

#Preview("Planned, accessibility3") {
    PlanTomorrowPreview(blocks: PlanTomorrowPreview.planned)
        .dynamicTypeSize(.accessibility3)
}

#Preview("Empty") {
    PlanTomorrowPreview(blocks: [])
}

/// A fresh install: nothing to plan, so the pane points at the Backlog tab.
#Preview("Empty backlog") {
    PlanTomorrowPreview(blocks: [], backlog: [])
}

/// 9–17 is 8h free, and 11h are planned: the bar and label turn amber.
#Preview("Over capacity") {
    PlanTomorrowPreview(hours: TimelineHours(start: 9, end: 17), blocks: [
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
    PlanTomorrowPreview(blocks: [
        ("Dentist", 9 * 60, 60, nil),
        ("Write the proposal", 11 * 60, 120, nil),
        ("Groceries", 15 * 60, 45, .done),
    ])
}
#endif
