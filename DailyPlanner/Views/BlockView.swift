import SwiftUI

/// A block's background: tinted rounded rectangle with a leading bar.
///
/// Drawn in its own layer under the now-line, while `BlockContent` sits above
/// it, so the line shows through the fill but never crosses the text.
struct BlockFill: View {
    let state: BlockState
    /// A lifted block's fill is a little stronger, with a hairline in dark
    /// mode (the drag ghost).
    var isLifted = false
    /// The selected block on touch: the lifted fill and an accent outline.
    var isSelected = false
    /// An open block of a completed task (`Block.isLeftover`): its bar is
    /// dashed, the one mark every layout has room for.
    var isLeftover = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var fill: Color {
        TimelineStyle.fill(state, in: colorScheme, contrast: contrast, isLifted: isLifted || isSelected)
    }

    var body: some View {
        TimelineStyle.shape
            .fill(fill)
            // The tint is translucent; the opaque base keeps the hour lines
            // from showing through and striking out the text.
            .background(.background, in: TimelineStyle.shape)
            .overlay(alignment: .leading) {
                if !isLeftover {
                    Rectangle()
                        .fill(TimelineStyle.bar(state))
                        .frame(width: TimelineStyle.barWidth)
                }
            }
            .overlay {
                if isSelected {
                    TimelineStyle.shape.strokeBorder(Palette.accent, lineWidth: TimelineStyle.selectionStrokeWidth)
                } else if let outline = BlockLook.outline(state, contrast: contrast) {
                    TimelineStyle.shape.strokeBorder(outline.style, lineWidth: outline.width)
                }
            }
            .overlay {
                // Defines a lifted block's edge against the dark canvas,
                // where its shadow barely shows.
                if isLifted, colorScheme == .dark {
                    TimelineStyle.shape.strokeBorder(TimelineStyle.liftStroke, lineWidth: TimelineStyle.liftStrokeWidth)
                }
            }
            // Over the outlines, on the block's own fill, so a current,
            // missed, selected or lifted outline doesn't show through the gaps.
            .overlay(alignment: .leading) {
                if isLeftover {
                    LeadingLine()
                        .stroke(TimelineStyle.bar(state), style: StrokeStyle(
                            lineWidth: TimelineStyle.barWidth, lineCap: .butt, dash: TimelineStyle.leftoverBarDash
                        ))
                        .frame(width: TimelineStyle.barWidth)
                        .background(fill)
                        .background(.background)
                }
            }
            .clipShape(TimelineStyle.shape)
    }
}

/// A vertical line down the middle of its frame, from the top, for a stroke
/// whose dash starts flush with the block's top edge.
private nonisolated struct LeadingLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
    }
}

/// How a timeline sends an open timed block to the Anytime strip ("Move to
/// Anytime"): the Mac's context menu, VoiceOver, and a lifted block dragged up
/// past the timeline's top edge onto the strip, which shows for it while it's
/// lifted. Both tabs pass one.
struct AnytimeMove {
    /// Whether the block is offered the move: open and timed.
    var allows: (Block) -> Bool = \.isReschedulable
    let perform: (Block) -> EditResult
    /// Set where the strip shows right above the timeline, so a block
    /// dragged up onto it drops there. Told the block while it hovers over
    /// the strip, which lights for it, and nil once it leaves, drops or the
    /// drag is cancelled. Nil takes no dragged blocks: no strip shows to
    /// drop on.
    var onHover: ((TimelineDrop.Ghost?) -> Void)? = nil
    /// Told true when a lift starts moving a block the strip would take,
    /// and false once that lift ends, however it ends: the Timeline shows
    /// its empty strip meanwhile, to drop on. Nil where the strip always
    /// shows (Plan).
    var onCarry: ((Bool) -> Void)? = nil
}

/// A block's checkbox, title and time, sized to the block's frame.
struct BlockContent: View {
    let block: Block
    let state: BlockState
    let size: CGSize
    /// Drawn duration in minutes (after clipping to the hour range).
    let minutes: Int
    /// The times shown: the stored ones, or a drag's preview on the ghost.
    let span: Range<Int>
    /// Ticks or unticks the block. Nil draws no checkbox and offers no
    /// "Mark done": Plan's tomorrow, where a tick would complete the task early.
    let onToggle: (() -> Void)?
    /// Set on reschedulable blocks, for the VoiceOver move and resize actions.
    var reschedule: Reschedule?
    /// Set on blocks that can be taken off the day.
    var removal: BlockRemoval?
    /// Set on blocks that can go to the Anytime strip.
    var anytimeMove: AnytimeMove?
    /// Opens the block's task, as VoiceOver's default action. Nil leaves the
    /// block with no default action, button trait or hint.
    var onOpen: (() -> Void)?
    /// The touch selection (a hold selects, `DayTimeline.selectedID`). A
    /// selected block too narrow for its title draws the title in place of
    /// its checkbox, and a tap anywhere on it opens it (`BlockTap`).
    var isSelected = false
    /// The timeline opens a tapped block. A selected narrow block keeps its
    /// checkbox without it, so a tap still does something.
    var opens = false

    struct Reschedule {
        /// The drawn hour range, which a step never leaves.
        let bounds: Range<Int>
        /// The new start; returns whether it saved a change.
        let onMove: (Int) -> Bool
        /// The new length; returns whether it saved a change.
        let onResize: (Int) -> Bool
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Scales like the hour height and the text, so a block gets the same
    /// layout at every text size instead of overflowing at large ones.
    @ScaledMetric(relativeTo: .subheadline) private var fullContentMinHeight = TimelineStyle.fullContentMinHeight
    @ScaledMetric(relativeTo: .subheadline) private var fullContentMinWidth = TimelineStyle.fullContentMinWidth
    @ScaledMetric(relativeTo: .subheadline) private var titleMinWidth = TimelineStyle.titleMinWidth
    @ScaledMetric(relativeTo: .caption2) private var leftoverGoalMinWidth = TimelineStyle.leftoverGoalMinWidth

    private enum Layout {
        /// Title on up to two lines with the time range below.
        case full
        /// Checkbox and the title alone: one line, or two if the block is tall
        /// enough, so a narrow column keeps more of the title.
        case compact
        /// Checkbox only; the title is in the VoiceOver label and the Mac tooltip.
        case checkboxOnly
        /// No checkbox (Plan, or a selected narrow block), so the room it
        /// would take shows the title:
        /// one line in the small font, cut off at the trailing edge rather
        /// than truncated, so the few letters that fit aren't spent on an
        /// ellipsis. Shares a narrow calendar event's font and trailing
        /// padding, though `EventContent` truncates its title instead.
        case clippedTitle
    }

    /// What the block draws and where a tap ticks, from one rule.
    private var zones: BlockTap.Zones {
        BlockTap.zones(
            blockWidth: size.width, titleMinWidth: titleMinWidth,
            checkboxHitWidth: TimelineStyle.checkboxHitWidth,
            hasCheckbox: onToggle != nil, isSelected: isSelected, opens: opens
        )
    }

    private var layout: Layout {
        if size.width < titleMinWidth { return zones.showsCheckbox ? .checkboxOnly : .clippedTitle }
        if size.height >= fullContentMinHeight, size.width >= fullContentMinWidth {
            return .full
        }
        return .compact
    }

    private var isShort: Bool { minutes < TimelineStyle.shortMinutes }
    private var isDone: Bool { state == .done }
    private var title: String { block.todo?.title ?? "" }
    /// The task's goal, named after the time in the full layout.
    private var goalTitle: String? {
        guard let title = block.todo?.goal?.title, !title.isEmpty else { return nil }
        return title
    }

    private var start: String { TimelineHours.label(forMinute: span.lowerBound) }
    private var end: String { TimelineHours.label(forMinute: span.upperBound) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: TimelineStyle.contentSpacing) {
            if zones.showsCheckbox {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(isShort ? TimelineStyle.shortCheckboxFont : TimelineStyle.checkboxFont)
                    .foregroundStyle(BlockLook.checkbox(state))
                    .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
            }
            switch layout {
            case .checkboxOnly:
                EmptyView()
            case .clippedTitle:
                Text(title)
                    .font(TimelineStyle.shortTitleFont)
                    .foregroundStyle(isDone ? .secondary : .primary)
                    .lineLimit(1)
                    .fixedSize()
                    // `minWidth: 0` holds the frame to the width on offer;
                    // without it the frame grows to the whole title.
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    .clipped()
            case .full, .compact:
                VStack(alignment: .leading, spacing: 0) {
                    WordWrappedTitle(title: title, lineLimit: size.height >= fullContentMinHeight ? 2 : 1)
                        .font(isShort ? TimelineStyle.shortTitleFont : TimelineStyle.titleFont)
                        .foregroundStyle(isDone ? .secondary : .primary)
                    if layout == .full {
                        timeLine
                            .font(TimelineStyle.timeFont)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.leading, TimelineStyle.barWidth + TimelineStyle.horizontalPadding)
        .padding(.trailing, layout == .clippedTitle ? TimelineStyle.narrowTitleTrailingPadding : TimelineStyle.horizontalPadding)
        .padding(.vertical, isShort ? TimelineStyle.shortVerticalPadding : TimelineStyle.verticalPadding)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        // The whole block, not just its text, takes the move gesture.
        .contentShape(TimelineStyle.shape)
        .overlay(alignment: .leading) {
            if let onToggle, zones.tickWidth > 0 {
                Button(action: onToggle) {
                    Color.clear
                        .frame(width: zones.tickWidth, height: size.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .help(BlockText.help(title: title, leftover: block.isLeftover))
        .doneFeedback(isDone: isDone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BlockText.accessibilityLabel(
            title: title, start: start, end: end, state: state, leftover: block.isLeftover, goal: goalTitle
        ))
        .accessibilityActions {
            if let onToggle {
                Button(isDone ? "Mark not done" : "Mark done", action: onToggle)
            }
            rescheduleActions
            if let anytimeMove {
                Button("Move to Anytime") { moveToAnytime(with: anytimeMove) }
            }
            if let removal {
                Button(removal.title) { remove(with: removal) }
            }
        }
        .accessibilityOpen(onOpen)
        #if os(macOS)
        // Not on iOS, where a long press would compete with the 0.3 s hold
        // that lifts the block; VoiceOver has the same action there, and
        // touch opens a narrow block with a tap once a hold has selected it.
        // Open is for a block too narrow to click past its checkbox (under
        // 64 pt), since the Mac has no selection.
        .contextMenu {
            if let onOpen {
                Button("Open", action: onOpen)
            }
            if let anytimeMove {
                Button("Move to Anytime") { moveToAnytime(with: anytimeMove) }
            }
            if let removal {
                Button(removal.title, role: .destructive) { remove(with: removal) }
            }
        }
        #endif
        .accessibilitySortPriority(Double(24 * 60 - (block.startMinute ?? 0)))
    }

    /// The full layout's time and goal on one line: a line of its own would
    /// cost an hour-long block its title's second line. The time comes
    /// first and is never cut. A leftover's "· Task done" follows it when it
    /// fits whole: with the whole goal, or with the goal truncating in at
    /// least `leftoverGoalMinWidth`. Narrower, the words drop and the line is
    /// the ordinary one, the goal truncating.
    @ViewBuilder
    private var timeLine: some View {
        let ordinary = BlockText.timeLine(start: start, end: end, leftover: false, goal: goalTitle)
        let plain = Text(ordinary.lead + (ordinary.goal ?? "")).lineLimit(1)
        if block.isLeftover {
            let marked = BlockText.timeLine(start: start, end: end, leftover: true, goal: goalTitle)
            let lead = Text(marked.lead).lineLimit(1).fixedSize()
            if let goal = marked.goal {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        lead
                        Text(goal).lineLimit(1).fixedSize()
                    }
                    HStack(spacing: 0) {
                        lead
                        // Counts as its minimum while fitting, then
                        // truncates in whatever is left beyond it.
                        Text(goal)
                            .lineLimit(1)
                            .frame(minWidth: leftoverGoalMinWidth, idealWidth: leftoverGoalMinWidth, alignment: .leading)
                    }
                    plain
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    lead
                    plain
                }
            }
        } else {
            plain
        }
    }

    /// VoiceOver can't drag, so each 15-minute step is an action, the same
    /// step as the keyboard's (`BlockKeyCommand`). Steps that would change
    /// nothing (at a bound, or at the minimum length) are left out.
    @ViewBuilder
    private var rescheduleActions: some View {
        if let reschedule, let startMinute = block.startMinute {
            let step = TimeGrid.step
            ForEach(Self.stepActions(step: step), id: \.name) { action in
                if let change = action.command.change(
                    start: startMinute, minutes: block.plannedMinutes, bounds: reschedule.bounds
                ) {
                    Button(action.name) { apply(change, from: startMinute, with: reschedule) }
                }
            }
        }
    }

    private static func stepActions(step: Int) -> [(name: String, command: BlockKeyCommand)] {
        [
            ("Move \(step) minutes earlier", .move(by: -1)),
            ("Move \(step) minutes later", .move(by: 1)),
            ("Make \(step) minutes longer", .resize(by: 1)),
            ("Make \(step) minutes shorter", .resize(by: -1)),
        ]
    }

    private func apply(_ change: BlockKeyCommand.Change, from startMinute: Int, with reschedule: Reschedule) {
        let minutes = block.plannedMinutes
        let saved = switch change {
        case .move(let newStart): reschedule.onMove(newStart)
        case .resize(let newMinutes): reschedule.onResize(newMinutes)
        }
        if saved { announce(change.announcement(start: startMinute, minutes: minutes)) }
    }

    private func remove(with removal: BlockRemoval) {
        if let message = removal.remove(block) { announceEdit(message) }
    }

    private func moveToAnytime(with move: AnytimeMove) {
        let name = title
        if let message = move.perform(block).announcement("\(name) moved to anytime") {
            announceEdit(message)
        }
    }

    private func announce(_ message: String) {
        AccessibilityNotification.Announcement(message).post()
    }
}

/// Posts a VoiceOver announcement at high priority, for an edit that moves or
/// removes the element with focus: the focus move would cut a
/// default-priority announcement off.
func announceEdit(_ message: String) {
    var text = AttributedString(message)
    text.accessibilitySpeechAnnouncementPriority = .high
    AccessibilityNotification.Announcement(text).post()
}

extension View {
    /// A success haptic on iOS when a block becomes done; none on undo.
    @ViewBuilder
    func doneFeedback(isDone: Bool) -> some View {
        #if os(iOS)
        sensoryFeedback(.success, trigger: isDone) { wasDone, isDone in !wasDone && isDone }
        #else
        self
        #endif
    }

    /// Makes `action` the default accessibility action, announced as a button
    /// with a hint; nil adds nothing.
    @ViewBuilder
    func accessibilityOpen(_ action: (() -> Void)?) -> some View {
        if let action {
            accessibilityAction { action() }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens the task")
        } else {
            self
        }
    }
}

/// A leftover's full layout at narrowing widths: "· Task done" shows whole
/// or not at all, the goal truncates first, and the time is never cut.
#Preview("Leftover widths") {
    let container = try! AppSchema.inMemoryContainer()
    let todo = Todo(title: "Write the report")
    todo.completedAt = .now
    todo.goal = Goal(title: "Ship the quarterly review", horizon: .week, periodStart: nil)
    container.mainContext.insert(todo)
    let block = Block(todo: todo, day: .today(), startMinute: 14 * 60, plannedMinutes: 60)
    container.mainContext.insert(block)
    let span = 14 * 60..<15 * 60
    return VStack(alignment: .leading, spacing: Spacing.s) {
        ForEach([240, 160, 120] as [CGFloat], id: \.self) { width in
            HStack(spacing: Spacing.s) {
                ForEach([BlockState.upcoming, .current, .missed], id: \.self) { state in
                    let size = CGSize(width: width, height: 64)
                    ZStack(alignment: .topLeading) {
                        BlockFill(state: state, isLeftover: true)
                        BlockContent(block: block, state: state, size: size, minutes: 60, span: span, onToggle: {})
                    }
                    .frame(width: size.width, height: size.height)
                }
            }
        }
    }
    .padding()
    .modelContainer(container)
}
