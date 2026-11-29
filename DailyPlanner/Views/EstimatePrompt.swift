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
    #if os(iOS)
    /// The content's height and the safe area around it, measured, so the
    /// sheet's detent and the iPad's popover are as tall as what they show.
    @State private var contentHeight: CGFloat = 0
    @State private var chromeHeight: CGFloat = 0
    #endif

    var body: some View {
        switch presentation {
        case .sheet:
            #if os(iOS)
            fitted(content.frame(maxWidth: .infinity, alignment: .leading))
            #else
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(width: PlanStyle.promptWidth)
            #endif
        case .popover:
            #if os(macOS)
            // The Mac's popover grows with its content as Custom adds the
            // footer, so it draws it plain; a scroll view there would keep
            // the first size and hide Add.
            content
                .frame(width: PlanStyle.promptWidth)
            #else
            fitted(content)
                // The popover's size on iPad, as an ideal: adapted to a sheet
                // in a compact window, it takes the window's width instead
                // of overflowing it.
                .frame(
                    idealWidth: PlanStyle.promptWidth, maxWidth: .infinity,
                    idealHeight: fittedHeight ?? PlanStyle.promptHeight, alignment: .leading
                )
                // No Cancel to hold Esc, and an iPad popover may not take it.
                .background { CancelShortcut(action: onCancel) }
                // An iPad that goes compact mid-prompt: a swipe down cancels.
                .presentationCompactAdaptation(.sheet)
            #endif
        }
    }

    #if os(iOS)
    /// Nil until the content has been measured.
    private var fittedHeight: CGFloat? {
        contentHeight > 0 ? (contentHeight + chromeHeight).rounded(.up) : nil
    }

    /// The content in a scroll view as tall as it is, up to the room there
    /// is: at large text sizes the question, title and chips all show above
    /// the fold, and what doesn't fit scrolls. One copy of the content, so
    /// Custom adding the footer never rebuilds the picker, which would
    /// scroll its chips back and hide the Stepper.
    private func fitted(_ content: some View) -> some View {
        ScrollView(.vertical) {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: {
            chromeHeight = $0
        }
        .presentationDetents([.height(fittedHeight ?? PlanStyle.promptHeight)])
    }
    #endif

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
