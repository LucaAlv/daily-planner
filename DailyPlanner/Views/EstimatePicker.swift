import SwiftUI

/// The estimate chips: 15m · 30m · 1h · 2h · Custom, and a Stepper while
/// Custom is on. Reports every change through `onChange` and never sets
/// `choice` itself, so callers act on user actions only: quick entry refocuses
/// its field, task detail saves the estimate.
struct EstimatePicker: View {
    var choice: EstimateChoice
    var onChange: (EstimateChoice) -> Void

    @ScaledMetric private var stepperValueWidth = BacklogStyle.stepperValueWidth
    /// Drives the haptic, so it fires on chip taps but not on Stepper steps
    /// or when a capture clears the choice.
    @State private var chipTaps = 0

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: BacklogStyle.chipSpacing) {
                    ForEach(Estimate.presets, id: \.self) { preset in
                        chip(
                            Estimate.short(minutes: preset),
                            accessibilityLabel: "Estimate \(Estimate.spoken(minutes: preset))",
                            isSelected: choice == .preset(preset)
                        ) {
                            chipTaps += 1
                            onChange(choice.tapping(preset: preset))
                        }
                        .id(preset)
                    }
                    chip("Custom", accessibilityLabel: "Custom", isSelected: choice.customMinutes != nil) {
                        chipTaps += 1
                        onChange(choice.tappingCustom())
                    }
                    .id("custom")
                    if let minutes = choice.customMinutes {
                        stepper(minutes: minutes)
                            .id("stepper")
                    }
                }
            }
            // Inserting the Stepper grows the content after the Custom action
            // has run, and a `scrollTo` from there loses to the keyboard
            // rising, so let the scroll view keep its trailing end in view.
            .defaultScrollAnchor(.trailing, for: .sizeChanges)
            .scrollIndicators(.hidden)
            // A chip cut off by a narrow width (Plan's backlog pane, large
            // text) fades, so the row reads as one that scrolls.
            .scrollEdgeFade(.horizontal, length: Spacing.xl)
            .scrollDismissesKeyboard(.never)
            // Watches `choice` rather than scrolling from the taps, so a change
            // made elsewhere (quick entry's Tab) scrolls too.
            .onChange(of: choice) { _, new in scroll(to: new, proxy: proxy) }
        }
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: chipTaps)
        #endif
    }

    private func chip(
        _ title: String, accessibilityLabel: String, isSelected: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(title, action: action)
            .buttonStyle(EstimateChipStyle(isSelected: isSelected))
            .accessibilityLabel(accessibilityLabel)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func stepper(minutes: Int) -> some View {
        let value = Binding(
            get: { choice.customMinutes ?? Estimate.customDefault },
            set: { onChange(choice.settingCustom($0)) }
        )
        return Stepper(value: value, in: Estimate.range, step: TimeGrid.step) {
            Text(Estimate.short(minutes: minutes))
                .font(TypeScale.duration)
                .frame(minWidth: stepperValueWidth, alignment: .trailing)
                .contentTransition(.numericText())
        }
        .accessibilityLabel("Custom estimate")
        .accessibilityValue(Estimate.spoken(minutes: minutes))
    }

    /// Scrolls the active control into view, which at large text sizes may
    /// be off screen.
    private func scroll(to new: EstimateChoice, proxy: ScrollViewProxy) {
        switch new {
        case .none:
            break
        case .preset(let preset):
            withAnimation { proxy.scrollTo(preset) }
        case .custom:
            // Keeps the Stepper in view as it steps; when Custom turns on it
            // doesn't exist yet, and `defaultScrollAnchor` covers that.
            withAnimation { proxy.scrollTo("stepper", anchor: .trailing) }
        }
    }
}
