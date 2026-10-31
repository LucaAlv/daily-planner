import SwiftUI

/// A scrollable vertical day timeline, like Calendar's day view: one labelled
/// hour line per hour of `hours`, both ends included.
///
/// Not named `TimelineView`, which is SwiftUI's periodic-update view.
struct DayTimeline: View {
    let hours: TimelineHours

    var body: some View {
        ScrollView(.vertical) {
            TimelineContent(geometry: TimelineGeometry(hours: hours))
                // The gutter and insets scale with the labels, so they share the
                // labels' cap; otherwise the gutter would outgrow the capped labels.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }
}

/// The scroll content. Lives in its own view so its `@ScaledMetric`s read the
/// capped Dynamic Type size applied by `DayTimeline`.
private struct TimelineContent: View {
    let geometry: TimelineGeometry

    /// Fits the widest en_US label ("10:00 AM") at the default text size.
    @ScaledMetric(relativeTo: .caption) private var gutterWidth = 58
    /// Room above the first and below the last hour line for half a label,
    /// since labels are centred on their lines. Scroll-content y of a minute is
    /// therefore `verticalInset + geometry.y(forMinute:)`; scroll-to-now uses
    /// that with `ScrollPosition.scrollTo(y:)`.
    @ScaledMetric(relativeTo: .caption) private var verticalInset = 12

    var body: some View {
        ZStack(alignment: .topLeading) {
            HourGrid(geometry: geometry, gutterWidth: gutterWidth)
            // Blocks go here, positioned with `geometry` in the "timeline" space.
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
}

/// Hour lines with their labels in a leading gutter. Decorative, so VoiceOver
/// gets one summary element instead of stepping through every hour.
private struct HourGrid: View {
    let geometry: TimelineGeometry
    let gutterWidth: CGFloat

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let hours = geometry.hours
        ZStack(alignment: .topLeading) {
            ForEach(hours.hourMarks, id: \.self) { hour in
                HStack(spacing: 8) {
                    Text(TimelineHours.label(forHour: hour))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(width: gutterWidth, alignment: .trailing)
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
        .accessibilityLabel(
            "Timeline, \(TimelineHours.label(forHour: hours.start)) to \(TimelineHours.label(forHour: hours.end))"
        )
    }
}

#Preview("6–24") {
    DayTimeline(hours: .default)
}

#Preview("9–17") {
    DayTimeline(hours: TimelineHours(start: 9, end: 17))
}
