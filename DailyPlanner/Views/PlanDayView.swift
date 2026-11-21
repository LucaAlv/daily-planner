import os
import SwiftData
import SwiftUI

/// Step 2 of the Plan tab: the backlog beside the planned day's timeline (today
/// or tomorrow), which sits under a capacity bar and the Anytime strip.
/// Dragging a task onto the timeline plans it, and onto the strip plans it
/// for the day without a time, asking for an estimate if it has none. Blocks
/// move and resize as on Today, and an open one that hasn't started (or an
/// anytime one) can be taken off the plan again: from its menu on the Mac, and
/// from the detail a tap opens (plan-open-block). The title and subtitle are
/// `PlanView`'s.
///
/// Both days show the day's calendar events, read-only (tap one for its
/// details), and the capacity bar subtracts the busy ones. On today the
/// timeline also shows the now-line and missed blocks, Add to Today places
/// no earlier than now (a drop lands anywhere, the past included), the
/// capacity bar counts what's left of the day, and
/// blocks and Anytime rows have Today's checkboxes, so a block reads the same
/// on both tabs. Tomorrow has none: ticking it would complete the task early.
///
/// On iPad and the Mac the backlog pane has its own header and quick entry,
/// so a task can be captured while planning.
struct PlanDayView: View {
    /// The day planned: `clock.today` or `clock.tomorrow`.
    let day: Date
    /// Sets the planned day from the Today · Tomorrow switch, which the
    /// timeline pane shows on iPad (`PlanView` keeps it in the bar elsewhere).
    /// Nil shows no switch.
    var onPickDay: ((Date) -> Void)?

    /// Where a task being planned goes.
    private enum Placement {
        /// A drop on the timeline, at its unsnapped minute.
        case at(Double)
        /// "Add to …": after the day's last block.
        case append
        /// The Anytime strip: a drop there, or "Add to … (Anytime)".
        case anytime(fromAction: Bool)

        /// Planned by an action, which announces its result; drops don't.
        var isAction: Bool {
            switch self {
            case .at, .anytime(fromAction: false): false
            case .append, .anytime(fromAction: true): true
            }
        }
    }

    /// A task waiting on its estimate prompt, and where it will go.
    private struct PendingDrop: Identifiable {
        let todo: Todo
        let placement: Placement
        let day: Date
        /// The length the prompt shows, nil until it reports one: the
        /// timeline's waiting ghost guesses, the strip shows none.
        var minutes: Int?
        var id: UUID { todo.id }
    }

    @Environment(DayClock.self) private var clock
    @Environment(CalendarEventStore.self) private var calendarEvents: CalendarEventStore?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nil in previews without one. Only `tapCount` is read.
    @Environment(EveningReminder.self) private var reminder: EveningReminder?
    /// Nil in previews without one.
    @Environment(PlanDetailGate.self) private var detailGate: PlanDetailGate?
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart
    @AppStorage(TimelineHours.endKey) private var endHour = TimelineHours.defaultEnd
    /// The planned day's blocks only. `day` comes from `PlanView`, which
    /// derives it from `DayClock`, so a new day means a new init and a new
    /// predicate.
    @Query private var dayBlocks: [Block]
    // Every open todo: the backlog is all of them, whatever their age.
    @Query(Todo.openDescriptor) private var openTodos: [Todo]

    /// The task being dragged. A cancelled drag reports nothing, so it stays
    /// until the next drag or drop; nothing but the hover ghost reads it.
    @State private var dragged: TimelineDrop.Ghost?
    @State private var pendingDrop: PendingDrop?
    /// The block a tap opened, whose task is pushed on Plan's stack. The block
    /// rather than the todo, so the detail can ask it what it may still do.
    @State private var openedBlock: Block?
    /// A timeline block is lifted (`blockDragChanged`), which `open` waits out.
    @State private var isBlockLifted = false
    /// A backlog drag is over the timeline, so its ghost draws where the
    /// empty-day hint would. Set by the timeline's hover (`dropUpdated`,
    /// `dropExited`) and cleared by `handleDrop`, once the drop has landed.
    @State private var dragOverTimeline = false
    /// The block that just landed in the strip, which scrolls to it.
    @State private var landingID: UUID?
    /// A timeline block held over the strip, which lights for it.
    @State private var liftedOverStrip: TimelineDrop.Ghost?
    /// The block an action just placed on the timeline (Add to …, Move to
    /// Timeline), which the timeline scrolls to; a drop lands in sight.
    @State private var revealedID: UUID?
    /// Counts planned tasks, for the drop haptic.
    @State private var planned = 0
    /// What VoiceOver hears once the estimate prompt has closed: a dismissing
    /// sheet cuts an announcement off. Nil unless an add went through it.
    @State private var pendingAnnouncement: String?
    @ScaledMetric private var backlogWidth = PlanStyle.backlogWidth
    @ScaledMetric(relativeTo: .headline) private var paneHeaderHeight = PlanStyle.paneHeaderHeight
    #if os(iOS)
    @State private var drawerDetent = PlanDrawerDetent.medium
    /// Where a drag's collapse found the drawer, to go back after the drop.
    @State private var detentBeforeDrag: PlanDrawerDetent?
    @State private var paneHeight: CGFloat = 0
    @ScaledMetric(relativeTo: .headline) private var drawerPeekHeight = PlanStyle.drawerPeekHeight
    #endif

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Plan")

    init(day: Date, onPickDay: ((Date) -> Void)? = nil) {
        self.day = day
        self.onPickDay = onPickDay
        _dayBlocks = Query(filter: Block.onDay(day))
    }

    /// Ticks a block on today; nil on tomorrow, which draws no checkboxes.
    private var toggle: ((Block) -> Void)? {
        guard isToday else { return nil }
        return { editing.toggle($0, at: clock.currentDate) }
    }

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
            .sheet(item: $pendingDrop, onDismiss: promptDismissed) { drop in
                EstimatePrompt(
                    title: drop.todo.title,
                    onChange: { pendingDrop?.minutes = $0 },
                    onConfirm: { minutes in
                        place(drop.todo, drop.placement, on: drop.day, minutes: minutes, viaPrompt: true)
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
            // The detail is closed when what it was opened for goes (D3): the
            // shown day changes, or the day rolls over (a tomorrow that is now
            // today keeps its `day`, but Remove no longer means the same),
            // the block leaves the day, the evening reminder is tapped, or
            // Review takes over (`PlanDetailGate`).
            .navigationDestination(item: $openedBlock) { block in detail(of: block) }
            .onChange(of: day) { openedBlock = nil }
            .onChange(of: clock.today) { openedBlock = nil }
            .onChange(of: dayBlocks.map(\.id)) { _, ids in
                if let openedBlock, !ids.contains(openedBlock.id) { self.openedBlock = nil }
            }
            .onChange(of: reminder?.tapCount) { openedBlock = nil }
            #if os(iOS)
            .sensoryFeedback(.impact(weight: .light), trigger: planned)
            #endif
    }

    /// Whether the backlog is the pane beside the timeline, with its own quick
    /// entry, rather than the iPhone's drawer.
    private var hasBacklogPane: Bool {
        #if os(iOS)
        sizeClass != .compact
        #else
        true
        #endif
    }

    /// The pane beside the timeline when there's room, a drawer over it when not.
    @ViewBuilder private var layout: some View {
        #if os(iOS)
        if sizeClass == .compact {
            VStack(spacing: 0) {
                dateRow
                allDayRow
                capacityBar
                anytimeStrip
                // Runs on under the floating drawer and the tab bar, as Today's
                // does; the inset lets its last hour scroll clear of the
                // peeking drawer, and keeps scroll-to-now and a drag's
                // auto-scroll zone above it.
                timeline
                    .safeAreaPadding(.bottom, drawerPeekHeight + 2 * PlanStyle.drawerBottomMargin)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paneHeight = $0 }
                    .overlay(alignment: .bottom) {
                        PlanDrawer(
                            detent: $drawerDetent, taskCount: backlog.count,
                            paneHeight: paneHeight - PlanStyle.drawerBottomMargin, peekHeight: drawerPeekHeight,
                            onUserMove: { detentBeforeDrag = nil }
                        ) { backlogList }
                        .padding(.horizontal, PlanStyle.drawerSideMargin)
                        .padding(.bottom, PlanStyle.drawerBottomMargin)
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
            BacklogPane(count: backlog.count) { backlogList }
                .frame(width: backlogWidth)
            Divider()
            VStack(spacing: 0) {
                daySwitchBar
                allDayRow
                capacityBar
                anytimeStrip
                timeline
            }
        }
    }

    /// The Today · Tomorrow switch centred over the timeline pane: on iPad the
    /// floating tab bar holds the bar's centre, where the switch sat over
    /// neither pane, and hides the title and date. The date comes here, on the
    /// leading side, when there's room beside the centred switch.
    @ViewBuilder private var daySwitchBar: some View {
        if let onPickDay {
            let picker = PlanDaySwitch(day: day, today: clock.today, tomorrow: clock.tomorrow, onPick: onPickDay)
            ViewThatFits(in: .horizontal) {
                centred(picker, date: .dateTime.weekday(.wide).day().month(.wide))
                centred(picker, date: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                picker
            }
            .padding(.horizontal, Spacing.l)
            .frame(maxWidth: .infinity, minHeight: paneHeaderHeight)
            .background(.bar)
        }
    }

    /// The date on the leading side and `picker` centred, by a hidden copy of
    /// the date on the trailing side.
    private func centred(_ picker: PlanDaySwitch, date style: Date.FormatStyle) -> some View {
        let date = Text(day.formatted(style))
            .font(TypeScale.subhead)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
        return HStack(spacing: 0) {
            date
            Spacer(minLength: Spacing.l)
            picker
            Spacer(minLength: Spacing.l)
            date.hidden().accessibilityHidden(true)
        }
    }

    /// The planned day's date on the iPhone, in a row of its own under the
    /// bar: as the bar's subtitle it was squeezed under the Today · Tomorrow
    /// switch, hard against the all-day row.
    private var dateRow: some View {
        Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            .font(TypeScale.subhead)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .background(.bar)
            // First on the tab, before the all-day row.
            .accessibilitySortPriority(Double(24 * 60) + 4)
    }

    private var backlogList: some View {
        PlanBacklogList(
            backlog: backlog, dayName: dayName, capturesHere: hasBacklogPane, inDrawer: !hasBacklogPane,
            onDragStart: beginDrag,
            onAdd: { add($0, anytime: false) }, onAddAnytime: { add($0, anytime: true) }
        )
    }

    /// The planned day's events, read-only: timed ones in the lane, all-day
    /// ones in the row above the bar. Fetched in `body`, so the row is there
    /// at the first layout.
    private var dayEvents: DayEvents {
        DayEvents(events: calendarEvents?.events(on: day) ?? [], on: day)
    }

    @ViewBuilder private var allDayRow: some View {
        let allDay = dayEvents.allDay
        if !allDay.isEmpty {
            AllDayEventsRow(events: allDay, opensEvents: true)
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
        // Read here, not inside the ticking closure, so the bar follows the
        // store's revision.
        let busy = dayEvents.busy
        let note = calendarEvents?.access.capacityNote
        return ticking {
            CapacityBar(capacity: capacity(nowMinute: nowMinute, busy: busy), note: note)
        }
        // VoiceOver reads Plan top to bottom: after the all-day row, before
        // the Anytime strip.
        .accessibilitySortPriority(Double(24 * 60) + 2.5)
    }

    /// Always shown, empty too, so what's above the timeline doesn't depend
    /// on the day's anytime blocks (D2). Rows tick on today, as on Today, and a
    /// tap opens one. Redrawn every minute on today, so Move to Timeline follows
    /// the clock.
    private var anytimeStrip: some View {
        ticking { strip }
            .background(.bar)
            .overlay(alignment: .bottom) { Divider() }
    }

    private var strip: some View {
        AnytimeStrip(
            blocks: Block.anytime(on: day, from: dayBlocks, openFirst: true),
            emptyHint: backlog.isEmpty ? "None" : "Drag a task here to do it anytime",
            emptyAccessibilityHint: backlog.isEmpty ? nil : "Use a backlog task's Add to \(dayName) (Anytime) action",
            landing: landingID,
            lifted: liftedOverStrip,
            actions: AnytimeStrip.Actions(
                toggle: toggle,
                open: open,
                removal: removal,
                drop: AnytimeDrop(
                    hover: dragged,
                    pending: pendingDrop.flatMap { drop -> TimelineDrop.Ghost? in
                        guard case .anytime = drop.placement else { return nil }
                        return TimelineDrop.Ghost(title: drop.todo.title, minutes: drop.minutes)
                    },
                    day: day,
                    perform: { handleDrop($0, placement: .anytime(fromAction: false)) }
                ),
                moveToTimeline: moveToTimeline
            )
        )
    }

    private var moveToTimeline: MoveToTimeline {
        MoveToTimeline(
            start: timelineStart(for:),
            perform: { block in
                guard let start = timelineStart(for: block) else { return nil }
                let result = editing.makeTimed(block, at: start)
                if result.changed { revealedID = block.id }
                return (start, result)
            },
            busy: dayEvents.busyTimed
        )
    }

    // MARK: Opened task

    /// Not while a block is lifted, as the timeline's own tap: a second finger
    /// on a strip row mustn't push the detail mid-drag.
    private func open(_ block: Block) {
        guard !isBlockLifted else { return }
        openedBlock = block
    }

    /// The task a tapped block opened. On today it redraws every minute, so
    /// what the block may still do follows the clock.
    @ViewBuilder
    private func detail(of block: Block) -> some View {
        if let todo = block.todo {
            ticking {
                // Keyed by the todo, so a second open never reuses the first's drafts.
                PlanDetailHost(gate: detailGate) {
                    TodoDetailView(todo: todo, blockActions: detailActions(for: block)).id(todo.persistentModelID)
                }
            }
        }
    }

    /// What touch can't reach from the block itself (a long press lifts a
    /// timeline block): Move to Anytime for an open timed block, Move to
    /// Timeline for an open anytime one that fits, and Remove, each as the
    /// block's menu and VoiceOver actions do (same edits, same announcements).
    private func detailActions(for block: Block) -> [TodoDetailView.BlockAction] {
        guard block.isOpen else { return [] }
        var actions: [TodoDetailView.BlockAction] = []
        let name = block.todo?.title ?? ""
        if block.isReschedulable {
            actions.append(TodoDetailView.BlockAction(title: "Move to Anytime") {
                if let message = moveToAnytime(block).announcement("\(name) moved to anytime") { announceEdit(message) }
            })
        } else if moveToTimeline.start(block) != nil {
            actions.append(TodoDetailView.BlockAction(title: "Move to Timeline") {
                let move = moveToTimeline
                guard let (start, result) = move.perform(block) else {
                    return announceEdit("Doesn't fit before midnight")
                }
                let end = BlockLength.end(start: start, minutes: block.plannedMinutes)
                let moved = "Moved to \(TimelineHours.label(forMinute: start)) to \(TimelineHours.label(forMinute: end))"
                    + PlanAnnouncement.overlap(start: start, minutes: block.plannedMinutes, busy: move.busy)
                if let message = result.announcement(moved) { announceEdit(message) }
            })
        }
        if removal.allows(block) {
            actions.append(TodoDetailView.BlockAction(title: removal.title, role: .destructive) {
                // Asks the rule again: the detail may have been open since
                // before the block started. The detail stays then, with the
                // block (VoiceOver says so; the row itself goes with the next
                // minute's redraw), rather than closing on nothing.
                guard removal.allows(block) else { return announceEdit("\(name) can't be removed any more") }
                openedBlock = nil
                if let message = removal.perform(block).announcement("\(name) removed") { announceEdit(message) }
            })
        }
        return actions
    }

    /// Where Move to Timeline puts an anytime block: after the later of the
    /// day's last block and now on today, or nil when it wouldn't fit before
    /// midnight (D4).
    private func timelineStart(for block: Block) -> Int? {
        guard !clockIsBehind(on: day) else { return nil }
        let blocks = Block.timeline(on: day, from: dayBlocks)
        return BlockDrag.appendedStartIfFits(
            after: blocks.compactMap(\.minuteSpan), avoiding: busySpans(on: day), minutes: block.plannedMinutes,
            hours: drawnHours(blocks), earliest: earliestStart(on: day)
        )
    }

    /// Sends an open timed block to the strip, which shows it landing.
    private func moveToAnytime(_ block: Block) -> EditResult {
        guard !clockIsBehind(on: day) else { return .unchanged }
        let result = editing.makeAnytime(block)
        if result.changed { landingID = block.id }
        return result
    }

    /// Remove from Today or Tomorrow, on the timeline and the strip.
    private var removal: BlockRemoval {
        BlockRemoval(
            title: "Remove from \(dayName)",
            allows: { $0.isRemovableFromPlan(today: clock.today, now: clock.currentDate) },
            perform: { editing.remove($0, today: clock.today, now: clock.currentDate) }
        )
    }

    /// On today, the planned time still ahead against the free time from now
    /// (D10). Otherwise everything committed, anytime blocks too: work the
    /// timeline doesn't draw. Free time is the Settings range minus `busy`,
    /// the day's busy events (plan-calendar-events D3).
    private func capacity(nowMinute: Int?, busy: [Range<Int>]) -> DayCapacity {
        if let nowMinute {
            return DayCapacity(
                planned: Block.remaining(on: day, nowMinute: nowMinute, from: dayBlocks), hours: settings,
                busy: busy, from: nowMinute
            )
        }
        let committed = Block.committed(on: day, from: dayBlocks)
        return DayCapacity(planned: committed.map(\.plannedMinutes), hours: settings, busy: busy)
    }

    // The bar is a sibling above the timeline rather than a safe-area inset on
    // it: the large title went blank behind an inset on the scroll view.
    private var timeline: some View {
        let blocks = Block.timeline(on: day, from: dayBlocks)
        return ticking {
            let nowMinute = nowMinute
            DayTimeline(
                // Checkboxes on today only: ticking tomorrow's block would
                // complete the task early (R10).
                day: day, hours: drawnHours(blocks), settings: settings, blocks: blocks, events: dayEvents.timed,
                nowMinute: nowMinute,
                onToggle: toggle,
                onMove: editing.move, onResize: editing.resize, onOpen: open,
                removal: removal,
                anytimeMove: AnytimeMove(perform: moveToAnytime, onHover: { liftedOverStrip = $0 }),
                drop: TimelineDrop(
                    hover: dragged,
                    pending: pendingDrop.flatMap { drop -> (ghost: TimelineDrop.Ghost, start: Int)? in
                        let ghost = TimelineDrop.Ghost(title: drop.todo.title, minutes: drop.minutes)
                        let minutes = ghost.drawingMinutes
                        switch drop.placement {
                        case .at(let minute): return (ghost, startMinute(atMinute: minute, on: drop.day, minutes: minutes))
                        case .append: return (ghost, startMinute(atMinute: nil, on: drop.day, minutes: minutes))
                        case .anytime: return nil
                        }
                    },
                    onHover: { dragOverTimeline = $0 },
                    perform: { handleDrop($0, placement: $0.minute.map(Placement.at)) }
                ),
                onBlockDrag: blockDragChanged,
                opensEvents: true,
                revealing: $revealedID
            )
        }
        .overlay {
            // By committed, not drawn, blocks: an anytime-only day is
            // planned, as the capacity bar says. Events don't hide it (most
            // days have some): it moves into the blocks column beside the
            // lane. Hidden while an estimate prompt waits, since the waiting
            // ghost sits in that column, and while a drag hovers, for the same
            // reason.
            if pendingDrop == nil, !dragOverTimeline, Block.committed(on: day, from: dayBlocks).isEmpty {
                EmptyPlanMessage(isToday: isToday, backlogIsEmpty: backlog.isEmpty, lane: EventLane(events: dayEvents.timed, hours: drawnHours(blocks)))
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
        dragged = TimelineDrop.Ghost(title: todo.title, minutes: todo.estimateMinutes, kind: .task)
        // A drag cancelled outside the timeline reports nothing, so the drawer
        // then stays down until pulled up.
        lowerDrawer()
    }

    /// A drop on the timeline or the strip, once its payload decoded or
    /// failed to. One that can't plan anything (undecodable, a day no longer
    /// shown, a task planned meanwhile) is ignored with a debug line saying
    /// why, and cleans up like any other.
    private func handleDrop(_ landing: Landing, placement: Placement?) {
        dragged = nil
        dragOverTimeline = false
        let route = PlanDrop.route(landing, shown: day, backlogIDs: Set(backlog.map(\.id)), accepts: [.task])
        guard case .plan(let todoID) = route, let placement,
              let todo = backlog.first(where: { $0.id == todoID })
        else {
            Self.logger.debug("A plan drop did nothing: \(String(describing: route), privacy: .public)")
            restoreDrawer()
            return
        }
        schedule(todo, placement)
    }

    /// "Add to Today" or "Add to Today (Anytime)", and Tomorrow: the paths
    /// without a drag, which announce what they did (`place`).
    private func add(_ todo: Todo, anytime: Bool) {
        schedule(todo, anytime ? .anytime(fromAction: true) : .append)
    }

    /// Plans `todo` at once when it has an estimate, else asks for one first.
    private func schedule(_ todo: Todo, _ placement: Placement) {
        if let minutes = todo.estimateMinutes {
            place(todo, placement, on: day, minutes: minutes, viaPrompt: false)
        } else {
            // A new prompt never posts an earlier one's announcement.
            pendingAnnouncement = nil
            pendingDrop = PendingDrop(todo: todo, placement: placement, day: day)
        }
    }

    /// One resolved length for the slot and the block. The start is clamped
    /// with it, so a long task dropped late still fits above the last hour.
    /// Returns the new block's id, or nil when nothing was planned.
    ///
    /// An action (Add to …, Add to … (Anytime)) is announced, since it can
    /// land out of sight (plan-calendar-events D7, anytime-blocks E15); a
    /// drop stays silent. Success or failure, it's posted right away, or
    /// after the estimate prompt has closed when the add went through it
    /// (`viaPrompt`).
    @discardableResult
    private func place(_ todo: Todo, _ placement: Placement, on day: Date, minutes: Int, viaPrompt: Bool) -> UUID? {
        defer { restoreDrawer() }
        let start: Int? = switch placement {
        case .at(let minute): startMinute(atMinute: minute, on: day, minutes: minutes)
        case .append: startMinute(atMinute: nil, on: day, minutes: minutes)
        case .anytime: nil
        }
        let id = clockIsBehind(on: day)
            ? nil : editing.plan(todo, on: day, startMinute: start, minutes: minutes, today: clock.today)
        if let id {
            planned += 1
            switch placement {
            case .anytime: landingID = id
            // A prompt's day may have gone by now, and its block with it.
            case .append: if day == self.day { revealedID = id }
            case .at: break
            }
        }
        if placement.isAction {
            let text = announcement(adding: todo, on: day, start: start, minutes: minutes, planned: id != nil)
            if viaPrompt { pendingAnnouncement = text } else { announceEdit(text) }
        }
        return id
    }

    /// What an add says: where a timed block landed and which busy events it
    /// overlaps, that an anytime block was added, or that nothing was.
    private func announcement(adding todo: Todo, on day: Date, start: Int?, minutes: Int, planned: Bool) -> String {
        let dayName = day == clock.today ? "Today" : "Tomorrow"
        guard planned else {
            // A rolled-back save leaves it in the backlog, where trying
            // again is safe; a task planned or closed meanwhile (another
            // window) isn't there any more.
            return PlanAnnouncement.couldntAdd(title: todo.title, stillInBacklog: backlog.contains { $0.id == todo.id })
        }
        guard let start else { return PlanAnnouncement.addedAnytime(title: todo.title, dayName: dayName) }
        return PlanAnnouncement.added(
            title: todo.title, dayName: dayName, start: start, minutes: minutes,
            busy: DayEvents(events: calendarEvents?.events(on: day) ?? [], on: day).busyTimed
        )
    }

    /// After midnight, until the clock refreshes, today is still yesterday:
    /// nothing can be placed against now then, so planning on it is refused.
    private func clockIsBehind(on day: Date) -> Bool {
        guard TimelineGeometry.clockIsBehind(day: day, today: clock.today, now: clock.currentDate) else { return false }
        Self.logger.debug("Planning refused: the clock hasn't caught up with midnight")
        return true
    }

    /// The prompt is gone: the drawer returns, and an add that went through it
    /// is heard now, since a dismissing sheet would have cut it off.
    private func promptDismissed() {
        restoreDrawer()
        guard let text = pendingAnnouncement else { return }
        pendingAnnouncement = nil
        // High priority: the added task's backlog row disappears and takes
        // VoiceOver focus with it.
        announceEdit(text)
    }

    /// The grid line nearest a drop, or the first one after the day's last
    /// block and past busy events. A drop lands where it's put, before now
    /// too, so something done but never planned can still be recorded (D7,
    /// changed 2026-11-20); only the placement without a drag keeps to the
    /// first grid line after now on today.
    private func startMinute(atMinute minute: Double?, on day: Date, minutes: Int) -> Int {
        let blocks = Block.timeline(on: day, from: blocks(on: day))
        let hours = drawnHours(blocks)
        if let minute {
            return BlockDrag.placedStart(atMinute: minute, minutes: minutes, hours: hours)
        }
        let earliest = earliestStart(on: day)
        // plan-calendar-events D7: Add to … steps over the day's busy events.
        // The busy spans are of this call's `day` (a pending drop's), not `self.day`.
        return BlockDrag.appendedStart(
            after: blocks.compactMap(\.minuteSpan), avoiding: busySpans(on: day), minutes: minutes, hours: hours,
            earliest: earliest
        )
    }

    /// `day`'s blocks: the query's on the shown day, else fetched, for a
    /// pending drop made before the view moved to another day (an activation
    /// behind the estimate prompt can switch P).
    private func blocks(on day: Date) -> [Block] {
        if day == self.day { return dayBlocks }
        do {
            return try modelContext.fetch(FetchDescriptor(predicate: Block.onDay(day)))
        } catch {
            Self.logger.error("Fetching the drop day's blocks failed: \(error, privacy: .public)")
            return []
        }
    }

    /// The busy events of `day`, which every placement without a drag steps over.
    private func busySpans(on day: Date) -> [Range<Int>] {
        DayEvents(events: calendarEvents?.events(on: day) ?? [], on: day).busy
    }

    /// The first grid line at or after now on today, read when the block is
    /// placed; nil on a later day.
    private func earliestStart(on day: Date) -> Int? {
        guard day == clock.today else { return nil }
        return TimelineGeometry.minuteIfToday(now: clock.currentDate, today: clock.today)
            .map(BlockDrag.firstLine(atOrAfter:))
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
        isBlockLifted = lifted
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

/// Told when Review takes over the Plan tab, which removes `PlanDayView` and
/// its `navigationDestination` from under a pushed task detail: the stack
/// keeps the detail, so it closes itself on this (`PlanDetailHost`).
@Observable
final class PlanDetailGate {
    private(set) var closings = 0

    func closeDetails() { closings += 1 }
}

/// Wraps Plan's pushed task detail so it can close itself (`PlanDetailGate`).
private struct PlanDetailHost<Content: View>: View {
    let gate: PlanDetailGate?
    @ViewBuilder let content: Content

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        content.onChange(of: gate?.closings) { dismiss() }
    }
}

/// Today | Tomorrow, for the planning step. Picks a date, the clock's today
/// or tomorrow. `PlanView` puts it in the bar's centre; on iPad the timeline
/// pane shows it instead, since the floating tab bar holds that centre.
struct PlanDaySwitch: View {
    let day: Date
    let today: Date
    let tomorrow: Date
    let onPick: (Date) -> Void

    var body: some View {
        Picker("Day", selection: Binding(get: { day }, set: { onPick($0) })) {
            Text("Today").tag(today)
            Text("Tomorrow").tag(tomorrow)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }
}

/// Shown over the grid when the planned day has no committed blocks. With
/// events in the lane it centres in the blocks column beside it, which is
/// empty whenever this shows, so it never runs into an event.
///
/// Follows the timeline's Dynamic Type cap, like `AllDayEventsRow`: the cap
/// sits above `EmptyPlanContent`, whose gutter is a `@ScaledMetric` and must
/// read the capped size to line up with the timeline's.
private struct EmptyPlanMessage: View {
    let isToday: Bool
    /// Nothing to drag yet: the hint says where tasks come from instead.
    let backlogIsEmpty: Bool
    let lane: EventLane

    var body: some View {
        EmptyPlanContent(isToday: isToday, backlogIsEmpty: backlogIsEmpty, lane: lane)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            // Over the timeline's grid and drop target, which must still get taps and drops.
            .allowsHitTesting(false)
    }
}

private struct EmptyPlanContent: View {
    let isToday: Bool
    let backlogIsEmpty: Bool
    let lane: EventLane

    @ScaledMetric(relativeTo: .caption) private var gutterWidth = TimelineStyle.gutterWidth

    var body: some View {
        if lane.isReserved {
            // The overlay sees the whole timeline; the blocks column is laid
            // out inside its leading inset, right of the hour gutter, exactly
            // as `DayTimeline` does (`TimelineStyle.contentWidth`).
            GeometryReader { proxy in
                let content = TimelineStyle.contentWidth(proxy.size.width - TimelineStyle.leadingInset, gutterWidth: gutterWidth)
                let blocks = lane.areas(width: content, gap: TimelineStyle.eventLaneGap).blocks
                message
                    .frame(width: blocks.width)
                    .frame(maxHeight: .infinity)
                    .padding(.leading, TimelineStyle.leadingInset + gutterWidth + TimelineStyle.gutterSpacing + blocks.x)
            }
        } else {
            message
        }
    }

    private var message: some View {
        VStack(spacing: Spacing.xs) {
            Text(isToday ? "Nothing planned for today" : "Nothing planned for tomorrow")
                .font(PlanStyle.emptyTitleFont)
                .foregroundStyle(.secondary)
            Text(backlogIsEmpty ? "Add tasks to the Backlog first." : "Drag a backlog task here to give it a time.")
                .font(PlanStyle.emptyHintFont)
                .foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.center)
        // Over a patch of the canvas so hour lines don't run through the
        // text, as on Today.
        .padding(Spacing.s)
        .background(RoundedRectangle(cornerRadius: Radius.panel).fill(.background))
        .padding(Spacing.l)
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

    /// `events` adds the sample events; `noAccess` gives the store no calendar
    /// access, so the capacity bar says events aren't counted.
    init(
        hours: TimelineHours = .default, today: Bool = false, hour: Int = 20, minute: Int = 0,
        blocks: [Sample], backlog: [(title: String, estimate: Int?)] = Self.backlog, events: Bool = false,
        noAccess: Bool = false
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
        calendarEvents = events || noAccess
            ? CalendarEventStore(
                fixedEvents: events ? SampleEvents.events(now: now) : [], access: noAccess ? .unavailable(.denied) : .granted
            )
            : nil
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
/// Remove from Today; a drop above the now-line lands where it's dropped.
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

/// Tomorrow with E5's samples: 3h busy of 18h reads "Nothing planned · 15h
/// free", and the drag hint sits left of the lane.
#Preview("Tomorrow, events") {
    PlanDayPreview(blocks: [], events: true)
}

/// Blocks keep about 70% of the width beside the lane at this size.
#Preview("Tomorrow, events, planned") {
    PlanDayPreview(blocks: PlanDayPreview.planned, events: true)
        .dynamicTypeSize(.accessibility3)
}

/// Without access the bar says events aren't counted.
#Preview("Tomorrow, no access") {
    PlanDayPreview(blocks: [], noAccess: true)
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

/// The iPhone's tightest layout: the all-day row, and a strip that scrolls
/// at three and a half rows, above the timeline and the drawer.
#Preview("Today, full strip") {
    PlanDayPreview(today: true, hour: 14, blocks: [
        ("Write the proposal", 15 * 60, 90, nil),
        ("Water the plants", nil, 15, nil),
        ("Call mum", nil, 20, nil),
        ("Inbox zero", nil, 30, .done),
        ("Pay the rent", nil, 10, nil),
    ], events: true)
}
#endif
