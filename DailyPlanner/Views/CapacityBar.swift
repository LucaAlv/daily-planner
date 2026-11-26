import SwiftUI

/// "6h 30m planned · 9h free" over a thin bar filled to the planned share. Past
/// the free time the fill and label turn amber and VoiceOver also reads the
/// overrun. With no working hours left to count (past them on today, or none
/// on the timeline) the label says so in place of the free time, the bar
/// stays empty and nothing turns amber (`DayCapacity.hours`). The label and
/// bar are one accessibility element.
///
/// `note`, when set, goes on its own line below the bar and after the spoken
/// value: why calendar events aren't counted, never amber, even over
/// capacity. Beside it sits the way out, when there is one: Show Calendar
/// (the system prompt) before access was asked for, Open Settings after it
/// was turned down. This is where Plan asks for calendar access, in the place
/// that needs the events, instead of a prompt on launch.
struct CapacityBar: View {
    let capacity: DayCapacity
    var note: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nil in previews without one; then the note has no button.
    @Environment(CalendarEventStore.self) private var calendarEvents: CalendarEventStore?

    private var tint: Color { capacity.isOver ? PlanStyle.overColor : PlanStyle.capacityFill }

    var body: some View {
        VStack(alignment: .leading, spacing: PlanStyle.capacitySpacing) {
            VStack(alignment: .leading, spacing: PlanStyle.capacitySpacing) {
                Text(capacity.label)
                    .font(PlanStyle.capacityFont)
                    .foregroundStyle(capacity.isOver ? AnyShapeStyle(PlanStyle.overColor) : AnyShapeStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
                Capsule()
                    .fill(PlanStyle.capacityTrack)
                    .frame(height: PlanStyle.capacityBarHeight)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule()
                                .fill(tint)
                                .frame(width: proxy.size.width * min(max(capacity.fraction, 0), 1))
                        }
                    }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Capacity")
            .accessibilityValue(note.map { "\(capacity.spokenLabel). \($0)" } ?? capacity.spokenLabel)
            if let note {
                noteLine(note)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlanStyle.capacityHorizontalPadding)
        .padding(.vertical, PlanStyle.capacityVerticalPadding)
        .background(.bar)
        .animation(PlanStyle.capacityAnimation(reduceMotion: reduceMotion), value: capacity)
    }

    /// The note, spoken with the capacity, and its button on the same line,
    /// or under it when both don't fit (large text, a narrow pane).
    @ViewBuilder
    private func noteLine(_ note: String) -> some View {
        let text = Text(note)
            .font(PlanStyle.capacityNoteFont)
            .foregroundStyle(PlanStyle.capacityNoteColor)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
        if let calendarEvents, let action = calendarEvents.access.action {
            let button = CalendarAccessButton(store: calendarEvents, action: action, title: action.inlineTitle)
                .font(PlanStyle.capacityActionFont)
                .buttonStyle(.borderless)
                #if os(iOS)
                // A 44 pt target that doesn't push the strip below down:
                // the hit area grows, the layout doesn't.
                .padding(.vertical, PlanStyle.capacityActionOutset)
                .contentShape(Rectangle())
                .padding(.vertical, -PlanStyle.capacityActionOutset)
                #endif
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: Spacing.s) {
                    text.fixedSize()
                    Spacer(minLength: 0)
                    button.fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    text
                    button
                }
            }
        } else {
            text
        }
    }
}

#Preview("Capacity") {
    let workday = WorkingHours.default.counted(within: .default)
    VStack(spacing: 24) {
        CapacityBar(capacity: DayCapacity(planned: [], counting: workday))
        CapacityBar(capacity: DayCapacity(planned: [.anytime(390)], counting: workday, busy: [10 * 60..<12 * 60]))
        CapacityBar(capacity: DayCapacity(planned: [.anytime(600)], counting: workday))
        CapacityBar(capacity: DayCapacity(planned: [.anytime(30)], counting: workday, from: 19 * 60))
        CapacityBar(
            capacity: DayCapacity(planned: [.anytime(600)], counting: workday),
            note: CalendarAccess.unavailable(.denied).capacityNote
        )
    }
}
