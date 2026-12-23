import os
import SwiftData
import SwiftUI

/// The Timeline tab: one day at a time, like Calendar's day view. Swipe left
/// for the next day and right for the one before, use the chevrons beside
/// the title, or pull past either end of the timeline (`DayFlow`). Today,
/// the default, is the Timeline's today (`DayClock.timelineToday`), which
/// turns at the day start, not midnight: the pager holds an offset from it,
/// not a date. Any other day stays the day it was: when today turns, its
/// offset shifts by the days that passed.
///
/// The pages are `DayPage`s in a horizontal paging scroll view, so a page
/// follows the finger. Paging stops while a block is lifted, so a block drag
/// never turns the page under it, and while a drop waits on its estimate
/// popover.
struct TimelineTab: View {
    /// How many days either side of today the pager reaches.
    static let reach = 730

    /// The Evening session card under the pages, while `showsCue`.
    var evening = EveningStatus()
    /// The card's Start: the Plan tab opens.
    var startEvening: () -> Void = {}

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.undoManager) private var undoManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The scroll view's page, as an offset from today. Nil mid-scroll,
    /// between pages.
    @State private var position: Int? = 0
    /// The front page's offset from today: `position`'s last page, so the
    /// title and the front page don't snap back to today mid-scroll.
    @State private var offset = 0
    @State private var blockLifted = false
    /// A drop waits on its estimate popover, so the pager stops paging: a
    /// sideways swipe would take the page away under it.
    @State private var popoverIsOpen = false
    /// The block whose task is open, pushed on the tab's stack.
    @State private var openedBlock: Block?
    /// Shown when deleting a task here fails to save.
    @State private var failures = SaveFailureAlert()
    /// The window's, for undo: ⌘Z also works from another tab.
    @Environment(\.saveFailures) private var windowFailures
    /// The block Move to Anytime last sent to a strip.
    @State private var landingID: UUID?
    @Query(Todo.openDescriptor) private var openTodos: [Todo]
    @AppStorage(PlanningDay.key) private var planningWeekday = PlanningDay.default.weekday
    @State private var bubble = BubbleState.closed
    /// The drag begun in this window, out of the bubble or a strip. What the
    /// front page takes is the session's, which every window shares.
    @State private var windowDrag = WindowDrag()
    /// A bubble row's Add to … action, for the front page.
    @State private var addRequest: BacklogAdd?
    /// The page a flow turned to, and how, so it starts at the end the pull
    /// came through. Gone once another page is in front.
    @State private var flowLanding: FlowLanding?

    struct FlowLanding: Equatable {
        var page: Int
        var landing: TimelineFlow.Landing
    }

    /// The backlog bubble. While a task is dragged out of it, it's hidden but
    /// kept, so the drag's source stays in the hierarchy.
    enum BubbleState {
        case closed, open, hiddenForDrag
    }
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Timeline")

    private func day(_ offset: Int) -> CalendarDay {
        clock.timelineToday.adding(days: offset)
    }

    private var dayTitle: DayTitle { DayTitle(day: day(offset), today: clock.timelineToday) }

    /// The bubble's rows: tasks the evening review marked for a day first,
    /// then the goals of the shown day's week.
    private var backlog: PlanningSections {
        Todo.bubbleSections(
            Todo.backlog(from: openTodos, today: clock.timelineToday), for: day(offset), today: clock.timelineToday,
            planningDay: PlanningDay(weekday: planningWeekday)
        )
    }

    /// A task can be planned on the shown day: today or later
    /// (`Todo.plan`). A past day offers no backlog to drag or add from.
    private var plansShownDay: Bool { day(offset) >= clock.timelineToday }

    private var editing: BlockEditing {
        BlockEditing(
            context: modelContext, undoManager: undoManager, undoFailures: windowFailures, reduceMotion: reduceMotion,
            logger: Self.logger
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            if pinsTitle { pinnedTitle }
            // The card's inset is on the pager, so the day pages end at its
            // top and the last hour scrolls clear of it. The bubble goes
            // over the inset, so it keeps its height while the card shows.
            pager
                .safeAreaInset(edge: .bottom, spacing: 0) { eveningCue }
                .overlay(alignment: .topTrailing) { bubbleLayer }
        }
        .animation(Motion.settle(reduceMotion: reduceMotion), value: evening.showsCue)
        .navigationDestination(item: $openedBlock) { block in
            OpenedBlockDetail(
                block: block, actions: detailActions(for:), deletesPlannedTask: true, close: { openedBlock = nil }
            )
        }
        .saveFailureAlert($failures, rearmedBySavesOf: modelContext)
        .navigationTitle(dayTitle.title)
        #if os(iOS)
        // Inline on iPhone, with the date under it and a chevron either side:
        // the timeline is the screen, so the title doesn't take a row of its
        // own. On iPad the floating tab bar holds the bar's centre, so the
        // title is a row above the grid instead (`pinnedTitle`), as Review's is.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !pinsTitle {
                ToolbarItem(placement: .principal) { compactTitle }
                    .sharedBackgroundVisibility(.hidden)
            }
            // On iPad the pinned title row has its own.
            if offset != 0, !pinsTitle {
                ToolbarItem(placement: .topBarLeading) { todayButton }
            }
            ToolbarItem(placement: .topBarTrailing) { backlogButton }
        }
        #else
        .navigationSubtitle(dayTitle.subtitle)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button("Previous Day", systemImage: "chevron.left") { go(to: offset - 1) }
                    .keyboardShortcut(.leftArrow, modifiers: .command)
                Button("Next Day", systemImage: "chevron.right") { go(to: offset + 1) }
                    .keyboardShortcut(.rightArrow, modifiers: .command)
            }
            ToolbarItem {
                todayButton
                    .keyboardShortcut("t", modifiers: .command)
                    .disabled(offset == 0)
            }
            ToolbarItem { backlogButton }
        }
        #endif
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(-Self.reach...Self.reach, id: \.self) { page in
                    DayPage(
                        day: day(page), isShown: page == offset, landing: landingID,
                        onLand: { landingID = $0 }, onOpen: open, onBlockLift: { blockLifted = $0 },
                        onRowDragBegin: beginRowDrag, onRowDragEnd: endRowDrag,
                        dragged: page == offset ? windowDrag.session.current : nil,
                        addRequest: page == offset ? addRequest : nil,
                        onPlanned: planned,
                        onPopoverChange: { popoverIsOpen = $0 },
                        onDelete: delete,
                        flow: flow(for: page)
                    )
                    #if os(macOS)
                    // The pager's own height: the container's reaches up under
                    // the toolbar, which put the Anytime strip half under it.
                    .containerRelativeFrame(.horizontal)
                    #else
                    .containerRelativeFrame([.horizontal, .vertical])
                    #endif
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $position)
        .scrollIndicators(.hidden)
        .scrollDisabled(blockLifted || popoverIsOpen)
        .onChange(of: position) { _, page in
            if let page { offset = page }
        }
        // Before iOS 27 and macOS 26 a cancelled drag never says it ended
        // (`DragEndReader`), so the next tap lets go of one left over, from
        // whichever window.
        .simultaneousGesture(TapGesture().onEnded { clearLeftover() }, isEnabled: windowDrag.session.leftover() != nil)
        .onChange(of: windowDrag.session.current?.id) { _, id in dragChanged(to: id) }
        // The bubble or strip this window's drag came from goes with the view.
        .onDisappear { letGo() }
        // A page that went while a block was lifted can't say it was let go,
        // and a drag cancelled outside the timeline never says it ended.
        .onChange(of: offset) {
            if let flowLanding, flowLanding.page != offset { self.flowLanding = nil }
            blockLifted = false
            popoverIsOpen = false
            letGo()
            if !plansShownDay, bubble == .open { withAnimation(bubbleAnimation) { bubble = .closed } }
        }
        // Midnight can make the shown day a past one under an open bubble.
        .onChange(of: plansShownDay) { _, plans in
            if !plans, bubble == .open { withAnimation(bubbleAnimation) { bubble = .closed } }
        }
        // Today follows midnight; any other day keeps its date, so its offset
        // moves by the days that passed.
        .onChange(of: clock.timelineToday) { old, new in
            guard offset != 0 else { return }
            let passed = old.distance(to: new)
            let page = min(max(offset - passed, -Self.reach), Self.reach)
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                offset = page
                position = page
            }
        }
    }

    @ViewBuilder
    private var eveningCue: some View {
        if evening.showsCue {
            EveningCue(status: evening, onStart: startEvening)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: Backlog bubble

    private var backlogButton: some View {
        Button("Backlog", systemImage: bubble == .open ? "tray.fill" : "tray") {
            clearLeftover()
            withAnimation(bubbleAnimation) { bubble = bubble == .open ? .closed : .open }
        }
        .accessibilityValue(bubble == .open ? "Open" : "")
        .accessibilityHint(plansShownDay ? "Shows tasks to drag onto the day" : "Tasks are planned from today on")
        .disabled(!plansShownDay && bubble != .open)
    }

    /// Grows from the button and shrinks back into it; a crossfade under
    /// Reduce Motion.
    private var bubbleAnimation: Animation {
        reduceMotion ? Motion.fade : .smooth(duration: 0.32)
    }

    /// The bubble over the top of the page, and while it's open, a clear
    /// layer under it that closes it on a tap anywhere else.
    private var bubbleLayer: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topTrailing) {
                if bubble == .open {
                    Color.clear
                        .contentShape(.rect)
                        .onTapGesture { withAnimation(bubbleAnimation) { bubble = .closed } }
                        .accessibilityHidden(true)
                }
                if bubble != .closed {
                    let isOpen = bubble == .open
                    BacklogBubble(
                        sections: backlog, dayName: dayTitle.title,
                        onDragStart: beginDrag,
                        onAdd: { todo, anytime in
                            letGo()
                            addRequest = BacklogAdd(todoID: todo.id, anytime: anytime)
                            withAnimation(bubbleAnimation) { bubble = .closed }
                        }
                    )
                    .frame(
                        width: min(proxy.size.width - 2 * Spacing.l, TimelineStyle.bubbleMaxWidth),
                        height: max(proxy.size.height * TimelineStyle.bubbleHeightFraction, TimelineStyle.bubbleMinHeight)
                    )
                    .padding(.horizontal, Spacing.l)
                    .padding(.top, Spacing.s)
                    .scaleEffect(isOpen || reduceMotion ? 1 : 0.05, anchor: .topTrailing)
                    .opacity(isOpen ? 1 : 0)
                    .allowsHitTesting(isOpen)
                    .accessibilityHidden(!isOpen)
                    .transition(
                        reduceMotion ? .opacity : .scale(scale: 0.05, anchor: .topTrailing).combined(with: .opacity)
                    )
                    .modifier(DragEndReader(onEnd: endDragAfterCancel))
                }
            }
        }
    }

    /// A row's drag began: the bubble gets out of the way, so the strip and
    /// the grid under it can take the drop. Idempotent but for its id: iPad
    /// reports a drag twice, both before it ends.
    private func beginDrag(_ todo: Todo) {
        windowDrag.begin(PlanDragSession.Drag(task: todo))
        withAnimation(bubbleAnimation) { bubble = .hiddenForDrag }
    }

    /// A strip row's drag began, which lets go of a bubble a leftover drag
    /// kept hidden.
    private func beginRowDrag(_ block: Block) {
        guard let drag = PlanDragSession.Drag(row: block) else { return }
        windowDrag.begin(drag)
        tidyUp()
    }

    /// A strip row's drag ended, dropped or not. It stays the shared drag a
    /// moment, so the empty strip it may have been dropped on in another
    /// window doesn't go and come back as the row lands.
    private func endRowDrag() {
        let session = windowDrag.session, ended = windowDrag.release()
        Task { @MainActor in
            try? await Task.sleep(for: PlanDragSession.endDelay)
            session.end(ended)
        }
    }

    /// A drop (its drag's id) or an add (nil) was handled.
    private func planned(_ dragID: UUID?) {
        if windowDrag.handled(dragID) { tidyUp() }
        addRequest = nil
    }

    /// This window's drag, if any, is a leftover or has nowhere to go back
    /// to. Another window's stays.
    private func letGo() {
        windowDrag.letGo()
        tidyUp()
        addRequest = nil
    }

    /// A click lets go of a drag left over (`PlanDragSession.leftover`).
    private func clearLeftover() {
        windowDrag.clicked()
        tidyUp()
        addRequest = nil
    }

    /// Drops the bubble a drag out of it kept hidden.
    private func tidyUp() {
        if bubble == .hiddenForDrag { bubble = .closed }
    }

    /// The shared drag changed: this window's was dropped in another, or
    /// another window began one, whose drop an open bubble here would cover.
    private func dragChanged(to id: UUID?) {
        if windowDrag.lost() { tidyUp() }
        #if os(macOS)
        if id != nil, id != windowDrag.id, bubble == .open { withAnimation(bubbleAnimation) { bubble = .closed } }
        #endif
    }

    /// A drag ended, dropped or not. A drop's own handler runs after its
    /// payload decodes, so this waits a moment and only clears the drag that
    /// ended if it's still there, not one begun meanwhile.
    private func endDragAfterCancel() {
        let ended = windowDrag.id
        Task { @MainActor in
            try? await Task.sleep(for: PlanDragSession.endDelay)
            if windowDrag.ended(ended) { tidyUp() }
        }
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
        HStack(spacing: Spacing.xs) {
            chevron(by: -1)
            VStack(alignment: .leading, spacing: Spacing.half) {
                Text(dayTitle.title)
                    .font(TypeScale.largeTitle)
                Text(dayTitle.subtitle)
                    .font(TypeScale.subhead)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            chevron(by: 1)
            Spacer(minLength: 0)
            if offset != 0 { todayButton.buttonStyle(.bordered) }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.s)
    }

    /// iPhone's title in the bar: ‹ Today / Saturday, 21 November ›.
    private var compactTitle: some View {
        HStack(spacing: Spacing.xs) {
            chevron(by: -1)
            VStack(spacing: 0) {
                Text(dayTitle.title)
                    .font(TypeScale.heading)
                Text(dayTitle.subtitle)
                    .font(TypeScale.label)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            chevron(by: 1)
        }
    }

    /// A small ‹ or › that steps one day, with a full-size target.
    private func chevron(by step: Int) -> some View {
        Button {
            go(to: offset + step)
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(TypeScale.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(step < 0 ? "Previous Day" : "Next Day")
        .disabled(!(-Self.reach...Self.reach).contains(offset + step))
    }

    private var todayButton: some View {
        Button("Today") { go(to: 0) }
            .accessibilityHint("Shows today on the timeline")
    }

    /// The flow on `page`: turning moves the pager without its sideways
    /// slide, since the timeline slides the new day in from the end the pull
    /// came through (`TimelineScroller.land`).
    private func flow(for page: Int) -> TimelineFlow {
        TimelineFlow(
            previousName: DayTitle(day: day(page - 1), today: clock.timelineToday).title,
            nextName: DayTitle(day: day(page + 1), today: clock.timelineToday).title,
            landing: flowLanding?.page == page ? flowLanding?.landing : nil,
            onTurn: { turn in
                let target = page + (turn == .next ? 1 : -1)
                guard page == offset, (-Self.reach...Self.reach).contains(target) else { return }
                flowLanding = FlowLanding(page: target, landing: TimelineFlow.Landing(turn: turn))
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { position = target }
            }
        )
    }

    private func go(to page: Int) {
        guard (-Self.reach...Self.reach).contains(page), page != offset else { return }
        withAnimation(reduceMotion ? nil : Motion.settle) { position = page }
    }

    private func open(_ block: Block) {
        guard !blockLifted else { return }
        openedBlock = block
    }

    /// Delete Task from a block's or strip row's menu, or VoiceOver: the whole
    /// task goes, with its other blocks (`Todo.delete`). No question first, as
    /// on the Backlog's rows: Undo puts it back. A failed save keeps the
    /// change pending and still offers Undo.
    private func delete(_ block: Block) -> EditResult {
        guard !block.isGone, let todo = block.todo else { return .unchanged }
        let animation = reduceMotion ? TimelineStyle.reducedTickAnimation : TimelineStyle.dropAnimation
        let undo = failures.attemptUndoable(logger: Self.logger, "Deleting a todo") {
            try withAnimation(animation) {
                try todo.deleteUndoably(
                    includingPlanned: true, today: clock.timelineToday, now: clock.currentDate, in: modelContext
                )
            }
        }
        guard let undo else { return .unchanged }
        if let undoManager {
            undo.register(
                on: undoManager, in: modelContext, animation: animation, failures: windowFailures.binding,
                logger: Self.logger
            )
        }
        return modelContext.hasChanges ? .unsaved : .saved
    }

    /// "Move to Anytime" for the open timed block the detail was opened from:
    /// on iPhone and iPad a timeline block has no menu, since its long press
    /// lifts it. Gone once it's anytime; the detail stays open.
    private func detailActions(for block: Block) -> [TodoDetailView.BlockAction] {
        guard block.isReschedulable else { return [] }
        return [TodoDetailView.BlockAction(title: "Move to Anytime") {
            let name = block.todo?.title ?? ""
            // Read again: another window may have moved or deleted it since.
            guard !block.isGone, block.isReschedulable else { return }
            guard !TimelineGeometry.clockIsBehind(day: block.day, today: clock.timelineToday, now: clock.currentDate) else {
                Self.logger.debug("Move to Anytime refused: the clock hasn't caught up with midnight")
                return
            }
            let result = editing.makeAnytime(block)
            if result.changed { landingID = block.id }
            if let message = result.announcement("\(name) moved to anytime") { announceEdit(message) }
        }]
    }
}

/// Reports the end of a drag that began inside, where the system tells
/// (iOS 27, macOS 26). Before that a cancelled drag clears at the next tap or
/// bubble tap in any window's Timeline, or as its own window's page changes.
/// Plan's planning page uses it too.
struct DragEndReader: ViewModifier {
    let onEnd: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 27.0, macOS 26.0, *) {
            content.onDragSessionUpdated { session in
                if case .ended = session.phase { onEnd() }
            }
        } else {
            content
        }
    }
}
