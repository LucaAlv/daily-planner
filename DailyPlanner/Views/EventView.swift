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
                Text(title)
                    .font(isShort || isNarrow ? TimelineStyle.shortTitleFont : TimelineStyle.titleFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(hasRoomForTimes ? 2 : 1)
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var visibleRows: (full: Int, capped: Double) {
        dynamicTypeSize.isAccessibilitySize
            ? TimelineStyle.allDayVisibleRowsAccessibility
            : TimelineStyle.allDayVisibleRows
    }

    var body: some View {
        HStack(alignment: .top, spacing: TimelineStyle.gutterSpacing) {
            Text("All-day")
                .font(TypeScale.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: gutterWidth, height: rowHeight, alignment: .trailing)
                // The container's label says it.
                .accessibilityHidden(true)
            rows
        }
        .padding(.leading, TimelineStyle.leadingInset)
        .padding(.trailing, TimelineStyle.trailingInset)
        .padding(.vertical, TimelineStyle.allDayVerticalPadding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("All-day events")
        // Above the Anytime strip and the grid summary.
        .accessibilitySortPriority(Double(24 * 60 + 3))
    }

    @ViewBuilder
    private var rows: some View {
        let list = VStack(spacing: TimelineStyle.allDayRowSpacing) {
            ForEach(events) { AllDayEventView(event: $0, height: rowHeight, opens: opensEvents) }
        }
        if events.count > visibleRows.full {
            ScrollView(.vertical) { list }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: visibleRows.capped * (rowHeight + TimelineStyle.allDayRowSpacing))
        } else {
            list
        }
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
