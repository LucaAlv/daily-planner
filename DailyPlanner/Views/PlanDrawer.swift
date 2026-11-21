#if os(iOS)
import SwiftUI

/// The heights `PlanDrawer` rests at.
enum PlanDrawerDetent: CaseIterable {
    case peek, medium, large
}

/// The iPhone's backlog: a rounded panel floating over the bottom of the
/// timeline pane, clear of the screen's edges and the tab bar, rather than a
/// sheet, which would cover the tab bar. The timeline scrolls on under it.
/// Only the header drags it, so the list inside scrolls and lifts its rows
/// undisturbed.
///
/// `content` stays in the hierarchy at `peek`, clipped by the panel: removing
/// it would destroy a row's drag, which collapses the drawer as it begins.
struct PlanDrawer<Content: View>: View {
    typealias Detent = PlanDrawerDetent

    @Binding var detent: Detent
    let taskCount: Int
    /// The height of the pane the drawer sits over.
    let paneHeight: CGFloat
    let peekHeight: CGFloat
    /// The user moved the drawer, by dragging or tapping its header.
    var onUserMove: () -> Void
    @ViewBuilder var content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var translation: CGFloat = 0
    /// Resets on a cancelled drag too, which `onEnded` doesn't report.
    @GestureState private var isDragging = false

    private func height(of detent: Detent) -> CGFloat {
        switch detent {
        case .peek: peekHeight
        case .medium: max(peekHeight, paneHeight * PlanStyle.drawerMediumFraction)
        case .large: max(peekHeight, paneHeight * PlanStyle.drawerLargeFraction)
        }
    }

    /// Just "Backlog" when it's empty: the drawer rests at peek then, and
    /// opening it shows where tasks come from.
    private var title: String {
        taskCount == 0 ? "Backlog" : "Backlog · \(taskCount) \(taskCount == 1 ? "task" : "tasks")"
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PlanStyle.drawerCornerRadius, style: .continuous)
        VStack(spacing: 0) {
            header
            content
                .scrollContentBackground(.hidden)
        }
        .frame(height: min(max(height(of: detent) - translation, peekHeight), height(of: .large)), alignment: .top)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial, in: shape)
        .clipShape(shape)
        .shadow(color: PlanStyle.drawerShadow, radius: PlanStyle.drawerShadowRadius, y: PlanStyle.drawerShadowY)
        .onChange(of: isDragging) { _, dragging in
            if !dragging, translation != 0 { withAnimation(animation) { translation = 0 } }
        }
    }

    private var animation: Animation {
        PlanStyle.drawerAnimation(reduceMotion: reduceMotion)
    }

    private var header: some View {
        VStack(spacing: PlanStyle.drawerHeaderSpacing) {
            Capsule()
                .fill(.secondary)
                .frame(width: TimelineStyle.grabberSize.width, height: TimelineStyle.grabberSize.height)
            Text(title)
                .font(TypeScale.heading)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: peekHeight)
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .gesture(
            // Global: the header rides the drawer's top edge, so in its own
            // space the finger never seems to move and the height fights it.
            DragGesture(coordinateSpace: .global)
                .updating($isDragging) { _, dragging, _ in dragging = true }
                .onChanged { translation = $0.translation.height }
                .onEnded(settle)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(detent == .peek ? "Collapsed" : "Expanded")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, toggle)
    }

    private func toggle() {
        onUserMove()
        withAnimation(animation) { detent = detent == .peek ? .medium : .peek }
    }

    private func settle(_ value: DragGesture.Value) {
        let resting = DrawerSnap.resting(
            current: height(of: detent), predictedEndTranslation: value.predictedEndTranslation.height,
            heights: Detent.allCases.map(height(of:))
        )
        onUserMove()
        withAnimation(animation) {
            detent = Detent.allCases.first { height(of: $0) == resting } ?? detent
            translation = 0
        }
    }
}
#endif
