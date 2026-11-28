import SwiftUI

/// Asks how long a task with no estimate will take, once it's dropped on the
/// timeline: as a sheet, or as a popover at the drop slot on the Mac and a
/// regular-width iPad (plan-tomorrow D14). A preset answers at once, like
/// Review's confirm; Custom needs Add, and its stepper reports each value so
/// the waiting ghost can follow.
struct EstimatePrompt: View {
    /// How the prompt is shown, which the caller decides from the drop.
    enum Presentation {
        /// With Cancel, as wide as the sheet; detents on iOS.
        case sheet
        /// Without Cancel: a click or tap outside, Esc and VoiceOver's dismiss
        /// already cancel. The footer shows only for Custom's Add.
        case popover
    }

    let title: String
    var presentation = Presentation.sheet
    /// The custom value changed.
    var onChange: (Int) -> Void
    var onConfirm: (Int) -> Void
    var onCancel: () -> Void

    @State private var choice = EstimateChoice.none

    var body: some View {
        switch presentation {
        case .sheet:
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                #if os(iOS)
                .presentationDetents([.height(PlanStyle.promptHeight), .medium])
                #else
                .frame(width: PlanStyle.promptWidth)
                #endif
        case .popover:
            popoverContent
                #if os(iOS)
                // An iPad that goes compact mid-prompt: a swipe down cancels.
                .presentationCompactAdaptation(.sheet)
                .presentationDetents([.height(PlanStyle.promptHeight), .medium])
                #endif
        }
    }

    /// The Mac's popover grows with its content as Custom adds the footer, so
    /// it draws it plain; a scroll view there would keep the first size and
    /// hide Add. On iPad it scrolls only when the content doesn't fit: at
    /// large text sizes, where a popover has no detents to grow into.
    @ViewBuilder
    private var popoverContent: some View {
        #if os(macOS)
        content
            .frame(width: PlanStyle.promptWidth)
        #else
        ViewThatFits(in: .vertical) {
            content
            ScrollView(.vertical) { content }
        }
        // The popover's width, as an ideal: adapted to a sheet in a compact
        // window, it takes the window's width instead of overflowing it.
        .frame(idealWidth: PlanStyle.promptWidth, maxWidth: .infinity, alignment: .leading)
        #endif
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: PlanStyle.promptSpacing) {
            VStack(alignment: .leading, spacing: PlanStyle.promptTitleSpacing) {
                Text("How long will this take?")
                    .font(TypeScale.heading)
                    .accessibilityAddTraits(.isHeader)
                Text(title)
                    .font(TypeScale.subhead)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            EstimatePicker(choice: choice, onChange: handle)
            if presentation == .sheet || choice.customMinutes != nil {
                HStack {
                    if presentation == .sheet {
                        Button("Cancel", role: .cancel, action: onCancel)
                            .keyboardShortcut(.cancelAction)
                    }
                    Spacer()
                    if let minutes = choice.customMinutes {
                        Button("Add") { onConfirm(minutes) }
                            .buttonStyle(.borderedProminent)
                            .tint(Palette.accentFill)
                            .keyboardShortcut(.defaultAction)
                    }
                }
            }
        }
        .padding(Spacing.l)
    }

    private func handle(_ new: EstimateChoice) {
        choice = new
        switch new {
        case .preset(let minutes): onConfirm(minutes)
        case .custom(let minutes): onChange(minutes)
        case .none: break
        }
    }
}

#Preview("Sheet") {
    Color.clear.sheet(isPresented: .constant(true)) {
        EstimatePrompt(title: "Renew passport", onChange: { _ in }, onConfirm: { _ in }, onCancel: {})
    }
}

#if DEBUG
/// A popover from a stand-in slot, as on the grid.
private struct PopoverPreview: View {
    var title = "Renew passport"
    @State private var isPresented = true

    var body: some View {
        Button("Drop slot") { isPresented = true }
            .popover(isPresented: $isPresented, arrowEdge: PlanStyle.gridPromptArrowEdge) {
                EstimatePrompt(
                    title: title, presentation: .popover,
                    onChange: { _ in }, onConfirm: { _ in }, onCancel: {}
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 80)
    }
}

#Preview("Popover") {
    PopoverPreview()
}

/// Tap Custom: the footer with Add appears, and the Stepper stays in view.
#Preview("Popover, long title") {
    PopoverPreview(title: "Book a long train journey somewhere with a very long title indeed")
}

#Preview("Popover, AX5") {
    PopoverPreview()
        .dynamicTypeSize(.accessibility5)
}
#endif
