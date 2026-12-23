import SwiftData
import SwiftUI

/// Tasks committed to the day without a time, in a strip above the timeline.
/// The chrome (bar background and hairline) is the caller's.
///
/// Applies the timeline's Dynamic Type cap above `AnytimeStripContent`, whose
/// `@ScaledMetric`s need to read the capped size so "Anytime" stays on the
/// block column.
struct AnytimeStrip: View {
    let blocks: [Block]
    /// Drawn as a muted row when there are no blocks: Plan's strip always
    /// shows. Nil draws nothing in its place; Today hides an empty strip.
    var emptyHint: String?
    /// VoiceOver's hint on the empty row, for the path without a drag.
    var emptyAccessibilityHint: String?
    /// A block that just landed in the strip: once `blocks` holds it, the
    /// strip scrolls to it and tints it briefly. The parent's, since a saved
    /// insert reaches `@Query` a pass later.
    var landing: UUID?
    /// A timeline block held over the strip (`AnytimeMove.onHover`): the
    /// strip lights for it as for a hovering backlog task.
    var lifted: TimelineDrop.Ghost?
    /// How tall the rows may grow when the strip's arrow expands it: 3/5 of
    /// the page. Nil offers no arrow; the rows scroll at the cap.
    var expandedLimit: CGFloat?
    var actions: Actions

    /// What the strip's rows can do. Each is optional, so a call site names
    /// only what it uses.
    struct Actions {
        /// Ticks a row. Nil draws no checkbox (Plan, which doesn't tick).
        var toggle: ((Block) -> Void)?
        /// Opens a row's task on a tap. Nil leaves rows untappable; both tabs pass one.
        var open: ((Block) -> Void)?
        /// Offered on open rows: a VoiceOver action, and a context menu on
        /// every platform. On iOS that's a long-press menu, which timeline
        /// blocks can't have (their long press lifts them).
        var removal: BlockRemoval?
        /// Takes backlog tasks, and other days' rows, dragged onto the strip.
        var drop: AnytimeDrop?
        /// "Move to Timeline" on open rows, in the same menu and as a
        /// VoiceOver action; both tabs pass one.
        var moveToTimeline: MoveToTimeline?
        /// Makes open rows drag sources, for the timeline to take
        /// (`TimelineDrop`). Nil where nothing takes them: a past day, a
        /// page not in front.
        var drag: RowDrag?
    }

    var body: some View {
        AnytimeStripContent(
            blocks: blocks, emptyHint: emptyHint, emptyAccessibilityHint: emptyAccessibilityHint,
            landing: landing, lifted: lifted, expandedLimit: expandedLimit, actions: actions
        )
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// How a strip row gets a time: after the later of the day's last block and
/// now (D4). On today, read inside the minute `TimelineView`, so what's
/// offered follows the clock.
struct MoveToTimeline {
    /// Where the block would land, or nil when it can't (it doesn't fit
    /// before midnight). Side-effect free: VoiceOver omits the action then,
    /// and the menu shows it disabled.
    let start: (Block) -> Int?
    /// Computes the start again and moves the block there: where it landed
    /// and whether that saved, or nil when it no longer fits.
    let perform: (Block) -> (start: Int, result: EditResult)?
    /// The day's busy events, which the placement steps over when it can and
    /// the announcement names when it lands on one (plan-calendar-events D7).
    var busy: [DayEvents.Timed] = []
}

/// A strip row's system drag onto the timeline, which gives its block a time
/// (anytime-blocks D3), or in another window onto another day. The row isn't
/// dimmed meanwhile: a cancelled system drag isn't always reported, so a dim
/// could stick.
struct RowDrag {
    /// The row's drag began: the page lights its targets for this block.
    let begin: (Block) -> Void
    /// A drag that began here ended, dropped or not, where the system says
    /// (`DragEndReader`).
    let end: () -> Void
}

/// How the strip takes tasks dragged onto it. A system drag and drop, like
/// `TimelineDrop`, which it mirrors without a minute.
struct AnytimeDrop {
    /// What's being dragged; nil refuses the drag (see `TimelineDrop.hover`).
    var hover: TimelineDrop.Ghost?
    /// A drop waiting on its estimate prompt: the strip stays lit.
    var pending: TimelineDrop.Ghost?
    /// The estimate prompt for `pending`, when it's a popover (Mac,
    /// regular-width iPad). Nil while it's a sheet, which the page shows.
    var prompt: DropPrompt?
    /// Whether the rows take clicks: not while a popover drop waits
    /// (`EstimatePromptStyle.dayTakesClicks`).
    var takesClicks = true
    /// What the strip takes now, as for `TimelineDrop.accepts`: never its own
    /// day's rows.
    var accepts: Set<PlanDragKind> = [.task]
    /// The day shown, captured when a drop is performed.
    let day: CalendarDay
    var perform: @MainActor (Landing) -> Void
}

private struct AnytimeStripContent: View {
    let blocks: [Block]
    let emptyHint: String?
    let emptyAccessibilityHint: String?
    let landing: UUID?
    let lifted: TimelineDrop.Ghost?
    let expandedLimit: CGFloat?
    let actions: AnytimeStrip.Actions

    @ScaledMetric(relativeTo: .caption) private var gutterWidth = TimelineStyle.gutterWidth
    @ScaledMetric(relativeTo: .subheadline) private var rowHeight = TimelineStyle.anytimeRowHeight
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    /// A task hovering over the strip. Here, so hover doesn't redraw the parent.
    @State private var isTargeted = false
    @State private var scrolledID: UUID?
    /// The row tinted after landing.
    @State private var tinted: UUID?
    @State private var rowWidth: CGFloat = 0
    /// The arrow showed every row (up to `expandedLimit`).
    @State private var isExpanded = false

    private var visibleRows: (full: Int, capped: Double) {
        #if os(iOS)
        if sizeClass == .compact {
            return dynamicTypeSize.isAccessibilitySize
                ? TimelineStyle.anytimeVisibleRowsCompactAccessibility
                : TimelineStyle.anytimeVisibleRowsCompact
        }
        #endif
        return dynamicTypeSize.isAccessibilitySize
            ? TimelineStyle.anytimeVisibleRowsAccessibility
            : TimelineStyle.anytimeVisibleRows
    }

    /// The task drawn over the strip: a lifted timeline block, the hovering
    /// backlog task, else one waiting on its estimate prompt.
    private var ghost: TimelineDrop.Ghost? {
        if let lifted { return lifted }
        if isTargeted, let hover = actions.drop?.hover { return hover }
        return actions.drop?.pending
    }

    private var isEmptyRow: Bool { blocks.isEmpty && emptyHint != nil }

    private var height: AnytimeStripHeight {
        AnytimeStripHeight(
            rowHeight: rowHeight, gap: TimelineStyle.columnGap,
            visibleRows: visibleRows.full, cappedRows: visibleRows.capped
        )
    }

    /// Rows are hidden below the cap, and the page set a limit to grow to.
    private var isExpandable: Bool {
        expandedLimit != nil && height.isExpandable(rows: blocks.count)
    }

    /// `landing`, once `blocks` holds it.
    private var landed: UUID? {
        landing.flatMap { id in blocks.contains { $0.id == id } ? id : nil }
    }

    var body: some View {
        HStack(alignment: .top, spacing: TimelineStyle.gutterSpacing) {
            VStack(alignment: .trailing, spacing: TimelineStyle.columnGap) {
                Text("Anytime")
                    .font(TypeScale.label)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: gutterWidth, height: rowHeight, alignment: .trailing)
                    // The container's label says it.
                    .accessibilityHidden(true)
                if isExpandable {
                    ExpandToggle(isExpanded: isExpanded, height: rowHeight) {
                        withAnimation(Motion.standard(reduceMotion: reduceMotion)) { isExpanded.toggle() }
                    }
                    .frame(width: gutterWidth, alignment: .trailing)
                }
            }
            column
                // On the column, which is always here: the ghost row when
                // the strip is empty, and the rows under the lit outline
                // otherwise, where the outline is the target. Applied
                // whether or not a prompt waits, so presenting it never
                // rebuilds its host (C1).
                .popover(
                    isPresented: actions.drop?.prompt?.isPresented ?? .constant(false),
                    attachmentAnchor: .rect(.bounds),
                    arrowEdge: PlanStyle.stripPromptArrowEdge
                ) {
                    actions.drop?.prompt?.content
                        // As on the grid: the chip row scrolls whatever
                        // the timeline does.
                        .environment(\.isScrollEnabled, true)
                }
        }
        .padding(.leading, TimelineStyle.leadingInset)
        .padding(.trailing, TimelineStyle.trailingInset)
        .padding(.vertical, TimelineStyle.anytimeVerticalPadding)
        .modifier(StripAccessibility(empty: isEmptyRow, hint: emptyAccessibilityHint))
        // Below the all-day row and the capacity bar, above the grid summary.
        .accessibilitySortPriority(Double(24 * 60 + 2))
        .anytimeDropTarget(actions.drop.map { AnytimeDropDelegate(drop: $0, isTargeted: $isTargeted) })
        // Initially too: a Move to Anytime can show a hidden strip with its row.
        .onChange(of: landed, initial: true) { _, id in
            guard let id else { return }
            withAnimation(reduceMotion ? nil : TimelineStyle.dropAnimation) { scrolledID = id }
            tinted = id
        }
        .task(id: tinted) {
            guard tinted != nil else { return }
            try? await Task.sleep(for: PlanStyle.landingTintDuration)
            withAnimation(reduceMotion ? nil : PlanStyle.landingFade) { tinted = nil }
        }
        // Gone once every row shows again, so a later busy day starts collapsed.
        .onChange(of: isExpandable) { _, expandable in if !expandable { isExpanded = false } }
    }

    /// The block column: the rows, or the empty row, with the hover state.
    /// Its height never changes with hover or a pending drop (D12).
    @ViewBuilder
    private var column: some View {
        if isEmptyRow {
            emptyRow
                .frame(maxWidth: .infinity, minHeight: rowHeight, maxHeight: rowHeight)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
        } else {
            rows
                .overlay { if ghost != nil { HoverOutline() } }
        }
    }

    /// The hint, or the hovering task as a dashed row in its place, which is
    /// the outline then.
    @ViewBuilder
    private var emptyRow: some View {
        if let ghost {
            TodoGhost(title: ghost.title, minutes: ghost.minutes, size: CGSize(width: rowWidth, height: rowHeight))
        } else if let emptyHint {
            Text(emptyHint)
                .font(PlanStyle.emptyHintFont)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .minimumScaleFactor(PlanStyle.hintMinimumScale)
                .padding(.leading, TimelineStyle.barWidth + TimelineStyle.horizontalPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    /// One scroll view at every count, so a fourth row doesn't swap the
    /// container and reset the rows. It's as tall as its rows up to the cap,
    /// then scrolls; expanded, up to `expandedLimit`.
    private var rows: some View {
        let height = if isExpanded, isExpandable, let expandedLimit {
            height.expanded(rows: blocks.count, maxHeight: expandedLimit)
        } else {
            height.collapsed(rows: blocks.count)
        }
        return ScrollView(.vertical) {
            VStack(spacing: TimelineStyle.columnGap) {
                ForEach(blocks, id: \.id) { block in
                    AnytimeRow(
                        block: block, height: rowHeight, isTinted: tinted == block.id,
                        onToggle: actions.toggle.map { toggle in { toggle(block) } },
                        onOpen: actions.open.map { open in { open(block) } },
                        removal: actions.removal, moveToTimeline: actions.moveToTimeline,
                        drag: actions.drag
                    )
                }
            }
            .scrollTargetLayout()
            // The click that dismisses the estimate popover only dismisses
            // it: on the Mac it would also tick a row or open its task.
            .allowsHitTesting(actions.drop?.takesClicks ?? true)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollPosition(id: $scrolledID, anchor: .center)
        .frame(height: height)
        // The part row at the cap fades out, so it reads as "more below".
        .scrollEdgeFade(length: rowHeight / 2)
    }
}

/// The empty strip reads "Anytime, none" as one element; with rows, the
/// strip is a container labelled "Anytime".
private struct StripAccessibility: ViewModifier {
    let empty: Bool
    let hint: String?

    func body(content: Content) -> some View {
        if empty {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Anytime, none")
                .accessibilityHint(hint ?? "")
        } else {
            content
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Anytime")
        }
    }
}

/// The arrow under "Anytime" that shows every row, or fewer again: accent on
/// the wash, a button by the Wash Rule, as the all-day row's "+2" is. A row
/// tall, so it meets the touch target on iOS.
private struct ExpandToggle: View {
    let isExpanded: Bool
    let height: CGFloat
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var label: String { isExpanded ? "Show Fewer Anytime Tasks" : "Show All Anytime Tasks" }

    var body: some View {
        Button(action: action) {
            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .font(TimelineStyle.allDayToggleFont)
                .foregroundStyle(Palette.accent)
                .frame(width: TimelineStyle.anytimeToggleSize.width, height: TimelineStyle.anytimeToggleSize.height)
                .background(Palette.accentWash(in: colorScheme), in: Capsule())
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topTrailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// The block column lit for a drop: tinted, with a dashed outline.
private struct HoverOutline: View {
    var body: some View {
        TimelineStyle.shape
            .fill(PlanStyle.ghostFill)
            .overlay {
                TimelineStyle.shape.strokeBorder(
                    PlanStyle.ghostStroke,
                    style: StrokeStyle(lineWidth: PlanStyle.ghostStrokeWidth, dash: PlanStyle.ghostDash)
                )
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// One anytime block, drawn like a block on the timeline but with its planned
/// length where the time would be.
private struct AnytimeRow: View {
    let block: Block
    let height: CGFloat
    /// Just landed (D13).
    let isTinted: Bool
    let onToggle: (() -> Void)?
    let onOpen: (() -> Void)?
    let removal: BlockRemoval?
    let moveToTimeline: MoveToTimeline?
    var drag: RowDrag?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Never current or missed: the strip has no times.
    private var state: BlockState { BlockState(block: block, nowMinute: nil) }
    private var isDone: Bool { state == .done }
    private var title: String { block.todo?.title ?? "" }
    /// Below one minute counts as one, like `Block.endMinute`, so a corrupt
    /// block doesn't read "0m".
    private var minutes: Int { max(block.plannedMinutes, 1) }
    /// Removal for an open row that allows it.
    private var offeredRemoval: BlockRemoval? {
        removal.flatMap { block.isOpen && $0.allows(block) ? $0 : nil }
    }

    var body: some View {
        tappable(onOpen)
            .background { BlockFill(state: state, isLeftover: block.isLeftover) }
            .overlay {
                if isTinted {
                    TimelineStyle.shape.fill(PlanStyle.ghostFill)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            // On top of the body's button, so the leading 44 pt tick instead.
            .overlay(alignment: .leading) {
                if let onToggle {
                    Button(action: onToggle) {
                        Color.clear
                            .frame(width: TimelineStyle.checkboxHitWidth, height: height)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .help(BlockText.help(title: title, leftover: block.isLeftover))
            .doneFeedback(isDone: isDone)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(BlockText.stripAccessibilityLabel(
                title: title, minutes: minutes, isDone: isDone, leftover: block.isLeftover
            ))
            .accessibilityActions {
                if let onToggle {
                    Button(isDone ? "Mark not done" : "Mark done", action: onToggle)
                }
                if block.isOpen, let moveToTimeline, moveToTimeline.start(block) != nil {
                    Button("Move to Timeline") { move(with: moveToTimeline) }
                }
                if let offeredRemoval {
                    Button(offeredRemoval.title) { remove(with: offeredRemoval) }
                }
            }
            .accessibilityOpen(onOpen)
            .rowDrag(block.isOpen ? drag : nil, block: block) {
                AnytimeRow(
                    block: block, height: height, isTinted: false, onToggle: nil, onOpen: nil,
                    removal: nil, moveToTimeline: nil
                )
                .frame(width: PlanStyle.dragPreviewWidth)
                // The fill is a tint: on its own the row would be see-through.
                .background(.background, in: TimelineStyle.shape)
            }
            .rowMenu(removal != nil || moveToTimeline != nil) {
                if block.isOpen, let moveToTimeline {
                    // Kept visible when it can't fit, as macOS keeps
                    // unavailable commands, saying why.
                    if moveToTimeline.start(block) != nil {
                        Button("Move to Timeline") { move(with: moveToTimeline) }
                    } else {
                        Button("Move to Timeline") {}
                            .disabled(true)
                            .help("Doesn't fit before midnight")
                    }
                }
                if let offeredRemoval {
                    Button(offeredRemoval.title, role: .destructive) { remove(with: offeredRemoval) }
                }
            }
    }

    @ViewBuilder
    private func tappable(_ onOpen: (() -> Void)?) -> some View {
        if let onOpen {
            Button(action: onOpen) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }

    private var content: some View {
        HStack(alignment: .firstTextBaseline, spacing: TimelineStyle.contentSpacing) {
            if onToggle != nil {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(TimelineStyle.checkboxFont)
                    .foregroundStyle(BlockLook.checkbox(state))
                    .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
            }
            if block.isLeftover {
                // "Task done" only beside the whole title, as a block drops
                // its words whole: never a title squeezed to a few letters
                // for them. The dash still marks the row.
                ViewThatFits(in: .horizontal) {
                    titleAndLength(leftover: true)
                    titleAndLength(leftover: false)
                }
            } else {
                titleAndLength(leftover: false)
            }
        }
        .padding(.leading, TimelineStyle.barWidth + TimelineStyle.horizontalPadding)
        .padding(.trailing, TimelineStyle.horizontalPadding)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
        .contentShape(TimelineStyle.shape)
    }

    /// The title, truncating, and the trailing length ("Task done · 15m"
    /// on a leftover).
    private func titleAndLength(leftover: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(title)
                .font(TimelineStyle.titleFont)
                .foregroundStyle(isDone ? .secondary : .primary)
                .lineLimit(1)
            Spacer(minLength: TimelineStyle.contentSpacing)
            Text(BlockText.stripTrailing(minutes: minutes, leftover: leftover))
                .font(TimelineStyle.timeFont)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private func move(with move: MoveToTimeline) {
        guard let (start, result) = move.perform(block) else {
            return announceEdit("Doesn't fit before midnight")
        }
        let end = BlockLength.end(start: start, minutes: block.plannedMinutes)
        let moved = "Moved to \(TimelineHours.label(forMinute: start)) to \(TimelineHours.label(forMinute: end))"
            + PlanAnnouncement.overlap(start: start, minutes: block.plannedMinutes, busy: move.busy)
        if let message = result.announcement(moved) { announceEdit(message) }
    }

    private func remove(with removal: BlockRemoval) {
        if let message = removal.remove(block) { announceEdit(message) }
    }
}

/// Takes system drags of `PlanDragItem`s onto the strip. Always a copy, never
/// a move, as on the timeline (plan-tomorrow R13).
private struct AnytimeDropDelegate: DropDelegate {
    let drop: AnytimeDrop
    @Binding var isTargeted: Bool

    private var accepts: Bool {
        drop.hover.map { drop.accepts.contains($0.kind) } ?? false
    }

    func validateDrop(info: DropInfo) -> Bool {
        accepts && info.hasItemsConforming(to: [.planDragItem])
    }

    func dropEntered(info: DropInfo) {
        isTargeted = accepts
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: accepts ? .copy : .forbidden)
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    /// Returns before the payload decodes, so the day is captured here.
    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        guard accepts, let provider = info.itemProviders(for: [.planDragItem]).first else { return false }
        PlanDrop.load(provider, minute: nil, day: drop.day, perform: drop.perform)
        return true
    }
}

private extension View {
    /// Nil adds no drop target, so Today's strip is unchanged.
    @ViewBuilder
    func anytimeDropTarget(_ delegate: AnytimeDropDelegate?) -> some View {
        if let delegate {
            contentShape(Rectangle())
                .onDrop(of: [.planDragItem], delegate: delegate)
        } else {
            self
        }
    }

    /// A system drag of the row's block onto the timeline, where it's
    /// offered. On iOS a long press that starts moving turns from the row's
    /// menu into the drag.
    @ViewBuilder
    func rowDrag<Preview: View>(
        _ drag: RowDrag?, block: Block, @ViewBuilder preview: () -> Preview
    ) -> some View {
        if let drag {
            let id = block.id
            contentShape(.dragPreview, TimelineStyle.shape)
            .onDrag {
                drag.begin(block)
                // Built here so the provider's `@Sendable` closure captures
                // the Sendable item, not the model.
                let provider = NSItemProvider()
                provider.register(PlanDragItem(source: .anytimeBlock(id)))
                return provider
            } preview: {
                preview()
            }
            .modifier(DragEndReader(onEnd: drag.end))
        } else {
            self
        }
    }

    /// A context menu only where the strip offers an action for it.
    @ViewBuilder
    func rowMenu<Items: View>(_ isOffered: Bool, @ViewBuilder _ items: () -> Items) -> some View {
        if isOffered {
            contextMenu { items() }
        } else {
            self
        }
    }
}

// MARK: - Previews

#if DEBUG
/// Plan's strip over an in-memory store: `rows` are anytime blocks on today,
/// in that order, and `hover` or `pending` light it for a drop.
private struct AnytimeStripPreview: View {
    let container: ModelContainer
    let emptyHint: String
    var hover: TimelineDrop.Ghost?
    var pending: TimelineDrop.Ghost?
    var landingTitle: String?

    init(
        rows: [(title: String, minutes: Int, done: Bool)], emptyHint: String = "Drag a task here to do it anytime",
        hover: TimelineDrop.Ghost? = nil, pending: TimelineDrop.Ghost? = nil, landingTitle: String? = nil
    ) {
        container = try! AppSchema.inMemoryContainer()
        for (index, row) in rows.enumerated() {
            let todo = Todo(title: row.title, estimateMinutes: row.minutes, backlogSortIndex: Double(index))
            container.mainContext.insert(todo)
            let block = Block(todo: todo, day: .today(), startMinute: nil, plannedMinutes: row.minutes)
            container.mainContext.insert(block)
            if row.done { block.markDone(at: .now) }
        }
        self.emptyHint = emptyHint
        self.hover = hover
        self.pending = pending
        self.landingTitle = landingTitle
    }

    var body: some View {
        VStack(spacing: 0) {
            Strip(emptyHint: emptyHint, hover: hover, pending: pending, landingTitle: landingTitle)
                .background(.bar)
                .overlay(alignment: .bottom) { Divider() }
            Spacer()
        }
        .modelContainer(container)
    }

    private struct Strip: View {
        let emptyHint: String
        let hover: TimelineDrop.Ghost?
        let pending: TimelineDrop.Ghost?
        let landingTitle: String?
        @Query private var all: [Block]
        @State private var landing: UUID?

        var body: some View {
            let blocks = Block.anytime(on: .today(), from: all, openFirst: true)
            AnytimeStrip(
                blocks: blocks, emptyHint: emptyHint,
                emptyAccessibilityHint: "Use a backlog task's Add to Today (Anytime) action", landing: landing,
                actions: AnytimeStrip.Actions(
                    removal: BlockRemoval(title: "Remove from Today", perform: { _ in .unchanged }),
                    drop: AnytimeDrop(hover: hover, pending: pending, day: .today(), perform: { _ in })
                )
            )
            .task {
                // Lands after the first pass, as a saved insert does.
                try? await Task.sleep(for: .seconds(1))
                landing = blocks.first { $0.todo?.title == landingTitle }?.id
            }
        }
    }
}

#Preview("Plan strip, empty") {
    AnytimeStripPreview(rows: [])
}

#Preview("Plan strip, empty backlog") {
    AnytimeStripPreview(rows: [], emptyHint: "None")
}

#Preview("Plan strip, rows and a done row") {
    AnytimeStripPreview(rows: [("Water the plants", 15, false), ("Inbox zero", 30, true), ("Call mum", 20, false)])
}

#Preview("Plan strip, hovered empty") {
    AnytimeStripPreview(rows: [], pending: TimelineDrop.Ghost(title: "Renew passport", minutes: 45))
}

#Preview("Plan strip, hovered with rows") {
    AnytimeStripPreview(rows: [("Water the plants", 15, false)], pending: TimelineDrop.Ghost(title: "Renew passport", minutes: nil))
}

/// Five rows overflow at three and a half; the last lands below the fold,
/// so the strip scrolls to it and tints it.
#Preview("Plan strip, overflow landing") {
    AnytimeStripPreview(
        rows: [("One", 15, false), ("Two", 30, false), ("Three", 20, false), ("Four", 45, false), ("Five", 60, false)],
        landingTitle: "Five"
    )
}
#endif
