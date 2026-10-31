import SwiftUI

/// A scrollable vertical day timeline, like Calendar's day view: one labelled
/// hour line per hour of `hours`, both ends included, with `blocks` laid out in
/// columns and a now-line when `nowMinute` is set.
///
/// Reusable for Plan Tomorrow: there `nowMinute` is nil, so there's no
/// now-line, no "missed" style and no scroll to now.
///
/// Not named `TimelineView`, which is SwiftUI's periodic-update view.
struct DayTimeline: View {
    /// The day shown; scroll-to-now runs once per day.
    let day: Date
    let hours: TimelineHours
    /// Timed blocks to draw, e.g. from `Block.timeline(on:from:)`.
    var blocks: [Block] = []
    /// Wall-clock minute of now when showing today, else nil.
    var nowMinute: Int?
    var onToggle: (Block) -> Void = { _ in }

    var body: some View {
        TimelineScroller(day: day, hours: hours, blocks: blocks, nowMinute: nowMinute, onToggle: onToggle)
            // Everything inside scales with the labels, so it shares their cap;
            // otherwise the gutter would outgrow the capped labels.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// The scroll view and its scroll-to-now logic. Lives below `DayTimeline` so
/// its `@ScaledMetric`s read the capped Dynamic Type size, and the scroll
/// math uses the same values as the drawing.
private struct TimelineScroller: View {
    let day: Date
    let hours: TimelineHours
    let blocks: [Block]
    let nowMinute: Int?
    let onToggle: (Block) -> Void

    /// Fits the widest en_US label ("10:00 AM") at the default text size.
    @ScaledMetric(relativeTo: .caption) private var gutterWidth = 58
    /// Room above the first and below the last hour line for half a label,
    /// since labels are centred on their lines. Scroll-content y of a minute is
    /// therefore `verticalInset + geometry.y(forMinute:)`.
    @ScaledMetric(relativeTo: .caption) private var verticalInset = 12
    /// Grows with the block text, so short blocks keep room for their title.
    @ScaledMetric(relativeTo: .subheadline) private var pointsPerHour = 60

    @State private var position = ScrollPosition(edge: .top)
    @State private var viewport = Viewport()
    /// The day scroll-to-now last ran for; after that, the user's scrolling wins.
    @State private var scrolledDay: Date?
    @State private var isNowVisible = true

    /// What the scroll math needs from the scroll view, in content coordinates.
    struct Viewport: Equatable {
        var containerHeight: CGFloat = 0
        var contentHeight: CGFloat = 0
        var topInset: CGFloat = 0
        var bottomInset: CGFloat = 0

        /// Height not covered by bars.
        var visibleHeight: CGFloat { containerHeight - topInset - bottomInset }

        func clamped(_ offset: CGFloat) -> CGFloat {
            let lowest = -topInset
            let highest = max(lowest, contentHeight + bottomInset - containerHeight)
            return min(max(offset, lowest), highest)
        }
    }

    private var geometry: TimelineGeometry {
        TimelineGeometry(hours: hours, pointsPerHour: pointsPerHour)
    }

    /// `nowMinute` when it falls inside the hour range, so there's a line to show.
    private var visibleNowMinute: Int? {
        guard let nowMinute, (hours.startMinute...hours.endMinute).contains(nowMinute) else { return nil }
        return nowMinute
    }

    private func contentY(forMinute minute: Int) -> CGFloat {
        verticalInset + geometry.y(forMinute: minute)
    }

    var body: some View {
        ScrollView(.vertical) {
            TimelineContent(
                geometry: geometry, gutterWidth: gutterWidth, verticalInset: verticalInset,
                blocks: blocks, nowMinute: visibleNowMinute, onToggle: onToggle
            )
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: Viewport.self) { scroll in
            Viewport(
                containerHeight: scroll.containerSize.height, contentHeight: scroll.contentSize.height,
                topInset: scroll.contentInsets.top, bottomInset: scroll.contentInsets.bottom
            )
        } action: { _, new in
            viewport = new
            // The first measurement: only now is the height known for the 1/3
            // offset, and a scroll fired earlier (e.g. in onAppear) can be dropped.
            scrollToNowOncePerDay()
        }
        .onScrollGeometryChange(for: Bool.self) { [visibleNowMinute] scroll in
            guard let visibleNowMinute else { return true }
            let y = contentY(forMinute: visibleNowMinute)
            let top = scroll.contentOffset.y + scroll.contentInsets.top
            let bottom = scroll.contentOffset.y + scroll.containerSize.height - scroll.contentInsets.bottom
            return (top...max(top, bottom)).contains(y)
        } action: { _, visible in
            isNowVisible = visible
        }
        // Geometry doesn't change at midnight, so the new day needs its own trigger.
        .onChange(of: day) { scrollToNowOncePerDay() }
        .toolbar {
            if visibleNowMinute != nil, !isNowVisible {
                ToolbarItem {
                    Button("Now", systemImage: "clock") {
                        withAnimation { scrollToNow() }
                    }
                }
            }
        }
    }

    private func scrollToNowOncePerDay() {
        guard viewport.containerHeight > 0, scrolledDay != day else { return }
        scrolledDay = day
        scrollToNow()
    }

    /// Puts now a third of the way down the visible area. Without a now-line,
    /// shows the first block near the top, or else the top of the day.
    private func scrollToNow() {
        let target: CGFloat
        if let visibleNowMinute {
            target = contentY(forMinute: visibleNowMinute) - viewport.topInset - viewport.visibleHeight / 3
        } else if let first = blocks.compactMap(\.startMinute).min() {
            target = geometry.y(forMinute: max(first, hours.startMinute)) - viewport.topInset
        } else {
            target = -viewport.topInset
        }
        position.scrollTo(y: viewport.clamped(target))
    }
}

/// The scroll content: hour grid, block fills, now-line, then block content.
private struct TimelineContent: View {
    let geometry: TimelineGeometry
    let gutterWidth: CGFloat
    let verticalInset: CGFloat
    let blocks: [Block]
    /// Only set when inside the hour range.
    let nowMinute: Int?
    let onToggle: (Block) -> Void

    /// A block with its frame in the "timeline" space.
    struct Placement: Identifiable {
        let block: Block
        let frame: CGRect
        let minutes: Int
        let state: BlockState
        var id: Block.ID { block.id }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            HourGrid(geometry: geometry, gutterWidth: gutterWidth, nowMinute: nowMinute)
            // The content height is fixed, so reading the width here has no
            // layout feedback.
            GeometryReader { proxy in
                let placements = placements(width: proxy.size.width)
                ZStack(alignment: .topLeading) {
                    ForEach(placements) { placement in
                        BlockFill(state: placement.state)
                            .frame(width: placement.frame.width, height: placement.frame.height)
                            .offset(x: placement.frame.minX, y: placement.frame.minY)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                    if let nowMinute {
                        NowLine(minute: nowMinute, gutterWidth: gutterWidth)
                            .offset(y: geometry.y(forMinute: nowMinute))
                    }

                    ForEach(placements) { placement in
                        BlockContent(
                            block: placement.block, state: placement.state, size: placement.frame.size,
                            minutes: placement.minutes, onToggle: { onToggle(placement.block) }
                        )
                        .offset(x: placement.frame.minX, y: placement.frame.minY)
                    }
                }
            }
        }
        .frame(
            maxWidth: .infinity,
            minHeight: geometry.contentHeight, maxHeight: geometry.contentHeight,
            alignment: .topLeading
        )
        // y in this space equals `geometry.y(forMinute:)` (the inset is outside it),
        // so drag locations map straight back to minutes.
        .coordinateSpace(.named("timeline"))
        .padding(.vertical, verticalInset)
        .padding(.leading, 8)
    }

    /// Frames from the visible part of each block and its column. Columns
    /// come from the drawn spans, so a block clipped at midnight lays out on
    /// what's on screen.
    private func placements(width: CGFloat) -> [Placement] {
        let visible = blocks.compactMap { block -> (Block, Range<Int>)? in
            guard let start = block.startMinute,
                  let span = geometry.visibleSpan(start: start, minutes: block.plannedMinutes)
            else { return nil }
            return (block, span)
        }
        // Indices as ids: `blocks` is already in a stable order, and CloudKit
        // could in theory duplicate a UUID.
        let slots = BlockLayout.columns(for: visible.enumerated().map { index, item in
            BlockLayout.Span(id: index, start: item.1.lowerBound, minutes: item.1.count)
        })
        let areaX = gutterWidth + TimelineStyle.gutterSpacing
        let areaWidth = max(0, width - areaX - TimelineStyle.trailingInset)

        return visible.enumerated().compactMap { index, item in
            guard let slot = slots[index] else { return nil }
            let (block, span) = item
            let columnWidth = areaWidth / CGFloat(slot.columnCount)
            let gap = slot.column < slot.columnCount - 1 ? TimelineStyle.columnGap : 0
            let frame = CGRect(
                x: areaX + CGFloat(slot.column) * columnWidth,
                y: geometry.y(forMinute: span.lowerBound),
                width: max(0, columnWidth - gap),
                height: geometry.height(forMinutes: span.count)
            )
            return Placement(block: block, frame: frame, minutes: span.count, state: BlockState(block: block, nowMinute: nowMinute))
        }
    }
}

/// The red now-line from the gutter edge to the trailing edge, with the time
/// in a pill in the gutter. Decorative: the grid summary carries the time.
private struct NowLine: View {
    let minute: Int
    let gutterWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Text(TimelineHours.label(forMinute: minute))
                .font(TimelineStyle.nowLabelFont)
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(TimelineStyle.nowColor, in: Capsule())
                .frame(width: gutterWidth, alignment: .trailing)
            Rectangle()
                .fill(TimelineStyle.nowColor)
                .frame(height: TimelineStyle.nowLineHeight)
        }
        // Centre on the line, like the hour labels.
        .alignmentGuide(VerticalAlignment.top) { $0[VerticalAlignment.center] }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Hour lines with their labels in a leading gutter. Decorative, so VoiceOver
/// gets one summary element instead of stepping through every hour.
private struct HourGrid: View {
    let geometry: TimelineGeometry
    let gutterWidth: CGFloat
    let nowMinute: Int?

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let hours = geometry.hours
        ZStack(alignment: .topLeading) {
            ForEach(hours.hourMarks, id: \.self) { hour in
                HStack(spacing: TimelineStyle.gutterSpacing) {
                    Text(TimelineHours.label(forHour: hour))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(width: gutterWidth, alignment: .trailing)
                        // Make room for the now pill.
                        .opacity(isNearNow(hour) ? 0 : 1)
                    Rectangle()
                        .fill(.separator)
                        .frame(height: 1 / displayScale)
                }
                // Centre the label on its line, as Calendar does.
                .alignmentGuide(VerticalAlignment.top) { $0[VerticalAlignment.center] }
                .offset(y: geometry.y(forMinute: hour * 60))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
        // Before the blocks, which are ordered by start time.
        .accessibilitySortPriority(Double(24 * 60 + 1))
    }

    private func isNearNow(_ hour: Int) -> Bool {
        guard let nowMinute else { return false }
        return abs(hour * 60 - nowMinute) <= TimelineStyle.nowLabelClearance
    }

    private var summary: String {
        let hours = geometry.hours
        let range = "Timeline, \(TimelineHours.label(forHour: hours.start)) to \(TimelineHours.label(forHour: hours.end))"
        guard let nowMinute else { return range }
        return "\(range), now \(TimelineHours.label(forMinute: nowMinute))"
    }
}

#Preview("6–24") {
    DayTimeline(day: .now, hours: .default)
}

#Preview("9–17") {
    DayTimeline(day: .now, hours: TimelineHours(start: 9, end: 17))
}
