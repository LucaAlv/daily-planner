import SwiftUI

/// Asks how long a task with no estimate will take, once it's dropped on the
/// timeline. A preset answers at once, like Review's confirm; Custom needs Add,
/// and its stepper reports each value so the waiting ghost can follow.
struct EstimatePrompt: View {
    let title: String
    /// The custom value changed.
    var onChange: (Int) -> Void
    var onConfirm: (Int) -> Void
    var onCancel: () -> Void

    @State private var choice = EstimateChoice.none

    var body: some View {
        VStack(alignment: .leading, spacing: PlanStyle.promptSpacing) {
            VStack(alignment: .leading, spacing: PlanStyle.promptTitleSpacing) {
                Text("How long will this take?")
                    .font(TypeScale.heading)
                Text(title)
                    .font(TypeScale.subhead)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            EstimatePicker(choice: choice, onChange: handle)
            HStack {
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                if let minutes = choice.customMinutes {
                    Button("Add") { onConfirm(minutes) }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.accentFill)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        #if os(iOS)
        .presentationDetents([.height(PlanStyle.promptHeight), .medium])
        #else
        .frame(width: PlanStyle.promptWidth)
        #endif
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

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        EstimatePrompt(title: "Renew passport", onChange: { _ in }, onConfirm: { _ in }, onCancel: {})
    }
}
