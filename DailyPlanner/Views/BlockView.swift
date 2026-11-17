import SwiftUI

/// How a block on the timeline is drawn, from loudest to quietest.
enum BlockState {
    /// Open and running now.
    case current
    /// Open and not started yet, or the timeline isn't showing today.
    case upcoming
    /// Open and already over: still tickable.
    case missed
    case done

    init(block: Block, nowMinute: Int?) {
        if block.outcome == .done {
            self = .done
        } else if block.isCurrent(nowMinute: nowMinute) {
            self = .current
        } else if block.isPast(nowMinute: nowMinute) {
            self = .missed
        } else {
            self = .upcoming
        }
    }

    /// The state an open block would have at `span`, e.g. a drag's preview:
    /// a missed block dragged past now draws as upcoming.
    init(openAt span: Range<Int>, nowMinute: Int?) {
        if let nowMinute, span.contains(nowMinute) {
            self = .current
        } else if let nowMinute, span.upperBound <= nowMinute {
            self = .missed
        } else {
            self = .upcoming
        }
    }

    var spokenName: String {
        switch self {
        case .current: "current"
        case .upcoming: "upcoming"
        case .missed: "missed"
        case .done: "done"
        }
    }
}

/// A block's background: tinted rounded rectangle with a leading bar.
///
/// Drawn in its own layer under the now-line, while `BlockContent` sits above
/// it, so the line shows through the fill but never crosses the text.
struct BlockFill: View {
    let state: BlockState
    /// A lifted block's fill is a little stronger.
    var isLifted = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TimelineStyle.shape
            .fill(TimelineStyle.fill(state, in: colorScheme, isLifted: isLifted))
            // The tint is translucent; the opaque base keeps the hour lines
            // from showing through and striking out the text.
            .background(.background, in: TimelineStyle.shape)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(TimelineStyle.bar(state))
                    .frame(width: TimelineStyle.barWidth)
            }
            .clipShape(TimelineStyle.shape)
    }
}

/// How a timeline takes an open block off its day, for the Mac's context menu
/// and VoiceOver. Only tomorrow's timeline passes one; Today has none.
struct BlockRemoval {
    /// The menu item and action name, e.g. "Remove from Tomorrow".
    let title: String
    /// Whether this block is offered the removal at all: on today, only one
    /// that hasn't started (`Block.isRemovableFromPlan`).
    var allows: (Block) -> Bool = { _ in true }
    /// `.unchanged` when it couldn't be removed (closed, or not after
    /// today); `.unsaved` when the save failed and the removal stays pending
    /// (see `BlockEditing.remove`).
    let perform: (Block) -> EditResult
}

/// How a timeline sends an open timed block to the Anytime strip ("Move to
/// Anytime"), for the Mac's context menu and VoiceOver. Both tabs pass one.
struct AnytimeMove {
    /// Whether the block is offered the move: open and timed.
    var allows: (Block) -> Bool = \.isReschedulable
    let perform: (Block) -> EditResult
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
    /// Set on reschedulable blocks, for the VoiceOver move and resize
    /// actions and the keyboard's (`BlockKeyCommand`).
    var reschedule: Reschedule?
    /// Set on blocks that can be taken off the day.
    var removal: BlockRemoval?
    /// Set on blocks that can go to the Anytime strip.
    var anytimeMove: AnytimeMove?
    /// Opens the block's task, as VoiceOver's default action and on return.
    /// Nil leaves the block with no default action, button trait or hint.
    var onOpen: (() -> Void)?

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

    private enum Layout {
        /// Title on up to two lines with the time range below.
        case full
        /// Checkbox and the title alone: one line, or two if the block is tall
        /// enough, so a narrow column keeps more of the title.
        case compact
        /// Checkbox only; the title is in the VoiceOver label and the Mac tooltip.
        case checkboxOnly
        /// No checkbox (tomorrow), so the room it would take shows the title:
        /// one line in the small font, cut off at the trailing edge rather
        /// than truncated, so the few letters that fit aren't spent on an
        /// ellipsis. Shares a narrow calendar event's font and trailing
        /// padding, though `EventContent` truncates its title instead.
        case clippedTitle
    }

    private var layout: Layout {
        if size.width < titleMinWidth { return onToggle == nil ? .clippedTitle : .checkboxOnly }
        if size.height >= fullContentMinHeight, size.width >= fullContentMinWidth {
            return .full
        }
        return .compact
    }

    private var isShort: Bool { minutes < TimelineStyle.shortMinutes }
    private var isDone: Bool { state == .done }
    private var title: String { block.todo?.title ?? "" }

    private var start: String { TimelineHours.label(forMinute: span.lowerBound) }
    private var end: String { TimelineHours.label(forMinute: span.upperBound) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: TimelineStyle.contentSpacing) {
            if onToggle != nil {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(isShort ? TimelineStyle.shortCheckboxFont : TimelineStyle.checkboxFont)
                    .foregroundStyle(.tint)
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
                    Text(title)
                        .font(isShort ? TimelineStyle.shortTitleFont : TimelineStyle.titleFont)
                        .foregroundStyle(isDone ? .secondary : .primary)
                        .lineLimit(size.height >= fullContentMinHeight ? 2 : 1)
                    if layout == .full {
                        Text("\(start) – \(end)")
                            .font(TimelineStyle.timeFont)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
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
            if let onToggle {
                Button(action: onToggle) {
                    Color.clear
                        .frame(width: min(TimelineStyle.checkboxHitWidth, size.width), height: size.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        // Only a block that moves or opens takes focus: not the drag's
        // ghost, nor a done block on tomorrow.
        .focusable(reschedule != nil || onOpen != nil)
        #if os(macOS)
        // The ring follows the block's rounded corners.
        .contentShape(.focusEffect, TimelineStyle.shape)
        #endif
        .onKeyPress(keys: [.upArrow, .downArrow, .return], action: handleKey)
        .help(title)
        .doneFeedback(isDone: isDone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(start) to \(end), \(state.spokenName)")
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
        // that lifts the block; VoiceOver has the same action there.
        .contextMenu {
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

    /// VoiceOver can't drag, so each 15-minute step is an action. Steps that
    /// would change nothing (at a bound, or at the minimum length) are left out.
    @ViewBuilder
    private var rescheduleActions: some View {
        if let reschedule, let startMinute = block.startMinute {
            let minutes = block.plannedMinutes
            let step = TimeGrid.step
            let earlier = BlockDrag.steppedStart(start: startMinute, minutes: minutes, by: -1, bounds: reschedule.bounds)
            let later = BlockDrag.steppedStart(start: startMinute, minutes: minutes, by: 1, bounds: reschedule.bounds)
            let longer = BlockDrag.steppedMinutes(start: startMinute, minutes: minutes, by: 1, bounds: reschedule.bounds)
            let shorter = BlockDrag.steppedMinutes(start: startMinute, minutes: minutes, by: -1, bounds: reschedule.bounds)
            if earlier != startMinute {
                Button("Move \(step) minutes earlier") { move(to: earlier, with: reschedule) }
            }
            if later != startMinute {
                Button("Move \(step) minutes later") { move(to: later, with: reschedule) }
            }
            if longer != minutes {
                Button("Make \(step) minutes longer") { resize(to: longer, from: startMinute, with: reschedule) }
            }
            if shorter != minutes {
                Button("Make \(step) minutes shorter") { resize(to: shorter, from: startMinute, with: reschedule) }
            }
        }
    }

    /// A key press while the block has focus (`BlockKeyCommand`). A step at
    /// a bound is still handled, so the scroll view doesn't take the key and
    /// jump away from the block.
    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let key: BlockKeyCommand.Key = switch press.key {
        case .upArrow: .up
        case .downArrow: .down
        default: .return
        }
        guard let command = BlockKeyCommand(key: key, modifiers: .init(press.modifiers)) else { return .ignored }
        if command == .open {
            guard let onOpen else { return .ignored }
            // A held return opens once.
            if press.phase == .down { onOpen() }
            return .handled
        }
        guard let reschedule, let startMinute = block.startMinute else { return .ignored }
        switch command.change(start: startMinute, minutes: block.plannedMinutes, bounds: reschedule.bounds) {
        case .move(let newStart): move(to: newStart, with: reschedule)
        case .resize(let newMinutes): resize(to: newMinutes, from: startMinute, with: reschedule)
        case nil: break
        }
        return .handled
    }

    private func move(to newStart: Int, with reschedule: Reschedule) {
        guard reschedule.onMove(newStart) else { return }
        let newEnd = BlockLength.end(start: newStart, minutes: block.plannedMinutes)
        announce("Moved to \(TimelineHours.label(forMinute: newStart)) to \(TimelineHours.label(forMinute: newEnd))")
    }

    private func resize(to newMinutes: Int, from startMinute: Int, with reschedule: Reschedule) {
        guard reschedule.onResize(newMinutes) else { return }
        announce("Ends at \(TimelineHours.label(forMinute: startMinute + newMinutes))")
    }

    private func remove(with removal: BlockRemoval) {
        // Read before removing: the deleted block no longer has a todo to ask.
        let name = title
        if let message = removal.perform(block).announcement("\(name) removed") {
            announceEdit(message)
        }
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

private extension BlockKeyCommand.Modifiers {
    /// The four that choose a command; caps lock, and the function and
    /// numeric-pad flags the Mac sets on arrow keys, don't count.
    init(_ modifiers: EventModifiers) {
        self = []
        if modifiers.contains(.option) { insert(.option) }
        if modifiers.contains(.shift) { insert(.shift) }
        if modifiers.contains(.command) { insert(.command) }
        if modifiers.contains(.control) { insert(.control) }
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
