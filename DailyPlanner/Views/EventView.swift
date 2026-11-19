import SwiftUI

/// A calendar event's background: a grey rounded rectangle with a hairline and
/// the calendar's colour on the leading bar.
///
/// Like `BlockFill`, drawn under the now-line while the content sits above it.
struct EventFill: View {
    let color: CalendarEvent.RGB?
    /// A timed event shown as Free: lighter, with a dashed outline (D10).
    var isFree = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TimelineStyle.shape
            .fill(isFree ? TimelineStyle.eventFreeFill(in: colorScheme) : TimelineStyle.eventFill(in: colorScheme))
            // The opaque base keeps the hour lines from striking out the text.
            .background(.background, in: TimelineStyle.shape)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(TimelineStyle.eventBar(color))
                    .frame(width: TimelineStyle.barWidth)
            }
            .clipShape(TimelineStyle.shape)
            .overlay {
                if isFree {
                    TimelineStyle.shape.strokeBorder(
                        .secondary,
                        style: StrokeStyle(lineWidth: TimelineStyle.eventFreeStrokeWidth, dash: TimelineStyle.eventFreeDash)
                    )
                } else {
                    TimelineStyle.shape.strokeBorder(.separator, lineWidth: TimelineStyle.eventStrokeWidth)
                }
            }
    }
}

/// A timed event's title and times, sized to its frame. Read-only: no checkbox
/// and no drag; a tap opens its details when `opens` is set.
struct EventContent: View {
    let event: DayEvents.Timed
    let size: CGSize
    /// Drawn duration in minutes (after clipping to the hour range).
    let minutes: Int
    /// Opens the event's details on a tap.
    var opens = false

    /// Scales like `BlockContent`'s tiers, so events and blocks change layout
    /// at the same sizes.
    @ScaledMetric(relativeTo: .subheadline) private var fullContentMinHeight = TimelineStyle.fullContentMinHeight
    @ScaledMetric(relativeTo: .subheadline) private var titleMinWidth = TimelineStyle.titleMinWidth
    @ScaledMetric(relativeTo: .caption2) private var narrowTitleMinWidth = TimelineStyle.eventNarrowTitleMinWidth

    private var isShort: Bool { minutes < TimelineStyle.shortMinutes }
    /// Too narrow for the normal title and the times, as overlapping events
    /// are in the lane. It still gets what fits of the title in the smallest
    /// font.
    private var isNarrow: Bool { size.width < titleMinWidth }
    private var hasRoomForTimes: Bool { size.height >= fullContentMinHeight }
    private var title: String { event.event.title }
    /// Said after the times (D9): a free event doesn't count against free time
    /// and Add to … doesn't step over it. Busy ones get no extra word.
    private var availabilityWord: String { event.event.availability == .free ? ", free" : "" }

    /// The event's real times, not its span: one clipped to the hour range or
    /// at midnight still reads when it really starts and ends.
    private var start: String { TimelineHours.label(forMinute: TimelineGeometry.minute(of: event.event.start)) }
    private var end: String { TimelineHours.label(forMinute: TimelineGeometry.minute(of: event.event.end)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // A column too narrow even for that shows only the fill.
            if size.width >= narrowTitleMinWidth {
                WordWrappedTitle(title: title, lineLimit: hasRoomForTimes ? 2 : 1)
                    .font(isShort || isNarrow ? TimelineStyle.shortTitleFont : TimelineStyle.titleFont)
                    .foregroundStyle(.secondary)
                if hasRoomForTimes, !isNarrow {
                    // The lane is narrow, so the range falls back to its start.
                    ViewThatFits(in: .horizontal) {
                        Text("\(start) – \(end)")
                        Text(start)
                    }
                    .font(TimelineStyle.timeFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
            }
        }
        .padding(.leading, TimelineStyle.barWidth + TimelineStyle.horizontalPadding)
        .padding(.trailing, isNarrow ? TimelineStyle.eventNarrowTrailingPadding : TimelineStyle.horizontalPadding)
        .padding(.vertical, isShort ? TimelineStyle.shortVerticalPadding : TimelineStyle.verticalPadding)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        // Events aren't on the 15-minute grid, so one can be shorter than a line.
        .clipShape(TimelineStyle.shape)
        #if os(iOS)
        // A swipe starting here scrolls either way; without `opens` a tap
        // does nothing.
        .allowsHitTesting(opens)
        #else
        .contentShape(TimelineStyle.shape)
        .help("\(title)\n\(start) – \(end) · \(event.event.calendarTitle)")
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(start) to \(end)\(availabilityWord), calendar event, \(event.event.calendarTitle)")
        .accessibilitySortPriority(Double(24 * 60 - event.startMinute))
        .opensEvent(event.event, isEnabled: opens)
    }
}

/// All-day events, and timed ones covering the whole day, in a row above the
/// timeline. The chrome (bar background and hairline) is the caller's.
///
/// One line: as many events side by side as fit at a readable width, and a
/// "+2" for the rest, which expands the row to every event (and collapses it
/// again). So a busy day costs the grid one line, not three.
///
/// Applies the timeline's Dynamic Type cap above `AllDayEventsContent`, whose
/// `@ScaledMetric`s need to read the capped size so "All-day" stays on the
/// block column.
struct AllDayEventsRow: View {
    let events: [CalendarEvent]
    /// Opens an event's details on a tap.
    var opensEvents = false

    var body: some View {
        AllDayEventsContent(events: events, opensEvents: opensEvents)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

private struct AllDayEventsContent: View {
    let events: [CalendarEvent]
    let opensEvents: Bool

    @ScaledMetric(relativeTo: .caption) private var gutterWidth = TimelineStyle.gutterWidth
    @ScaledMetric(relativeTo: .caption) private var rowHeight = TimelineStyle.allDayRowHeight
    @ScaledMetric(relativeTo: .caption) private var eventMinWidth = TimelineStyle.allDayEventMinWidth
    @ScaledMetric(relativeTo: .caption) private var moreWidth = TimelineStyle.allDayMoreWidth
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The block column's width, which decides how many events share a line.
    @State private var width: CGFloat = 0
    @State private var isExpanded = false

    private var spacing: CGFloat { TimelineStyle.allDayRowSpacing }

    /// Lines shown expanded before the row scrolls, and how many fit when it
    /// does: the part line shows there's more.
    private var visibleLines: (full: Int, capped: Double) {
        dynamicTypeSize.isAccessibilitySize
            ? TimelineStyle.allDayVisibleLinesAccessibility
            : TimelineStyle.allDayVisibleLines
    }

    /// Events that fit on a line at their minimum width, at least one, with
    /// or without the "+2" beside them.
    private func perLine(reservingMore: Bool) -> Int {
        let available = width - (reservingMore ? moreWidth + spacing : 0)
        return max(1, Int((available + spacing) / (eventMinWidth + spacing)))
    }

    /// Whether every event fits on one line without the control.
    private var fitsOnOneLine: Bool { events.count <= perLine(reservingMore: false) }

    var body: some View {
        HStack(alignment: .top, spacing: TimelineStyle.gutterSpacing) {
            Text("All-day")
                .font(TypeScale.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: gutterWidth, height: rowHeight, alignment: .trailing)
                // The container's label says it.
                .accessibilityHidden(true)
            lines
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
        .padding(.leading, TimelineStyle.leadingInset)
        .padding(.trailing, TimelineStyle.trailingInset)
        .padding(.vertical, TimelineStyle.allDayVerticalPadding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("All-day events")
        // Above the Anytime strip and the grid summary.
        .accessibilitySortPriority(Double(24 * 60 + 3))
        // Gone when the events no longer need it, so a later busy day
        // starts collapsed again.
        .onChange(of: fitsOnOneLine) { _, fits in if fits { isExpanded = false } }
    }

    @ViewBuilder
    private var lines: some View {
        if fitsOnOneLine {
            line(events, columns: events.count, control: nil)
        } else {
            let columns = perLine(reservingMore: true)
            if isExpanded {
                expanded(columns: columns)
            } else {
                line(Array(events.prefix(columns)), columns: columns, control: .more(events.count - columns))
            }
        }
    }

    /// Every event, a grid of `columns`, with the collapse control after the
    /// last. Scrolls past the visible lines.
    @ViewBuilder
    private func expanded(columns: Int) -> some View {
        let chunks = stride(from: 0, to: events.count, by: columns).map {
            Array(events[$0..<min($0 + columns, events.count)])
        }
        let grid = VStack(spacing: spacing) {
            ForEach(chunks.indices, id: \.self) { index in
                line(chunks[index], columns: columns, control: index == chunks.count - 1 ? .less : .spacer)
            }
        }
        if chunks.count > visibleLines.full {
            ScrollView(.vertical) { grid }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: visibleLines.capped * (rowHeight + spacing))
                .scrollEdgeFade(length: rowHeight / 2)
        } else {
            grid
        }
    }

    private enum Control {
        /// "+n": shows the rest.
        case more(Int)
        /// Collapses the row again.
        case less
        /// Keeps the grid's columns in line with the control's.
        case spacer
    }

    /// Up to `columns` events of equal width, then the control, if any.
    private func line(_ chunk: [CalendarEvent], columns: Int, control: Control?) -> some View {
        HStack(spacing: spacing) {
            ForEach(chunk) { AllDayEventView(event: $0, height: rowHeight, opens: opensEvents) }
            // Empty slots, so a short last line keeps the grid's widths.
            ForEach(chunk.count..<max(columns, chunk.count), id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity, maxHeight: rowHeight)
            }
            if let control {
                controlView(control)
                    .frame(width: moreWidth, height: rowHeight)
            }
        }
    }

    @ViewBuilder
    private func controlView(_ control: Control) -> some View {
        switch control {
        case .more(let hidden):
            AllDayToggle(isExpanded: false, hidden: hidden, height: rowHeight) { toggle() }
        case .less:
            AllDayToggle(isExpanded: true, hidden: 0, height: rowHeight) { toggle() }
        case .spacer:
            Color.clear
        }
    }

    private func toggle() {
        withAnimation(Motion.standard(reduceMotion: reduceMotion)) { isExpanded.toggle() }
    }
}

/// "+2", or a chevron to collapse: accent on the wash, a button by the Wash
/// Rule, in the events' shape. Inside the dense timeline it's as tall as an
/// all-day row, the documented exception to 44 pt; its hit area takes the
/// row's padding too.
private struct AllDayToggle: View {
    let isExpanded: Bool
    let hidden: Int
    let height: CGFloat
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            Group {
                if isExpanded {
                    Image(systemName: "chevron.up")
                        .font(TimelineStyle.allDayToggleFont)
                } else {
                    Text("+\(hidden)")
                        .font(TimelineStyle.allDayToggleFont)
                        .monospacedDigit()
                }
            }
            .foregroundStyle(Palette.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.accentWash(in: colorScheme), in: TimelineStyle.shape)
            // Out into the row's padding, so a tap just above or below lands.
            .contentShape(Rectangle().inset(by: -TimelineStyle.allDayVerticalPadding))
        }
        .buttonStyle(.plain)
        .help(isExpanded ? "Show fewer all-day events" : "Show \(hidden) more all-day events")
        .accessibilityLabel(isExpanded ? "Show fewer all-day events" : "Show \(hidden) more all-day events")
    }
}

private struct AllDayEventView: View {
    let event: CalendarEvent
    let height: CGFloat
    let opens: Bool

    var body: some View {
        Text(event.title)
            .font(TimelineStyle.allDayTitleFont)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.leading, TimelineStyle.barWidth + TimelineStyle.horizontalPadding)
            .padding(.trailing, TimelineStyle.horizontalPadding)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .leading)
            .background { EventFill(color: event.calendarColor) }
            .contentShape(TimelineStyle.shape)
            .help("\(event.title)\nAll day · \(event.calendarTitle)")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(event.title), all day, calendar event, \(event.calendarTitle)")
            .opensEvent(event, isEnabled: opens)
    }
}
