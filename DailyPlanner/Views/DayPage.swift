import os
import SwiftData
import SwiftUI

/// One day on the Timeline tab: the all-day row and the Anytime strip over the
/// day's timeline. `TimelineTab` pages through these; the page knows nothing
/// of its neighbours.
///
/// What depends on the day:
/// - **Today** has the now-line, the scroll to now, the Now button, the
///   move-and-resize tip and the empty-day message.
/// - **Today and past days** have checkboxes, so a forgotten tick can still
///   be made. A later day has none: ticking ahead would complete the task
///   early (as on Plan's tomorrow).
/// - Every day can move and resize its blocks and send them to and from
///   the strip.
///
/// The Plan tab's planning page uses it too, with `planning` set: the
/// capacity bar over the strip, the strip shown when empty, Remove from …
/// on open blocks that haven't started, and a message on an empty day that
/// points at the backlog.
struct DayPage: View {
    let day: CalendarDay
    /// The page in front. A page beside it is laid out too, and only the
    /// front one may add a toolbar item or report a missed block to the tip.
    let isShown: Bool
    /// The block Move to Anytime last sent to the strip, from any page or the
    /// task detail; only the page whose strip holds it shows it landing.
    let landing: UUID?
    let onLand: (UUID) -> Void
    let onOpen: (Block) -> Void
    /// Whether a block is lifted, so the pager stops paging under it.
    let onBlockLift: (Bool) -> Void
    /// A strip row's drag towards the grid began: the parent makes it the
    /// drag every window sees (`dragged`), and Plan lowers its drawer
    /// meanwhile, as for a backlog drag, so the grid is in sight.
    var onRowDragBegin: (Block) -> Void = { _ in }
    /// It ended, dropped or not, where the system says (`DragEndReader`). A
    /// drop reports `onPlanned` too.
    var onRowDragEnd: () -> Void = {}
    /// The backlog task or strip row being dragged, in this window or
    /// another: the front page's timeline and strip take it where it can go
    /// (`PlanDrop.takes`). Nil on the other pages, which refuse drops.
    var dragged: PlanDragSession.Drag? = nil
    /// A bubble row's Add to … action (VoiceOver, the Mac's menu), for the
    /// front page to carry out.
    var addRequest: BacklogAdd? = nil
    /// A drop or an add was handled, or did nothing: the pager lets go of
    /// `addRequest`, and ends the drag a drop was made with, by its id: a
    /// drag begun since stays. Nil for an add.
    var onPlanned: (UUID?) -> Void = { _ in }
    /// The estimate prompt opened (true) or closed (false), before `onPlanned`
    /// when a drop or an add opens it: Plan keeps its drawer down meanwhile,
    /// so the waiting ghost stays in sight.
    var onPromptChange: (Bool) -> Void = { _ in }
    /// The estimate prompt opened (true) or closed (false) as a popover at
    /// the drop, not as a sheet: the Timeline's pager stops paging meanwhile,
    /// since a sideways swipe isn't a click outside that would dismiss it.
    var onPopoverChange: (Bool) -> Void = { _ in }
    /// Deletes a block's task, for Delete Task on the Timeline's open blocks.
    /// Nil offers none, as on Plan, which has Remove from … instead.
    var onDelete: ((Block) -> EditResult)? = nil
    /// Set on Plan's planning page.
    var planning: Planning? = nil
    /// The Timeline tab's flow into the neighbouring days.
    var flow: TimelineFlow? = nil

    /// What Plan's planning page adds to the day.
    struct Planning: Equatable {
        /// Nothing to drag: the empty strip and message say where tasks come from.
        var backlogIsEmpty: Bool
    }

    @Environment(DayClock.self) private var clock
    // Optional: nil (previews, `RootView`'s preview) means no events and no prompt.
    @Environment(CalendarEventStore.self) private var calendarEvents: CalendarEventStore?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.undoManager) private var undoManager
    /// The window's alert, for a block edit or an undo that fails to save.
    @Environment(\.saveFailures) private var failures
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart
    @AppStorage(WorkingHours.startKey) private var workStartHour = WorkingHours.defaultStart
    @AppStorage(WorkingHours.endKey) private var workEndHour = WorkingHours.defaultEnd
    /// A timeline block held over the strip, which lights for it.
    @State private var liftedOverStrip: TimelineDrop.Ghost?
    /// A lift is moving a block the strip would take: the Timeline's empty
    /// strip shows meanwhile, to drop it on (`AnytimeMove.onCarry`).
    @State private var carrying = false
    /// The lift's own report, which `carrying` follows a turn later.
    @State private var liftCarries = false
    /// The page's height, which an expanded strip takes 3/5 of at most.
    @State private var pageHeight: CGFloat = 0
    /// The block Move to Timeline just placed, which the timeline scrolls to.
    /// Per page: the timeline lets go of an id its day doesn't hold.
    @State private var revealedID: UUID?
    /// The task a hold on empty grid is making, while its title is asked for.
    @State private var newTask: NewTaskSlot?

    /// A backlog task waiting on its estimate prompt.
    @State private var pendingDrop: PendingDrop?
    /// A prompt waiting for a cancelled popover to close before it opens
    /// (`schedule`). The page leaving the front or going away cancels it.
    @State private var promptSwap = PromptSwap<QueuedPrompt>()
    #if os(macOS)
    /// The page's window, which a drop's estimate prompt makes key.
    @State private var windowBox = WindowBox()
    #endif
    /// A dragged task is over the grid, which hides the empty-day message.
    @State private var dragOverTimeline = false
    /// What VoiceOver hears once the estimate prompt or the new-task sheet
    /// has closed: a dismissing sheet cuts an announcement off. Nil unless
    /// an add went through one.
    @State private var pendingAnnouncement: String?


    /// A prompt waiting in `promptSwap`. The task is found again by its id
    /// once it's due; the title is for saying an add didn't happen.
    private struct QueuedPrompt {
        let todoID: UUID
        let title: String
        let placement: Placement
        let day: CalendarDay
        /// The drag it was dropped by; nil for an add.
        let dragID: UUID?
    }

    /// Where a backlog task being planned goes.
    private enum Placement {
        /// A drop on the timeline, at its unsnapped minute.
        case at(Double)
        /// Add to …: after the day's last block.
        case append
        /// The Anytime strip: a drop there, or Add to … (Anytime).
        case anytime(fromAction: Bool)

        /// Planned by an action, which announces its result; drops don't.
        var isAction: Bool {
            switch self {
            case .at, .anytime(fromAction: false): false
            case .append, .anytime(fromAction: true): true
            }
        }

        /// What the estimate prompt can point at: the grid's slot, the
        /// strip, or nothing for an action.
        var promptOrigin: EstimatePromptStyle.Origin {
            switch self {
            case .at: .grid
            case .anytime(fromAction: false): .strip
            case .append, .anytime(fromAction: true): .action
            }
        }
    }

    /// A task waiting on its estimate prompt, and where it will go.
    private struct PendingDrop: Identifiable {
        let todo: Todo
        let placement: Placement
        /// The day it was dropped on or added to. Kept, not read from the
        /// page: at midnight the page moves on to the next date under it.
        let day: CalendarDay
        /// The length the prompt shows, nil until it reports one.
        var minutes: Int?
        /// A sheet or a popover at the drop, chosen when it happened: a
        /// size-class change mid-prompt doesn't switch it.
        let style: EstimatePromptStyle
        var id: UUID { todo.id }

        var isAnytime: Bool {
            if case .anytime = placement { true } else { false }
        }
    }

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Timeline")

    private var editing: BlockEditing {
        BlockEditing(
            context: modelContext, undoManager: undoManager, failures: failures, reduceMotion: reduceMotion,
            logger: Self.logger
        )
    }

    /// Today as this page reads it: on the Timeline, the day whose hours
    /// hold now (`DayClock.timelineToday`), so at 00:30 the evening's day is
    /// still today, with its now-line and checkboxes. Plan turns at
    /// midnight, as Review and the evening session do.
    private var today: CalendarDay { planning == nil ? clock.timelineToday : clock.today }

    private var isToday: Bool { day == today }

    /// Ticks on today and past days; nil on a later day, which draws no checkboxes.
    private var toggle: ((Block) -> Void)? {
        guard day <= today else { return nil }
        return { editing.toggle($0, at: clock.currentDate) }
    }

    var body: some View {
        // The day's blocks only, from a predicate rebuilt whenever `day`
        // changes; today's page gets a new day at midnight.
        BlockQuery(Block.onDay(day)) { dayBlocks in
            content(dayBlocks)
        }
    }

    @ViewBuilder
    private func content(_ dayBlocks: [Block]) -> some View {
        let blocks = Block.timeline(on: day, from: dayBlocks)
        // Plan lists what's still to do first, as it never ticks ahead.
        let anytime = Block.anytime(on: day, from: dayBlocks, openFirst: planning != nil)
        // Widened so a block outside the Settings range is never hidden.
        let settings = TimelineHours.day(startingAt: startHour)
        let hours = settings.widened(toFit: blocks.compactMap(\.minuteSpan))
        // Fetched here, not in `.task`: an all-day row arriving after the first
        // layout would push the now-line down after the scroll to now.
        let dayEvents = DayEvents(events: calendarEvents?.events(on: day, hours: settings) ?? [], on: day, hours: settings)
        // A stack, not `.safeAreaInset`: over a scroll view that reaches the nav
        // bar, iOS 26 draws the title under the content, so the inset's bar blurs
        // it, and the grid scrolls up between the title and the inset. Here the
        // grid ends at the inset.
        VStack(spacing: 0) {
            let showsStrip = stripTakesBlocks(anytime) || showsDropStrip(dayBlocks)
            if !dayEvents.allDay.isEmpty || showsStrip {
                VStack(spacing: 0) {
                    if !dayEvents.allDay.isEmpty { AllDayEventsRow(events: dayEvents.allDay, opensEvents: true) }
                    if planning != nil {
                        TimelineView(.everyMinute) { _ in
                            CapacityBar(
                                capacity: capacity(dayBlocks: dayBlocks, settings: settings, busy: dayEvents.busy),
                                note: calendarEvents?.access.capacityNote
                            )
                        }
                    }
                    if showsStrip {
                        // Every minute, so Move to Timeline follows the clock.
                        TimelineView(.everyMinute) { _ in
                            AnytimeStrip(
                                blocks: anytime, emptyHint: stripHint,
                                emptyAccessibilityHint: planning.flatMap { $0.backlogIsEmpty ? nil : "Use a backlog task's Add to \(dayName) (Anytime) action" },
                                landing: landing, lifted: liftedOverStrip,
                                expandedLimit: pageHeight * TimelineStyle.anytimeExpandedFraction,
                                actions: AnytimeStrip.Actions(
                                    toggle: toggle,
                                    open: onOpen,
                                    removal: removal,
                                    drop: acceptsDrops ? AnytimeDrop(
                                        hover: dragged.map(TimelineDrop.Ghost.init),
                                        pending: pendingAnytime.map { TimelineDrop.Ghost(title: $0.todo.title, minutes: $0.minutes) },
                                        prompt: pendingAnytime.flatMap { $0.style == .popover ? dropPrompt(for: $0, slot: nil) : nil },
                                        takesClicks: dayTakesClicks,
                                        accepts: acceptedKinds(on: .strip, dayBlocks: dayBlocks),
                                        day: day,
                                        perform: { [dragID = dragged?.id] in
                                            handleDrop($0, placement: .anytime(fromAction: false), dragID: dragID)
                                        }
                                    ) : nil,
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
                                    ),
                                    drag: acceptsDrops ? RowDrag(begin: onRowDragBegin, end: onRowDragEnd) : nil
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
                // clock agrees with `today`. Nil on any other day; past
                // midnight it counts on (1470 is 00:30).
                let nowMinute = isToday
                    ? TimelineGeometry.minute(of: clock.currentDate, on: today) : nil
                let missed = isToday ? Block.firstMissed(in: blocks, nowMinute: nowMinute) : nil
                // The strip always takes a dragged block: it shows on Plan,
                // and on the Timeline once a lift that could go anytime
                // starts moving, empty or not. Always set, since a lift keeps the timeline
                // it began with: one passed only once the strip showed
                // would never reach it.
                let onCarry: ((Bool) -> Void)? = planning == nil ? { carry($0) } : nil
                let anytimeMove = AnytimeMove(perform: moveToAnytime, onHover: { liftedOverStrip = $0 }, onCarry: onCarry)
                // An anytime block given a time never starts missed (D4).
                let earliest: Int? = isToday ? nowMinute.map { BlockDrag.firstLine(atOrAfter: $0) } : nil
                DayTimeline(
                    day: day, hours: hours, settings: settings, blocks: blocks, events: dayEvents.timed,
                    nowMinute: nowMinute,
                    onToggle: toggle,
                    onMove: editing.move, onResize: editing.resize, onOpen: onOpen,
                    removal: removal,
                    anytimeMove: anytimeMove,
                    drop: acceptsDrops ? TimelineDrop(
                        hover: dragged.map(TimelineDrop.Ghost.init),
                        pending: pendingTimed(hours: hours, blocks: blocks, events: dayEvents),
                        prompt: gridPrompt(hours: hours),
                        takesClicks: dayTakesClicks,
                        accepts: acceptedKinds(on: .grid, dayBlocks: dayBlocks),
                        earliest: earliest,
                        onHover: { dragOverTimeline = $0 },
                        perform: { [dragID = dragged?.id] in
                            handleDrop($0, placement: $0.minute.map(Placement.at), dragID: dragID)
                        }
                    ) : nil,
                    onBlockDrag: onBlockLift,
                    opensEvents: true,
                    create: create,
                    // The Timeline's: Plan's planning page has neither.
                    showsNowButton: isShown && planning == nil,
                    revealing: $revealedID,
                    flow: flow
                )
                .environment(\.blockMoveTipAnchor, BlockMoveTipAnchor(blockID: showsMoveTip ? missed?.id : nil))
                // Plain actions rather than the hold and the drag, which
                // VoiceOver can't make: a new task after the day's last block
                // (after now on today), and on the Timeline's today a range
                // of work already done, while some of the drawn day lies
                // before now. Built each minute, so Log Work Done comes with
                // the clock.
                .accessibilityActions {
                    // Only where a task can be made: not on a past day.
                    if create != nil {
                        Button("New Task") {
                            let start = timelineStart(
                                minutes: HoldCreate.defaultMinutes, hours: hours, blocks: blocks, events: dayEvents
                            )
                            if let start { beginNewTask(at: start, minutes: nil) } else { announceEdit("No room left before the day ends") }
                        }
                        if planning == nil, let nowMinute,
                           HoldCreate.LogRange.initial(nowMinute: nowMinute, hours: hours) != nil {
                            Button("Log Work Done") { beginLog(hours: hours) }
                        }
                    }
                }
                .onChange(of: isShown && missed != nil, initial: true) { _, hasMissed in
                    if isShown, isToday, planning == nil { BlockMoveTip.todayHasMissedBlock = hasMissed }
                }
            }
            .overlay {
                // An all-day event doesn't plan the day, and a timed one outside
                // the hour range draws nothing, so neither hides the hint.
                if let planning {
                    // By committed blocks: an anytime-only day is planned.
                    // Events don't hide it; it moves beside their lane.
                    if pendingDrop == nil, !dragOverTimeline, Block.committed(on: day, from: dayBlocks).isEmpty {
                        EmptyPlanMessage(
                            dayName: dayName, backlogIsEmpty: planning.backlogIsEmpty,
                            lane: EventLane(events: dayEvents.timed, hours: hours)
                        )
                    }
                } else if isToday, blocks.isEmpty, anytime.isEmpty, pendingDrop == nil, !dragOverTimeline,
                   !EventLane(events: dayEvents.timed, hours: hours).isReserved {
                    EmptyDayMessage()
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
        .sheet(
            isPresented: Binding(get: { newTask != nil }, set: { if !$0 { newTask = nil } }),
            onDismiss: postPendingAnnouncement
        ) {
            if let slot = newTask {
                NewTimelineTaskSheet(
                    dayName: DayTitle(day: slot.day, today: today).title,
                    start: slot.start,
                    dayEnd: slot.isRanged ? TimelineHours.latestMinute : dayEnd,
                    minutes: Binding(get: { newTask?.minutes ?? slot.minutes }, set: { newTask?.minutes = $0 }),
                    // A sized range has its length; a hold let go in place picks one.
                    picksLength: !slot.isRanged,
                    // A log is done already: it has no toggle to turn off.
                    done: slot.logRange != nil ? nil : slot.done.map { initial in
                        Binding(get: { newTask?.done ?? initial }, set: { newTask?.done = $0 })
                    },
                    log: slot.logRange.map { initial in
                        NewTimelineTaskSheet.Log(
                            range: Binding(get: { newTask?.logRange ?? initial }, set: { range in
                                newTask?.logRange = range
                                newTask?.start = range.start
                                newTask?.minutes = range.minutes
                            }),
                            onDay: blocks.compactMap { block in block.minuteSpan.map { (block.todo?.title ?? "", $0) } }
                                + dayEvents.busyTimed.map { ($0.event.title, $0.span) }
                        )
                    },
                    onAdd: { addNewTask(titled: $0) }
                )
            }
        }
        // Sheet drops only; a popover drop's prompt hangs off its target.
        .sheet(item: sheetDrop, onDismiss: promptDismissed) { drop in
            promptView(for: drop)
        }
        // A popover has no `onDismiss`, and may close without ever having
        // shown, so its drop going is what reports it: confirmed, dismissed
        // or cancelled below. Drops never wait on an announcement.
        .onChange(of: popoverDropID) { old, new in
            if old != nil, old != new {
                onPromptChange(false)
                onPopoverChange(false)
            }
            if new != nil, old != new { onPopoverChange(true) }
        }
        // Esc cancels a popover drop from the page too: its popover may never
        // have presented (another popover was up), leaving nothing to click
        // outside of, and on the Mac the popover's content can't tell.
        .background {
            if popoverDropID != nil {
                CancelShortcut { pendingDrop = nil }
            }
        }
        #if os(macOS)
        .background { WindowBoxReader(box: windowBox).frame(width: 0, height: 0).accessibilityHidden(true) }
        #endif
        // A popover drop whose page went from the front or moved on to
        // another day has nothing to point at: it's cancelled, as a dismissal
        // would. Sheets are modal and keep the midnight rule below.
        .onChange(of: pendingDrop.map {
            EstimatePromptStyle.keepsWaiting(style: $0.style, isShown: isShown, dropDay: $0.day, pageDay: day)
        }) { _, keeps in
            if keeps == false { pendingDrop = nil }
        }
        // A page going away (a tab switch, Plan's new page on a layout
        // change) takes a popover drop with it: cancelled, since its popover
        // goes too. A sheet drop waits for its sheet: the app switches tabs
        // itself (the morning gate, ⌘N, the Lock Screen's backlog button),
        // and an add's sheet announces when it closes. Plan's drawer hears
        // either way, as a thrown-away page reports nothing later; a second
        // report from the sheet's dismissal is harmless.
        .onDisappear {
            cancelQueuedPrompt()
            guard let drop = pendingDrop else { return }
            onPromptChange(false)
            guard drop.style.endsWithItsPage else { return }
            pendingDrop = nil
            onPopoverChange(false)
        }
        // A prompt for a day that's now in the past can't land; one for
        // tomorrow at 23:59 is today's at 00:00, which can still be planned.
        // An add says it didn't happen once the prompt has closed.
        .onChange(of: today) { _, today in
            guard let drop = pendingDrop, drop.day < today else { return }
            if drop.placement.isAction {
                pendingAnnouncement = PlanAnnouncement.couldntAdd(title: drop.todo.title, stillInBacklog: true)
            }
            pendingDrop = nil
        }
        .onChange(of: addRequest) { _, request in
            guard let request, isShown else { return }
            guard let todo = currentBacklog().first(where: { $0.id == request.todoID }) else { return onPlanned(nil) }
            if !schedule(todo, request.anytime ? .anytime(fromAction: true) : .append, dragID: nil) { onPlanned(nil) }
        }
        // A prompt waiting for a popover to close needs this page in front,
        // as the request did: a page turned meanwhile cancels it.
        .onChange(of: isShown) { _, isShown in
            if !isShown { cancelQueuedPrompt() }
        }
        #if os(iOS)
        .sensoryFeedback(.impact(weight: .light), trigger: plannedCount)
        #endif
        // A new task for a day that's now past can't be made (`createPlanned`);
        // one for tomorrow at 23:59 is today's at 00:00, which still can.
        .onChange(of: today) { _, today in
            if let slot = newTask, slot.day < today {
                // Heard once the sheet has closed.
                if slot.logRange != nil { pendingAnnouncement = "Couldn't log the work: the day ended" }
                newTask = nil
            }
        }
        // The timeline's `onHover` is nil once the strip is hidden, so a block
        // held over the strip as its last row went can't report leaving it.
        .onChange(of: stripTakesBlocks(anytime)) { _, takes in
            if !takes { liftedOverStrip = nil }
        }
    }

    /// Whether the strip shows for a held timeline block: when it has blocks,
    /// always on Plan, where it shows empty too, and on the Timeline while a
    /// lift carries a block it would take.
    private func stripTakesBlocks(_ anytime: [Block]) -> Bool {
        !anytime.isEmpty || planning != nil || carrying
    }

    /// Shows the empty strip for a lift, a turn after the timeline has
    /// started holding its grid in place, so the grid doesn't move under
    /// the finger (`TimelineScroller.holdsGridInPlace`); hides it at once
    /// when the lift ends, while the grid is still held.
    private func carry(_ carries: Bool) {
        liftCarries = carries
        guard carries else { return carrying = false }
        // A lift that ended meanwhile leaves it hidden.
        Task { @MainActor in carrying = liftCarries }
    }

    /// Whether the grid or the strip takes what's being dragged
    /// (`PlanDrop.takes`).
    private func takesDrag(on target: PlanDrop.Target, dayBlocks: [Block]) -> Bool {
        PlanDrop.takes(
            dragged, on: target, day: day, today: today,
            taskIsOpenHere: dragged.map { isOpenHere(todoID: $0.todoID, dayBlocks: dayBlocks) } ?? false
        )
    }

    /// The dragged kind when `target` takes the drag, else none, for the drop
    /// delegates' check.
    private func acceptedKinds(on target: PlanDrop.Target, dayBlocks: [Block]) -> Set<PlanDragKind> {
        guard let dragged, takesDrag(on: target, dayBlocks: dayBlocks) else { return [] }
        return [dragged.kind]
    }

    /// The task has an open block on this day.
    private func isOpenHere(todoID: UUID, dayBlocks: [Block]) -> Bool {
        dayBlocks.contains { $0.isOpen && $0.todo?.id == todoID }
    }

    // MARK: Plan's planning page

    /// "Today", "Tomorrow" or the weekday, for Remove from … and the hints.
    private var dayName: String { DayTitle(day: day, today: today).title }

    private var stripHint: String {
        guard let planning else { return "Drop here to do it anytime" }
        return planning.backlogIsEmpty ? "None" : "Drag a task here to do it anytime"
    }

    /// Plan's Remove from …, on open blocks that haven't started and anytime
    /// ones, or the Timeline's Delete Task.
    private var removal: BlockRemoval? {
        guard planning != nil else { return onDelete.map(BlockRemoval.deletingTask) }
        return BlockRemoval(
            title: "Remove from \(dayName)",
            allows: { $0.isRemovableFromPlan(today: today, now: clock.currentDate) },
            perform: { editing.remove($0, today: today, now: clock.currentDate) }
        )
    }

    /// On today, the planned time still ahead against the free time from now;
    /// otherwise everything committed. Free time is the working hours on the
    /// Settings range minus the day's busy events (`Block.capacity`).
    private func capacity(dayBlocks: [Block], settings: TimelineHours, busy: [Range<Int>]) -> DayCapacity {
        Block.capacity(
            on: day, from: dayBlocks, today: today, now: clock.currentDate, timeline: settings,
            working: WorkingHours(start: workStartHour, end: workEndHour), busy: busy
        )
    }

    // MARK: Planning from the backlog bubble

    /// Counts tasks planned from the bubble, for the haptic.
    @State private var plannedCount = 0

    /// Drops land on today and later days, on the front page only.
    private var acceptsDrops: Bool { isShown && day >= today }

    /// The empty strip shows while something it takes is dragged, in this
    /// window or another, so it can be dropped there, and while one dropped
    /// there waits on its estimate. While a grid drop waits on a popover too:
    /// the strip going as it opens would move the grid under its arrow (eng
    /// review R7).
    private func showsDropStrip(_ dayBlocks: [Block]) -> Bool {
        guard acceptsDrops else { return false }
        if takesDrag(on: .strip, dayBlocks: dayBlocks) { return true }
        guard let pendingDrop, pendingDrop.day == day else { return false }
        return pendingDrop.isAnytime || pendingDrop.style == .popover
    }

    /// A strip drop waiting on its estimate, on this page's day.
    private var pendingAnytime: PendingDrop? {
        pendingDrop.flatMap { $0.isAnytime && $0.day == day ? $0 : nil }
    }

    /// The waiting drop while it's a sheet. Writes go through, so the
    /// sheet's dismissal clears the drop.
    private var sheetDrop: Binding<PendingDrop?> {
        Binding(
            get: { pendingDrop?.style == .sheet ? pendingDrop : nil },
            set: { pendingDrop = $0 }
        )
    }

    /// Whether the day's blocks and events take clicks: not while a popover
    /// drop waits, whose dismissing click would also land on them.
    private var dayTakesClicks: Bool {
        EstimatePromptStyle.dayTakesClicks(whileWaiting: pendingDrop?.style)
    }

    /// The waiting drop's id while it's a popover.
    private var popoverDropID: UUID? {
        pendingDrop.flatMap { $0.style == .popover ? $0.id : nil }
    }

    /// Where the prompt shows. Read when a drop happens, and kept with it.
    private var promptHost: EstimatePromptStyle.Host {
        #if os(macOS)
        .mac
        #else
        UIDevice.current.userInterfaceIdiom == .pad ? .pad(regularWidth: sizeClass == .regular) : .phone
        #endif
    }

    /// The grid's popover for a timed drop on this page's day, pointing at
    /// the slot it was dropped on at the waiting ghost's guessed length, so
    /// it stays put while Custom changes the length (eng review R5).
    private func gridPrompt(hours: TimelineHours) -> DropPrompt? {
        guard let drop = pendingDrop, drop.style == .popover, drop.day == day,
              case .at(let minute) = drop.placement
        else { return nil }
        let length = PlanStyle.unknownEstimateGhostMinutes
        let start = BlockDrag.placedStart(atMinute: minute, minutes: length, hours: hours)
        return dropPrompt(for: drop, slot: start..<(start + length))
    }

    /// A popover drop's prompt. Dismissing it cancels the drop, but only
    /// while it's still this drop: a late dismissal never clears a newer one.
    private func dropPrompt(for drop: PendingDrop, slot: Range<Int>?) -> DropPrompt {
        DropPrompt(
            isPresented: Binding(
                get: { pendingDrop?.id == drop.id },
                set: { if !$0, pendingDrop?.id == drop.id { pendingDrop = nil } }
            ),
            content: AnyView(promptView(for: drop)),
            slot: slot
        )
    }

    /// The estimate prompt for a waiting drop, as a sheet or a popover.
    private func promptView(for drop: PendingDrop) -> some View {
        EstimatePrompt(
            title: drop.todo.title,
            presentation: drop.style == .popover ? .popover : .sheet,
            onChange: { pendingDrop?.minutes = $0 },
            onConfirm: { minutes in
                place(drop.todo, drop.placement, on: drop.day, minutes: minutes, viaPrompt: true)
                pendingDrop = nil
            },
            onCancel: { pendingDrop = nil }
        )
    }

    /// The grid's waiting ghost for a timed drop on its estimate prompt.
    private func pendingTimed(
        hours: TimelineHours, blocks: [Block], events: DayEvents
    ) -> (ghost: TimelineDrop.Ghost, start: Int)? {
        // The page moved on to the next date at midnight: the ghost isn't its.
        guard let drop = pendingDrop, drop.day == day else { return nil }
        let ghost = TimelineDrop.Ghost(title: drop.todo.title, minutes: drop.minutes)
        return switch drop.placement {
        case .at(let minute):
            (ghost, BlockDrag.placedStart(atMinute: minute, minutes: ghost.drawingMinutes, hours: hours))
        case .append:
            (ghost, appendedStart(on: day, minutes: ghost.drawingMinutes, hours: hours, blocks: blocks, events: events))
        case .anytime: nil
        }
    }

    private func currentBacklog() -> [Todo] {
        do {
            return Todo.backlog(from: try modelContext.fetch(Todo.openDescriptor), today: today)
        } catch {
            Self.logger.error("Fetching the backlog for a drop failed: \(error, privacy: .public)")
            return []
        }
    }

    /// A drop on the timeline or the strip, once its payload decoded or
    /// failed to. One that can't plan anything is ignored with a debug line.
    /// `dragID` names the drag it was made with, which may be over by now.
    private func handleDrop(_ landing: Landing, placement: Placement?, dragID: UUID?) {
        // Last, so a prompt this opens is reported first; a prompt that
        // waits for a popover to close reports it itself (`schedule`).
        var waits = false
        defer { if !waits { onPlanned(dragID) } }
        dragOverTimeline = false
        let backlog = currentBacklog()
        let dayBlocks = fetchedBlocks(on: day)
        let anytime = Block.anytime(on: day, from: dayBlocks, openFirst: false).filter(\.isOpen)
        let target: PlanDrop.Target = if case .anytime = placement { .strip } else { .grid }
        let arriving = arrivingRow(landing.item, on: target, dayBlocks: dayBlocks)
        // The strip never takes its own rows.
        let accepts: Set<PlanDragKind> = target == .strip && arriving == nil ? [.task] : [.task, .anytimeBlock]
        let route = PlanDrop.route(
            landing, shown: day, backlogIDs: Set(backlog.map(\.id)), anytimeIDs: Set(anytime.map(\.id)),
            movableID: arriving?.id, accepts: accepts
        )
        switch (route, placement) {
        case (.plan(let todoID), let placement?):
            if let todo = backlog.first(where: { $0.id == todoID }) {
                waits = schedule(todo, placement, dragID: dragID)
                return
            }
        case (.makeTimed(let blockID), .at(let minute)?):
            if let block = anytime.first(where: { $0.id == blockID }), land(block, atMinute: minute) { return }
        case (.moveHere, .at(let minute)?):
            if let arriving, land(arriving, atMinute: minute) { return }
        case (.moveHere, .anytime?):
            if let arriving, land(arriving, atMinute: nil) { return }
        default:
            break
        }
        Self.logger.debug("A timeline drop did nothing: \(String(describing: route), privacy: .public)")
    }

    /// The dropped payload's block when it's an open anytime one of another
    /// day that `target` takes, as the store has it now: the drag only knew
    /// it as it began.
    private func arrivingRow(_ item: PlanDragItem?, on target: PlanDrop.Target, dayBlocks: [Block]) -> Block? {
        guard case .anytimeBlock(let id)? = item?.source,
              let block = try? modelContext.fetch(FetchDescriptor<Block>(predicate: #Predicate { $0.id == id })).first,
              block.day != day, block.isOpen, block.isAnytime, let drag = PlanDragSession.Drag(row: block),
              PlanDrop.takes(
                  drag, on: target, day: day, today: today,
                  taskIsOpenHere: isOpenHere(todoID: drag.todoID, dayBlocks: dayBlocks)
              )
        else { return nil }
        return block
    }

    /// Lands a dropped strip row. On the grid (`minute`) it gets a time:
    /// where it was dropped, and on today no earlier than the first line
    /// after now, computed again since the hover (the minute may have rolled
    /// over). A row of another day moves here, timed or, on the strip (nil),
    /// still anytime. False when it no longer fits before the day's end,
    /// when the day has passed since the drag began, when it can't move
    /// (`Block.moveAnytime`), or when it didn't save.
    private func land(_ block: Block, atMinute minute: Double?) -> Bool {
        let now = clock.currentDate
        // Today as `now` has it by this page's rule: Plan turns at midnight,
        // the Timeline at its day start.
        let liveToday = planning == nil ? TimelineHours.day(startingAt: startHour).day(containing: now) : CalendarDay(now)
        guard PlanDrop.takesTimedDrop(on: day, today: today, liveToday: liveToday, now: now) else { return false }
        var start: Int?
        if let minute {
            let blocks = Block.timeline(on: day, from: fetchedBlocks(on: day))
            let hours = TimelineHours.day(startingAt: startHour).widened(toFit: blocks.compactMap(\.minuteSpan))
            let earliest = PlanDrop.earliestStart(on: day, today: today, liveToday: liveToday, now: now)
            start = PlanDrop.start(
                of: .anytimeBlock, atMinute: minute, minutes: block.plannedMinutes, hours: hours, earliest: earliest
            )
            guard start != nil else { return false }
        }
        let result: EditResult = if block.day == day, let start {
            editing.makeTimed(block, at: start)
        } else {
            editing.moveAnytime(block, to: day, at: start, today: max(today, liveToday), now: now)
        }
        guard result.changed else { return false }
        plannedCount += 1
        if start == nil { onLand(block.id) }
        return true
    }

    /// Plans `todo` at once when it has an estimate, else asks for one first.
    /// Over a waiting popover drop, or behind a prompt still waiting for one
    /// to close, the new prompt waits (`PromptSwap`): the popover is
    /// cancelled, and the prompt comes due `promptSwapDelay` later. True
    /// when it waits: it then calls `onPlanned` itself once it has opened
    /// or come to nothing, so Plan hears the prompt open first.
    private func schedule(_ todo: Todo, _ placement: Placement, dragID: UUID?) -> Bool {
        if let minutes = todo.estimateMinutes {
            place(todo, placement, on: day, minutes: minutes, viaPrompt: false)
            return false
        }
        let request = QueuedPrompt(todoID: todo.id, title: todo.title, placement: placement, day: day, dragID: dragID)
        guard case .later(let ticket) = promptSwap.ask(request, over: pendingDrop?.style) else {
            ask(todo, placement, on: day)
            return false
        }
        pendingDrop = nil
        Task { @MainActor in
            try? await Task.sleep(for: Self.promptSwapDelay)
            guard let queued = promptSwap.due(ticket) else { return }
            defer { onPlanned(queued.dragID) }
            let todo = currentBacklog().first { $0.id == queued.todoID }
            switch DuePrompt.resolve(
                day: queued.day, today: today, inBacklog: todo != nil, estimateMinutes: todo?.estimateMinutes
            ) {
            case .ask: if let todo { ask(todo, queued.placement, on: queued.day) }
            case .place(let minutes):
                if let todo { place(todo, queued.placement, on: queued.day, minutes: minutes, viaPrompt: false) }
            case .cancel(let stillInBacklog): couldntAdd(queued, stillInBacklog: stillInBacklog)
            }
        }
        return true
    }

    /// How long a new prompt waits for a cancelled popover to close: about
    /// its closing animation, as Plan waits after a drag ends.
    private static let promptSwapDelay: Duration = .milliseconds(400)

    /// The page left the front or went away while a prompt waited for a
    /// popover to close: it won't open, an add says so, and Plan lets go
    /// of the request.
    private func cancelQueuedPrompt() {
        guard let queued = promptSwap.cancel() else { return }
        couldntAdd(queued, stillInBacklog: currentBacklog().contains { $0.id == queued.todoID })
        onPlanned(queued.dragID)
    }

    /// An add that waited and won't happen says so; a drop says nothing,
    /// as drops never do.
    private func couldntAdd(_ queued: QueuedPrompt, stillInBacklog: Bool) {
        guard queued.placement.isAction else { return }
        announceEdit(PlanAnnouncement.couldntAdd(title: queued.title, stillInBacklog: stillInBacklog))
    }

    /// Opens the estimate prompt for `todo`, as a sheet or a popover.
    private func ask(_ todo: Todo, _ placement: Placement, on day: CalendarDay) {
        // Nothing waiting opens after this, the newest prompt.
        promptSwap.opened()
        // A new prompt never posts an earlier one's announcement.
        pendingAnnouncement = nil
        let style = EstimatePromptStyle.resolve(host: promptHost, origin: placement.promptOrigin)
        #if os(macOS)
        // A drop leaves the keyboard with the window the drag came from,
        // where Esc couldn't cancel this prompt.
        if style.takesKeyboard, let window = windowBox.window, !window.isKeyWindow {
            window.makeKeyAndOrderFront(nil)
        }
        #endif
        pendingDrop = PendingDrop(todo: todo, placement: placement, day: day, style: style)
        onPromptChange(true)
    }

    /// Plans the task on `day`, as Plan does: at the drop's grid line, after
    /// the day's last block, or anytime. `day` is the page's, or the one a
    /// prompt kept when the page has moved on since. Actions say where it
    /// went: right away, or once the estimate prompt has closed when the add
    /// went through it (`viaPrompt`).
    private func place(_ todo: Todo, _ placement: Placement, on day: CalendarDay, minutes: Int, viaPrompt: Bool) {
        let blocks = Block.timeline(on: day, from: fetchedBlocks(on: day))
        let settings = TimelineHours.day(startingAt: startHour)
        let hours = settings.widened(toFit: blocks.compactMap(\.minuteSpan))
        let events = DayEvents(events: calendarEvents?.events(on: day, hours: settings) ?? [], on: day, hours: settings)
        let start: Int? = switch placement {
        case .at(let minute): BlockDrag.placedStart(atMinute: minute, minutes: minutes, hours: hours)
        case .append: appendedStart(on: day, minutes: minutes, hours: hours, blocks: blocks, events: events)
        case .anytime: nil
        }
        let id = TimelineGeometry.clockIsBehind(day: day, today: today, now: clock.currentDate)
            ? nil : editing.plan(todo, on: day, startMinute: start, minutes: minutes, today: today)
        if let id {
            plannedCount += 1
            switch placement {
            case .anytime: onLand(id)
            // A prompt's day may not be this page's any more.
            case .append: if day == self.day { revealedID = id }
            case .at: break
            }
        }
        guard placement.isAction else { return }
        let dayName = DayTitle(day: day, today: today).title
        let text: String = if id == nil {
            PlanAnnouncement.couldntAdd(title: todo.title, stillInBacklog: currentBacklog().contains { $0.id == todo.id })
        } else if let start {
            PlanAnnouncement.added(title: todo.title, dayName: dayName, start: start, minutes: minutes, busy: events.busyTimed)
        } else {
            PlanAnnouncement.addedAnytime(title: todo.title, dayName: dayName)
        }
        if viaPrompt { pendingAnnouncement = text } else { announceEdit(text) }
    }

    /// An add that went through the estimate prompt is heard now, since a
    /// dismissing sheet would have cut it off.
    private func promptDismissed() {
        onPromptChange(false)
        postPendingAnnouncement()
    }

    /// Says what an add through a sheet did, once the sheet has closed.
    private func postPendingAnnouncement() {
        guard let text = pendingAnnouncement else { return }
        pendingAnnouncement = nil
        // High priority: the added task's bubble row disappears and takes
        // VoiceOver focus with it.
        announceEdit(text)
    }

    /// After the day's last block and past busy events; after now on today.
    private func appendedStart(
        on day: CalendarDay, minutes: Int, hours: TimelineHours, blocks: [Block], events: DayEvents
    ) -> Int {
        let earliest = day == today
            ? TimelineGeometry.minute(of: clock.currentDate, on: today).map(BlockDrag.firstLine(atOrAfter:))
            : nil
        return BlockDrag.appendedStart(
            after: blocks.compactMap(\.minuteSpan), avoiding: events.busy, minutes: minutes, hours: hours,
            earliest: earliest
        )
    }

    private func fetchedBlocks(on day: CalendarDay) -> [Block] {
        (try? modelContext.fetch(FetchDescriptor(predicate: Block.onDay(day)))) ?? []
    }

    /// Making tasks in empty space, on today and later days. Not on a past
    /// day: a task can't be planned before today (`Todo.plan`).
    private var create: TimelineCreate? {
        guard day >= today else { return nil }
        // The ghost only on the page whose day the slot is for.
        let slot = newTask.flatMap { $0.day == day ? $0 : nil }
        return TimelineCreate(
            pending: slot.map { ($0.start, $0.minutes) },
            pendingLogs: slot?.done == true,
            logs: { logDefault(start: $0, minutes: $1) == true },
            begin: beginNewTask(at:minutes:)
        )
    }

    /// Whether a new task at `start` for `minutes` offers the Done toggle, and
    /// its default: on the Timeline's today only, for a slot that has
    /// started. Plan's planning page never ticks, so it only plans.
    private func logDefault(start: Int, minutes: Int) -> Bool? {
        guard planning == nil else { return nil }
        return Todo.logDefault(day: day, startMinute: start, minutes: minutes, today: today, now: clock.currentDate)
    }

    /// Where the day in Settings ends, 6:00 the next morning by default: a
    /// new task's block stops there.
    private var dayEnd: Int { TimelineHours.day(startingAt: startHour).endMinute }

    /// Asks for a new task at `start`: for `minutes` a drag sized, or nil
    /// for the default length, which the sheet's chips change. The Done
    /// toggle's default is decided here, once.
    private func beginNewTask(at start: Int, minutes: Int?) {
        let length = minutes ?? HoldCreate.defaultMinutes
        newTask = NewTaskSlot(
            day: day, start: start, minutes: length, isRanged: minutes != nil,
            done: logDefault(start: start, minutes: length)
        )
    }

    /// Log Work Done's sheet, on the range ending by now. Its bounds are
    /// taken now, not from the minute the timeline last drew.
    private func beginLog(hours: TimelineHours) {
        guard !TimelineGeometry.clockIsBehind(day: day, today: today, now: clock.currentDate),
              let nowMinute = TimelineGeometry.minute(of: clock.currentDate, on: today),
              let range = HoldCreate.LogRange.initial(nowMinute: nowMinute, hours: hours)
        else {
            announceEdit("Nothing to log yet today")
            return
        }
        pendingAnnouncement = nil
        newTask = .log(day: day, range: range)
    }

    /// Saves the new task and its block, reveals it, and says where it went
    /// once the sheet has closed. True when the sheet is done: saved, or
    /// refused for good (the day passed, no room), which says why. False only
    /// for a failed save, which a retry may fix.
    private func addNewTask(titled title: String) -> Bool {
        guard let slot = newTask else { return true }
        // The block stops at the day's end and the estimate keeps the picked
        // length. A sized range already stops there and is its own estimate.
        let minutes = slot.isRanged ? slot.minutes : max(1, min(slot.minutes, dayEnd - slot.start))
        let logs = slot.done ?? false
        do {
            let block = try withAnimation(reduceMotion ? nil : TimelineStyle.dropAnimation) {
                try Todo.createPlanned(
                    title: title, on: slot.day, startMinute: slot.start, minutes: minutes,
                    estimateMinutes: slot.isRanged ? nil : slot.minutes, today: today, done: logs,
                    now: clock.currentDate, in: modelContext
                )
            }
            guard let block else {
                Self.logger.debug("A task made on the timeline was refused: its day passed, it didn't fit or its log went stale")
                pendingAnnouncement = logs
                    ? "Couldn't log \(title): its time is no longer before now"
                    : "Couldn't add \(title): its day has passed or there's no room before the day ends"
                newTask = nil
                return true
            }
            editing.registerCreation(of: block)
            if slot.day == day { revealedID = block.id }
            let start = TimelineHours.label(forMinute: slot.start)
            pendingAnnouncement = logs
                ? "\(title) logged, \(start) – \(TimelineHours.label(forMinute: BlockLength.end(start: slot.start, minutes: minutes)))"
                : "\(title) added at \(start)"
            newTask = nil
            return true
        } catch {
            Self.logger.error("Saving a task made on the timeline failed: \(error, privacy: .public)")
            return false
        }
    }

    /// The move-and-resize tip describes gestures; VoiceOver and Switch
    /// Control users move and resize with the blocks' actions instead, and
    /// the tip would only be one more stop in their way through the timeline.
    /// Today's front page only: the tip points at today's first missed block.
    private var showsMoveTip: Bool { isShown && isToday && planning == nil && !voiceOver && !switchControl }

    /// Sends an open timed block to the strip, which shows it landing.
    private func moveToAnytime(_ block: Block) -> EditResult {
        guard !TimelineGeometry.clockIsBehind(day: day, today: today, now: clock.currentDate) else {
            Self.logger.debug("Move to Anytime refused: the clock hasn't caught up with midnight")
            return .unchanged
        }
        let result = editing.makeAnytime(block)
        if result.changed { onLand(block.id) }
        return result
    }

    /// Where Move to Timeline puts an anytime block: after the day's last
    /// block, and on today after now too, past busy events where it can (as
    /// Add to … on Plan), or nil when it wouldn't fit before midnight.
    private func timelineStart(for block: Block, hours: TimelineHours, blocks: [Block], events: DayEvents) -> Int? {
        timelineStart(minutes: block.plannedMinutes, hours: hours, blocks: blocks, events: events)
    }

    private func timelineStart(minutes: Int, hours: TimelineHours, blocks: [Block], events: DayEvents) -> Int? {
        guard !TimelineGeometry.clockIsBehind(day: day, today: today, now: clock.currentDate) else {
            return nil
        }
        let earliest = isToday
            ? TimelineGeometry.minute(of: clock.currentDate, on: today).map(BlockDrag.firstLine(atOrAfter:))
            : nil
        return BlockDrag.appendedStartIfFits(
            after: blocks.compactMap(\.minuteSpan), avoiding: events.busy, minutes: minutes,
            hours: hours, earliest: earliest
        )
    }
}

// MARK: - Previews

#if DEBUG
/// The Timeline tab over an in-memory store with `blocks` on `day`, at a fixed time.
private struct TodayPreview: View {
    typealias Sample = (title: String, start: Int?, minutes: Int, outcome: Block.Outcome?)

    let container: ModelContainer
    let clock: DayClock
    let defaults: UserDefaults
    /// Nil without events, like a Today with no store.
    let calendarEvents: CalendarEventStore?

    init(
        day: DateComponents = DateComponents(year: 2026, month: 10, day: 30),
        hour: Int, minute: Int = 0, hours: TimelineHours = .default, working: WorkingHours = .default,
        blocks: [Sample],
        decorate: ([Todo]) -> Void = { _ in },
        events: (Date) -> [CalendarEvent] = { _ in [] }
    ) {
        var components = day
        components.hour = hour
        components.minute = minute
        let now = Calendar.current.date(from: components)!
        container = try! AppSchema.inMemoryContainer()
        var todos: [Todo] = []
        for sample in blocks {
            let todo = Todo(title: sample.title)
            container.mainContext.insert(todo)
            let block = Block(todo: todo, day: CalendarDay(now), startMinute: sample.start, plannedMinutes: sample.minutes)
            container.mainContext.insert(block)
            if sample.outcome == .done { block.markDone(at: now) } else { block.outcome = sample.outcome }
            todos.append(todo)
        }
        decorate(todos)
        let samples = events(now)
        calendarEvents = samples.isEmpty ? nil : CalendarEventStore(fixedEvents: samples)
        clock = DayClock(now: { now })
        defaults = UserDefaults(suiteName: "TodayPreview.\(hours.start)-\(hours.end).\(working.start)-\(working.end)")!
        defaults.set(hours.start, forKey: TimelineHours.startKey)
        defaults.set(working.start, forKey: WorkingHours.startKey)
        defaults.set(working.end, forKey: WorkingHours.endKey)
    }

    var body: some View {
        NavigationStack { TimelineTab() }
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

/// The day starts at 9:00, but a block at 8:30 widens it to start at 8:00.
#Preview("Edge of range") {
    TodayPreview(hour: 12, hours: .day(startingAt: 9), blocks: [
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
