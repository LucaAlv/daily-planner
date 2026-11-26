import SwiftUI

/// Shown over the planning page's grid when the planned day has no committed
/// blocks. It centres in the blocks column, right of the hour gutter, so the
/// patch behind it never covers an hour label or the now pill. With events in
/// the lane it takes the part of the column beside them, which is empty
/// whenever this shows, so it never runs into an event.
///
/// Follows the timeline's Dynamic Type cap, like `AllDayEventsRow`: the cap
/// sits above `EmptyPlanContent`, whose gutter is a `@ScaledMetric` and must
/// read the capped size to line up with the timeline's.
struct EmptyPlanMessage: View {
    /// "Today" or "Tomorrow".
    let dayName: String
    /// Nothing to drag yet: the hint says where tasks come from instead.
    let backlogIsEmpty: Bool
    let lane: EventLane

    var body: some View {
        EmptyPlanContent(dayName: dayName, backlogIsEmpty: backlogIsEmpty, lane: lane)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            // Over the timeline's grid and drop target, which must still get taps and drops.
            .allowsHitTesting(false)
    }
}

private struct EmptyPlanContent: View {
    let dayName: String
    let backlogIsEmpty: Bool
    let lane: EventLane

    @ScaledMetric(relativeTo: .caption) private var gutterWidth = TimelineStyle.gutterWidth

    var body: some View {
        if lane.isReserved {
            // The overlay sees the whole timeline; the blocks column is laid
            // out inside its leading inset, right of the hour gutter, exactly
            // as `DayTimeline` does (`TimelineStyle.contentWidth`).
            GeometryReader { proxy in
                let content = TimelineStyle.contentWidth(proxy.size.width - TimelineStyle.leadingInset, gutterWidth: gutterWidth)
                let blocks = lane.areas(width: content, gap: TimelineStyle.eventLaneGap).blocks
                message
                    .frame(width: blocks.width)
                    .frame(maxHeight: .infinity)
                    .padding(.leading, TimelineStyle.leadingInset + gutterWidth + TimelineStyle.gutterSpacing + blocks.x)
            }
        } else {
            // Beside the hour gutter, as on the Timeline (`EmptyDayMessage`).
            message
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.leading, TimelineStyle.leadingInset + gutterWidth + TimelineStyle.gutterSpacing)
                .padding(.trailing, TimelineStyle.trailingInset)
        }
    }

    private var message: some View {
        VStack(spacing: Spacing.xs) {
            Text("Nothing planned for \(["Today", "Tomorrow", "Yesterday"].contains(dayName) ? dayName.lowercased() : dayName)")
                .font(PlanStyle.emptyTitleFont)
                .foregroundStyle(.secondary)
            Text(backlogIsEmpty ? "Add tasks to the Backlog first." : "Drag a backlog task here to give it a time.")
                .font(PlanStyle.emptyHintFont)
                .foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.center)
        // Over a patch of the canvas so hour lines don't run through the
        // text, as on the Timeline.
        .padding(Spacing.s)
        .background(RoundedRectangle(cornerRadius: Radius.panel).fill(.background))
        .padding(Spacing.l)
        .allowsHitTesting(false)
    }
}
