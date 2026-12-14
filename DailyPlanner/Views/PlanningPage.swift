import SwiftData
import SwiftUI

/// Page 3 of the evening session: the planned day as on the Timeline
/// (`DayPage`, in its planning mode), with the backlog more prominent than
/// the Timeline's bubble: a drawer that opens at medium height on iPhone, a
/// pane beside the day on iPad and the Mac. Tasks the review marked for the
/// day come first, under their own heading, then each goal of the day's week
/// with its tasks. Dragging a task onto the
/// timeline or the Anytime strip plans it, asking for an estimate when it
/// has none; a hold on empty grid makes a new task there.
struct PlanningPage: View {
    /// The planned day: today or tomorrow.
    let day: CalendarDay
    /// "For Tomorrow" or "For Today": the marked tasks' heading.
    let markedTitle: String
    /// "Tomorrow" or "Today", for the rows' Add to … actions.
    let dayName: String
    /// The applied one, not the stored one: a planning day another device
    /// changed mustn't regroup the tasks of a session under way.
    let planningDay: PlanningDay
    /// Opens a block's task, on the Plan tab's stack.
    let onOpen: (Block) -> Void

    @Environment(DayClock.self) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Every open todo: the backlog is all of them, whatever their age.
    @Query(Todo.openDescriptor) private var openTodos: [Todo]

    /// The backlog task being dragged, for the day's timeline and strip.
    @State private var dragged: TimelineDrop.Ghost?
    /// Which drag `dragged` belongs to, so a drag's delayed end only clears its own.
    @State private var dragID = UUID()
    /// A row's Add to … action, for the day to carry out.
    @State private var addRequest: BacklogAdd?
    /// The block that last landed in the strip.
    @State private var landingID: UUID?
    /// A timeline block is lifted, which a tap waits out.
    @State private var blockLifted = false
    @ScaledMetric private var backlogWidth = PlanStyle.backlogWidth
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var drawerDetent = PlanDrawerDetent.medium
    /// Where a drag's collapse found the drawer, to go back after the drop.
    @State private var detentBeforeDrag: PlanDrawerDetent?
    /// The estimate prompt is up: the drawer stays down until it closes, so
    /// the waiting ghost stays in sight.
    @State private var promptIsOpen = false
    @State private var paneHeight: CGFloat = 0
    @ScaledMetric(relativeTo: .headline) private var drawerPeekHeight = PlanStyle.drawerPeekHeight
    #endif

    private var backlog: [Todo] { Todo.backlog(from: openTodos, today: clock.today) }

    var body: some View {
        let sections = Todo.planningSections(
            backlog, for: day, today: clock.today, planningDay: planningDay
        )
        layout(sections: sections, count: sections.count)
    }

    @ViewBuilder
    private func layout(sections: PlanningSections, count: Int) -> some View {
        #if os(iOS)
        if sizeClass == .compact {
            dayPage(backlogIsEmpty: count == 0)
                // Runs on under the floating drawer and the tab bar, as the
                // Timeline does; the inset lets the last hour scroll clear of
                // the peeking drawer.
                .safeAreaPadding(.bottom, drawerPeekHeight + 2 * PlanStyle.drawerBottomMargin)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paneHeight = $0 }
                .overlay(alignment: .bottom) {
                    PlanDrawer(
                        detent: $drawerDetent, taskCount: count,
                        paneHeight: paneHeight - PlanStyle.drawerBottomMargin, peekHeight: drawerPeekHeight,
                        onUserMove: { detentBeforeDrag = nil }
                    ) { list(sections, capturesHere: false) }
                    .padding(.horizontal, PlanStyle.drawerSideMargin)
                    .padding(.bottom, PlanStyle.drawerBottomMargin)
                }
                .onAppear { drawerDetent = count == 0 ? .peek : .medium }
                .onChange(of: count == 0) { _, isEmpty in
                    detentBeforeDrag = nil
                    withAnimation(PlanStyle.drawerAnimation(reduceMotion: reduceMotion)) {
                        drawerDetent = isEmpty ? .peek : .medium
                    }
                }
        } else {
            twoPanes(sections: sections, count: count)
        }
        #else
        twoPanes(sections: sections, count: count)
        #endif
    }

    private func twoPanes(sections: PlanningSections, count: Int) -> some View {
        HStack(spacing: 0) {
            BacklogPane(count: count) { list(sections, capturesHere: true) }
                .frame(width: backlogWidth)
            Divider()
            dayPage(backlogIsEmpty: count == 0)
        }
    }

    private func dayPage(backlogIsEmpty: Bool) -> some View {
        DayPage(
            day: day, isShown: true, landing: landingID, onLand: { landingID = $0 },
            onOpen: { if !blockLifted { onOpen($0) } }, onBlockLift: blockLiftChanged, onRowDrag: rowDragChanged,
            dragged: dragged, addRequest: addRequest, onPlanned: endDrag,
            onPromptChange: promptChanged,
            planning: DayPage.Planning(backlogIsEmpty: backlogIsEmpty)
        )
    }

    private func list(_ sections: PlanningSections, capturesHere: Bool) -> some View {
        PlanBacklogList(
            sections: sections, markedTitle: markedTitle, dayName: dayName,
            capturesHere: capturesHere, inDrawer: !capturesHere,
            onDragStart: beginDrag,
            onAdd: { addRequest = BacklogAdd(todoID: $0.id, anytime: false) },
            onAddAnytime: { addRequest = BacklogAdd(todoID: $0.id, anytime: true) }
        )
        .modifier(DragEndReader(onEnd: endDragAfterCancel))
    }

    // MARK: Dragging

    /// Idempotent but for its id: iPad reports a drag twice, both before it ends.
    private func beginDrag(_ todo: Todo) {
        dragID = UUID()
        dragged = TimelineDrop.Ghost(title: todo.title, minutes: todo.estimateMinutes, kind: .task)
        lowerDrawer()
    }

    /// A drop or an add was handled: the drawer comes back.
    private func endDrag() {
        dragged = nil
        addRequest = nil
        restoreDrawer()
    }

    /// A drag ended, dropped or not; a drop's own handler runs a moment later.
    private func endDragAfterCancel() {
        let ended = dragID
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            if dragged != nil, dragID == ended { endDrag() }
        }
    }

    /// A lifted block and the bottom auto-scroll zone would be under the
    /// drawer, so it goes down for the drag and back after it.
    private func blockLiftChanged(_ lifted: Bool) {
        blockLifted = lifted
        if lifted { lowerDrawer() } else { restoreDrawer() }
    }

    /// A strip row dragged towards the grid would be under the drawer too.
    /// Before iOS 27 an undropped drag's end goes unreported, and the drawer
    /// stays down until it's pulled up, or a drop or a lift ends.
    /// A backlog drag left over from before lets go (`DayPage.onRowDrag`).
    private func rowDragChanged(_ dragging: Bool) {
        if dragging {
            dragged = nil
            lowerDrawer()
        } else {
            restoreDrawer()
        }
    }

    private func lowerDrawer() {
        #if os(iOS)
        guard sizeClass == .compact, drawerDetent != .peek else { return }
        detentBeforeDrag = drawerDetent
        withAnimation(PlanStyle.drawerAnimation(reduceMotion: reduceMotion)) { drawerDetent = .peek }
        #endif
    }

    private func promptChanged(_ isOpen: Bool) {
        #if os(iOS)
        promptIsOpen = isOpen
        if !isOpen { restoreDrawer() }
        #endif
    }

    private func restoreDrawer() {
        #if os(iOS)
        guard !promptIsOpen, let detent = detentBeforeDrag else { return }
        detentBeforeDrag = nil
        withAnimation(PlanStyle.drawerAnimation(reduceMotion: reduceMotion)) { drawerDetent = detent }
        #endif
    }
}
