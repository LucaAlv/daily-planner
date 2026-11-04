import SwiftUI

/// Tasks committed to the day without a time, in a strip above the timeline.
/// The chrome (bar background and hairline) is the caller's.
///
/// Applies the timeline's Dynamic Type cap above `AnytimeStripContent`, whose
/// `@ScaledMetric`s need to read the capped size so "Anytime" stays on the
/// block column.
struct AnytimeStrip: View {
    let blocks: [Block]
    let onToggle: (Block) -> Void
    let onOpen: (Block) -> Void

    var body: some View {
        AnytimeStripContent(blocks: blocks, onToggle: onToggle, onOpen: onOpen)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

private struct AnytimeStripContent: View {
    let blocks: [Block]
    let onToggle: (Block) -> Void
    let onOpen: (Block) -> Void

    @ScaledMetric(relativeTo: .caption) private var gutterWidth = TimelineStyle.gutterWidth
    @ScaledMetric(relativeTo: .subheadline) private var rowHeight = TimelineStyle.anytimeRowHeight
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var visibleRows: (full: Int, capped: Double) {
        dynamicTypeSize.isAccessibilitySize
            ? TimelineStyle.anytimeVisibleRowsAccessibility
            : TimelineStyle.anytimeVisibleRows
    }

    var body: some View {
        HStack(alignment: .top, spacing: TimelineStyle.gutterSpacing) {
            Text("Anytime")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: gutterWidth, height: rowHeight, alignment: .trailing)
                // The container's label says it.
                .accessibilityHidden(true)
            rows
        }
        .padding(.leading, TimelineStyle.leadingInset)
        .padding(.trailing, TimelineStyle.trailingInset)
        .padding(.vertical, TimelineStyle.anytimeVerticalPadding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Anytime")
        // Below the all-day row, above the grid summary.
        .accessibilitySortPriority(Double(24 * 60 + 2))
    }

    @ViewBuilder
    private var rows: some View {
        let list = VStack(spacing: TimelineStyle.columnGap) {
            ForEach(blocks) { block in
                AnytimeRow(
                    block: block, height: rowHeight,
                    onToggle: { onToggle(block) }, onOpen: { onOpen(block) }
                )
            }
        }
        if blocks.count > visibleRows.full {
            ScrollView(.vertical) { list }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: visibleRows.capped * (rowHeight + TimelineStyle.columnGap))
        } else {
            list
        }
    }
}

/// One anytime block, drawn like a block on the timeline but with its planned
/// length where the time would be.
private struct AnytimeRow: View {
    let block: Block
    let height: CGFloat
    let onToggle: () -> Void
    let onOpen: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isDone: Bool { block.outcome == .done }
    private var title: String { block.todo?.title ?? "" }
    /// Below one minute counts as one, like `Block.endMinute`, so a corrupt
    /// block doesn't read "0m".
    private var minutes: Int { max(block.plannedMinutes, 1) }

    var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .firstTextBaseline, spacing: TimelineStyle.contentSpacing) {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(TimelineStyle.checkboxFont)
                    .foregroundStyle(.tint)
                    .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
                Text(title)
                    .font(TimelineStyle.titleFont)
                    .foregroundStyle(isDone ? .secondary : .primary)
                    .lineLimit(1)
                Spacer(minLength: TimelineStyle.contentSpacing)
                Text(Estimate.short(minutes: minutes))
                    .font(TimelineStyle.timeFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.leading, TimelineStyle.barWidth + TimelineStyle.horizontalPadding)
            .padding(.trailing, TimelineStyle.horizontalPadding)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .contentShape(TimelineStyle.shape)
        }
        .buttonStyle(.plain)
        .background { BlockFill(state: isDone ? .done : .upcoming) }
        // On top of the body's button, so the leading 44 pt tick instead.
        .overlay(alignment: .leading) {
            Button(action: onToggle) {
                Color.clear
                    .frame(width: TimelineStyle.checkboxHitWidth, height: height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .help(title)
        .doneFeedback(isDone: isDone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), anytime, \(Estimate.spoken(minutes: minutes))\(isDone ? ", done" : "")")
        .accessibilityActions {
            Button(isDone ? "Mark not done" : "Mark done", action: onToggle)
        }
        .accessibilityOpen(onOpen)
    }
}
