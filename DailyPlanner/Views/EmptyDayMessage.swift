import SwiftData
import SwiftUI

/// Shown over Today's grid when today has no blocks. The grid and now-line
/// stay visible around it; only its buttons take taps.
///
/// Until anything has been planned it orients a newcomer: the rhythm in three
/// steps, Add a Task, and Show Calendar while calendar access hasn't been
/// asked for, which is where Today asks for it (never on launch). After
/// that it's a short line pointing at the evening's planning. Show Calendar
/// stays on both until access is decided; a refusal isn't brought up here
/// again (Plan's capacity bar and Settings say how to turn it on).
struct EmptyDayMessage: View {
    @Environment(CalendarEventStore.self) private var calendarEvents: CalendarEventStore?
    @Query(FirstRun.anyBlock) private var anyBlock: [Block]
    @State private var trigger = NewTaskTrigger()

    private var isFirstRun: Bool { anyBlock.isEmpty }
    private var asksForCalendar: Bool { calendarEvents?.access == .notDetermined }

    var body: some View {
        Group {
            if isFirstRun {
                // At large text the rhythm can outgrow the timeline's height;
                // the short message fits.
                ViewThatFits(in: .vertical) {
                    orientation
                    short
                }
            } else {
                short
            }
        }
        .frame(maxWidth: FirstRun.messageMaxWidth)
        .padding(.vertical, Spacing.l)
        .padding(.trailing, Spacing.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Beside the hour gutter, so the hour labels and the now pill stay.
        .modifier(BlocksColumnInset())
        // The timeline's own cap: past it neither version fits the column.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .background(trigger.reader)
    }

    /// The rhythm, over a patch of the canvas so hour lines don't run
    /// through the text.
    private var orientation: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            Text("Nothing planned yet")
                .font(TypeScale.heading)
                .accessibilityAddTraits(.isHeader)
                .allowsHitTesting(false)
            RhythmSteps()
                .allowsHitTesting(false)
            buttons(alignment: .leading)
                .padding(.top, Spacing.xs)
        }
        .padding(Spacing.l)
        .background {
            RoundedRectangle(cornerRadius: Radius.panel)
                .fill(.background)
                .allowsHitTesting(false)
        }
    }

    private var short: some View {
        VStack(spacing: Spacing.xs) {
            Text(isFirstRun ? "Nothing planned yet" : "Nothing planned for today")
                .font(TypeScale.subhead)
                .foregroundStyle(.secondary)
                .allowsHitTesting(false)
            Text(isFirstRun
                ? "Add tasks to the Backlog, then plan your day in the evening."
                : "Each evening, plan the next day on the Plan tab.")
                .font(TypeScale.footnote)
                .foregroundStyle(.tertiary)
                .allowsHitTesting(false)
            if isFirstRun || asksForCalendar {
                buttons(alignment: .center)
                    .padding(.top, Spacing.s)
            }
        }
        .multilineTextAlignment(.center)
        .padding(Spacing.s)
        .background {
            RoundedRectangle(cornerRadius: Radius.panel)
                .fill(.background)
                .allowsHitTesting(false)
        }
    }

    /// Add a Task on a first run, then Show Calendar while access isn't
    /// decided. Side by side, or stacked when they don't fit.
    private func buttons(alignment: HorizontalAlignment) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.m) { buttonRow }
            VStack(alignment: alignment, spacing: Spacing.s) { buttonRow }
        }
    }

    @ViewBuilder private var buttonRow: some View {
        if isFirstRun {
            Button("Add a Task", action: trigger.post)
                .buttonStyle(.borderedProminent)
                .tint(Palette.accentFill)
                .fixedSize()
        }
        if let calendarEvents, asksForCalendar {
            CalendarAccessButton(store: calendarEvents, action: .requestAccess, title: CalendarAccess.Action.requestAccess.inlineTitle)
                .buttonStyle(.bordered)
                .fixedSize()
        }
    }
}

/// Insets content to the timeline's blocks column, right of the hour gutter,
/// exactly as `DayTimeline` lays it out (both are capped at accessibility1).
private struct BlocksColumnInset: ViewModifier {
    @ScaledMetric(relativeTo: .caption) private var gutterWidth = TimelineStyle.gutterWidth

    func body(content: Content) -> some View {
        content.padding(.leading, TimelineStyle.leadingInset + gutterWidth + TimelineStyle.gutterSpacing)
    }
}
