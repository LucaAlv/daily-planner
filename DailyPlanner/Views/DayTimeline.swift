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
    /// A block is lifted, so the finger or pointer moves it instead of the timeline.
    @State private var isDragging = false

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
                blocks: blocks, nowMinute: visibleNowMinute, onToggle: onToggle, isDragging: $isDragging
            )
        }
        .scrollDisabled(isDragging)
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
    @Binding var isDragging: Bool

    #if os(iOS)
    /// The lifted block and how far it has moved, from the touch recognizer
    /// (`BlockHoldDrag`), which resets it on end and cancel. Also reset when
    /// its block leaves `blocks`.
    @State private var recognizerPreview: DragPreview?
    private var preview: DragPreview? { recognizerPreview }
    #else
    /// The lifted block and how far it has moved, from the Mac's drag. A
    /// `@GestureState`, so it resets on its own when the gesture ends or is
    /// cancelled.
    @GestureState private var gesturePreview: DragPreview?
    private var preview: DragPreview? { gesturePreview }
    #endif

    struct DragPreview: Equatable {
        let blockID: ObjectIdentifier
        /// Where the block would start if dropped now, snapped and clamped by `BlockDrag`.
        let startMinute: Int
    }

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
                            .offset(x: placement.frame.minX, y: placement.frame.minY + dragOffset(placement.block))
                            .zIndex(isDragged(placement.block) ? 1 : 0)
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
                        // Done blocks keep their slot, and their checkbox keeps working.
                        #if os(iOS)
                        .gesture(BlockHoldDrag(isEnabled: isMovable(placement.block)) { translation in
                            updateRecognizerPreview(for: placement.block, translation: translation)
                        })
                        #else
                        .gesture(moveGesture(for: placement.block), including: isMovable(placement.block) ? .all : .subviews)
                        #endif
                        .offset(x: placement.frame.minX, y: placement.frame.minY + dragOffset(placement.block))
                        .zIndex(isDragged(placement.block) ? 1 : 0)
                    }
                }
            }
        }
        .onChange(of: preview != nil) { _, dragging in isDragging = dragging }
        #if os(iOS)
        // A block that leaves mid-drag (midnight, sync) takes its recognizer
        // with it, which may never report the cancel; without this the
        // timeline would stay unscrollable.
        .onChange(of: blocks.map(ObjectIdentifier.init)) { _, ids in
            if let id = recognizerPreview?.blockID, !ids.contains(id) { recognizerPreview = nil }
        }
        #endif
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

    /// Open, timed blocks move; done blocks keep their slot.
    private func isMovable(_ block: Block) -> Bool {
        block.isOpen && !block.isAnytime
    }

    #if os(macOS)
    /// A plain drag: a wheel or trackpad scroll doesn't compete with it. The
    /// translation is in the "timeline" space, so the block moving under the
    /// pointer doesn't feed back into it.
    private func moveGesture(for block: Block) -> some Gesture {
        let blockID = ObjectIdentifier(block)
        let start = block.startMinute
        let minutes = block.plannedMinutes
        let geometry = geometry
        return DragGesture(minimumDistance: 3, coordinateSpace: .named("timeline"))
            .updating($gesturePreview) { value, preview, _ in
                guard let start else { return }
                let moved = Self.movedStart(start: start, minutes: minutes, height: value.translation.height, geometry: geometry)
                preview = DragPreview(blockID: blockID, startMinute: moved)
            }
    }
    #else
    /// One block lifts at a time: a hold that begins while another block is
    /// lifted is turned down, and its recognizer then stays silent until it
    /// ends, so it can neither take over the lift nor clear it.
    private func updateRecognizerPreview(for block: Block, translation: CGFloat?) -> Bool {
        let blockID = ObjectIdentifier(block)
        if let current = recognizerPreview, current.blockID != blockID { return false }
        guard let translation else {
            recognizerPreview = nil
            return true
        }
        guard let start = block.startMinute else { return false }
        recognizerPreview = DragPreview(
            blockID: blockID,
            startMinute: Self.movedStart(start: start, minutes: block.plannedMinutes, height: translation, geometry: geometry)
        )
        return true
    }
    #endif

    /// The drop start for a drag of `height` points, inside the drawn hour range.
    nonisolated private static func movedStart(start: Int, minutes: Int, height: CGFloat, geometry: TimelineGeometry) -> Int {
        BlockDrag.movedStart(
            start: start, minutes: minutes, deltaMinutes: geometry.minutes(forHeight: height),
            bounds: geometry.hours.startMinute..<geometry.hours.endMinute
        )
    }

    private func isDragged(_ block: Block) -> Bool {
        preview?.blockID == ObjectIdentifier(block)
    }

    private func dragOffset(_ block: Block) -> CGFloat {
        guard let preview, preview.blockID == ObjectIdentifier(block), let start = block.startMinute else { return 0 }
        return geometry.height(forMinutes: preview.startMinute - start)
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

#if os(iOS)
/// The touch move gesture: hold for 0.3 s, then drag, like Calendar. A UIKit
/// long press rather than SwiftUI's `LongPressGesture.sequenced(before:
/// DragGesture)`, which on iOS 26 keeps a swipe that starts on a block from
/// scrolling the timeline. Until the hold is recognised, moving the finger
/// fails the long press and the scroll view takes the swipe.
///
/// Reports the vertical translation since recognition, in the "timeline"
/// space, then nil when the gesture ends or is cancelled.
private struct BlockHoldDrag: UIGestureRecognizerRepresentable {
    var isEnabled: Bool
    /// Returns whether this hold may lift its block; one turned down at
    /// recognition gets no further calls.
    let onChange: (CGFloat?) -> Bool

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// Where the hold was recognised; translations are measured from it.
        var startY: CGFloat = 0
        /// Whether `onChange` accepted the hold at recognition.
        var isLifting = false

        /// SwiftUI's own recognizers on the block, the checkbox `Button`
        /// among them, wait for the hold to fail. Otherwise the checkbox
        /// wins as the child gesture, and a hold on it ticks instead of
        /// lifting. A quick tap fails the hold at touch-up, so it still ticks
        /// at once. The scroll view's pan sits on another view and keeps its
        /// own rules.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            other.view === gestureRecognizer.view
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.3
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let y = context.converter.location(in: .named("timeline")).y
        switch recognizer.state {
        case .began:
            context.coordinator.startY = y
            context.coordinator.isLifting = onChange(0)
        case .changed:
            if context.coordinator.isLifting { _ = onChange(y - context.coordinator.startY) }
        default:
            if context.coordinator.isLifting { _ = onChange(nil) }
            context.coordinator.isLifting = false
        }
    }
}
#endif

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
