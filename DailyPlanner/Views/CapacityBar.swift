import SwiftUI

/// "6h 30m planned · 9h free" over a thin bar filled to the planned share. Past
/// the free time the fill and label turn amber and VoiceOver also reads the
/// overrun. One accessibility element.
///
/// `note`, when set, goes on its own line below the bar and after the spoken
/// value: "Calendar events not counted", never amber, even over capacity.
struct CapacityBar: View {
    let capacity: DayCapacity
    var note: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint: Color { capacity.isOver ? PlanStyle.overColor : PlanStyle.capacityFill }

    var body: some View {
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
            if let note {
                Text(note)
                    .font(PlanStyle.capacityNoteFont)
                    .foregroundStyle(PlanStyle.capacityNoteColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlanStyle.capacityHorizontalPadding)
        .padding(.vertical, PlanStyle.capacityVerticalPadding)
        .background(.bar)
        .animation(PlanStyle.capacityAnimation(reduceMotion: reduceMotion), value: capacity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Capacity")
        .accessibilityValue(note.map { "\(capacity.spokenLabel). \($0)" } ?? capacity.spokenLabel)
    }
}

#Preview("Capacity") {
    VStack(spacing: 24) {
        CapacityBar(capacity: DayCapacity(planned: [], hours: .default))
        CapacityBar(capacity: DayCapacity(planned: [390], hours: .default, busy: [9 * 60..<18 * 60]))
        CapacityBar(capacity: DayCapacity(planned: [600], hours: TimelineHours(start: 9, end: 17)))
        CapacityBar(
            capacity: DayCapacity(planned: [600], hours: TimelineHours(start: 9, end: 17)),
            note: CalendarAccess.unavailable(.denied).capacityNote
        )
    }
}
