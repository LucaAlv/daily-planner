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

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TimelineStyle.shape
            .fill(TimelineStyle.fill(state, in: colorScheme))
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

/// A block's checkbox, title and time, sized to the block's frame.
struct BlockContent: View {
    let block: Block
    let state: BlockState
    let size: CGSize
    /// Drawn duration in minutes (after clipping to the hour range).
    let minutes: Int
    let onToggle: () -> Void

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
    }

    private var layout: Layout {
        if size.width < titleMinWidth { return .checkboxOnly }
        if size.height >= fullContentMinHeight, size.width >= fullContentMinWidth {
            return .full
        }
        return .compact
    }

    private var isShort: Bool { minutes < TimelineStyle.shortMinutes }
    private var isDone: Bool { state == .done }
    private var title: String { block.todo?.title ?? "" }

    private var start: String { TimelineHours.label(forMinute: block.startMinute ?? 0) }
    private var end: String { TimelineHours.label(forMinute: block.endMinute ?? 0) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: TimelineStyle.contentSpacing) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(isShort ? TimelineStyle.shortCheckboxFont : TimelineStyle.checkboxFont)
                .foregroundStyle(.tint)
                .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
            if layout != .checkboxOnly {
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
        .padding(.trailing, TimelineStyle.horizontalPadding)
        .padding(.vertical, isShort ? TimelineStyle.shortVerticalPadding : TimelineStyle.verticalPadding)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        // The whole block, not just its text, takes the move gesture.
        .contentShape(TimelineStyle.shape)
        .overlay(alignment: .leading) {
            Button(action: onToggle) {
                Color.clear
                    .frame(width: min(TimelineStyle.checkboxHitWidth, size.width), height: size.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .help(title)
        .doneFeedback(isDone: isDone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(start) to \(end), \(state.spokenName)")
        .accessibilityAction(named: isDone ? "Mark not done" : "Mark done", onToggle)
        .accessibilitySortPriority(Double(24 * 60 - (block.startMinute ?? 0)))
    }
}

private extension View {
    /// A success haptic on iOS when a block becomes done; none on undo.
    @ViewBuilder
    func doneFeedback(isDone: Bool) -> some View {
        #if os(iOS)
        sensoryFeedback(.success, trigger: isDone) { wasDone, isDone in !wasDone && isDone }
        #else
        self
        #endif
    }
}
