import SwiftUI

/// A bubble row's Add to … action, for the Timeline's front page to carry
/// out. Each request is new, so the same task asked twice still fires.
struct BacklogAdd: Equatable {
    let todoID: UUID
    let anytime: Bool
    let id = UUID()
}

/// Timeline's backlog: a glass bubble that grows out of the toolbar's
/// backlog button, about a third of the screen tall, over the all-day row and
/// the Anytime strip. Its rows drag onto the day; the bubble gets out of the
/// way as a drag begins (`TimelineTab`), so the strip and the whole grid are
/// there to drop on. VoiceOver and the Mac's menu add through the rows'
/// actions instead.
struct BacklogBubble: View {
    let sections: PlanningSections
    /// The shown day, for "Add to Tomorrow" and the header's hint.
    let dayName: String
    let onDragStart: (Todo) -> Void
    /// A row's Add to … (false) or Add to … (Anytime) (true).
    let onAdd: (Todo, Bool) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Backlog")
                    .font(TypeScale.heading)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.s)
                if !sections.isEmpty {
                    Text("Drag onto \(dayName)")
                        .font(TypeScale.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, Spacing.l)
            .padding(.top, Spacing.m)
            .padding(.bottom, Spacing.xs)
            PlanBacklogList(
                sections: sections, dayName: dayName, inDrawer: true,
                onDragStart: onDragStart,
                onAdd: { onAdd($0, false) }, onAddAnytime: { onAdd($0, true) }
            )
            .scrollContentBackground(.hidden)
        }
        .bubbleBackground()
    }
}

private extension View {
    @ViewBuilder
    func bubbleBackground() -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        #if os(iOS)
        glassEffect(.regular, in: shape)
        #else
        background(.regularMaterial, in: shape)
            .overlay { shape.strokeBorder(.separator) }
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        #endif
    }
}
