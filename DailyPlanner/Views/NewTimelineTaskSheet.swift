import SwiftUI

/// A task a hold on empty timeline space is making: where it goes, a title
/// field with the keyboard up and, for a hold let go in place, the estimate
/// chips, which stretch the ghost behind the sheet as they change. A range
/// a drag sized has its length already, so it asks only for the title. A
/// slot that has started on today adds a Done toggle, which saves it as
/// work already done. Add (or return) saves the task with its block; Cancel
/// makes nothing.
///
/// Log Work Done, VoiceOver's and Switch Control's way to log a range
/// without a drag, opens it in log mode (`log`): Time and Length steppers
/// set the range in place of the chips, there's no toggle (it's done), and
/// Log saves it as a drag's log does.
struct NewTimelineTaskSheet: View {
    /// Log mode's range, which ends by now, and what else is on the day, for
    /// saying when the range overlaps it.
    struct Log {
        let range: Binding<HoldCreate.LogRange>
        /// The day's timed blocks and busy events.
        let onDay: [(title: String, span: Range<Int>)]
    }

    /// "Today", "Tomorrow" or the weekday, before the times.
    let dayName: String
    let start: Int
    /// Where the day ends (`TimelineHours.endMinute`), which the block stops at.
    let dayEnd: Int
    /// The block's length, which the chips change.
    @Binding var minutes: Int
    /// Shows the estimate chips; off for a range a drag sized.
    let picksLength: Bool
    /// Saves the task as done; nil hides the toggle (`Todo.logDefault`).
    let done: Binding<Bool>?
    /// Log mode; nil for a hold or a drag.
    var log: Log? = nil
    /// Saves; true when the sheet is done (saved, or refused for good), false
    /// when the save failed, and the sheet stays for a retry.
    let onAdd: (String) -> Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var title = ""
    @State private var choice = EstimateChoice(minutes: HoldCreate.defaultMinutes)
    @State private var failed = false
    @FocusState private var titleFocused: Bool
    #if os(iOS)
    /// The content's height and the bar above it, measured, so the sheet's
    /// one detent is as tall as what it shows: with or without the chips and
    /// the toggle, and at any text size.
    @State private var contentHeight: CGFloat = 0
    @State private var barHeight: CGFloat = 0
    #endif

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The block's length, kept before the day's end.
    private var fittedMinutes: Int {
        max(1, min(minutes, dayEnd - start))
    }

    private var when: String {
        let end = BlockLength.end(start: start, minutes: fittedMinutes)
        return "\(dayName), \(TimelineHours.label(forMinute: start)) – \(TimelineHours.label(forMinute: end))"
    }

    var body: some View {
        NavigationStack {
            fitted
                #if os(iOS)
                // The bar only: the keyboard's inset would grow the detent
                // by its own height.
                .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { barHeight = $0 }
                #endif
                .navigationTitle(log == nil ? "New Task" : "Log Work Done")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", role: .cancel) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(log == nil ? "Add" : "Log", action: add)
                            .disabled(trimmedTitle.isEmpty)
                    }
                }
        }
        #if os(iOS)
        .presentationDetents([.height(fittedHeight)])
        #else
        .frame(minWidth: 360)
        #endif
        .onAppear { titleFocused = true }
    }

    /// The content as tall as it is, up to the room there is: on iOS in a
    /// scroll view, so at large text sizes what doesn't fit scrolls (as
    /// `EstimatePrompt` does). Not on the Mac, where a scroll view keeps the
    /// sheet at its first size.
    @ViewBuilder private var fitted: some View {
        #if os(iOS)
        ScrollView(.vertical) {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        #else
        content
            .frame(maxHeight: .infinity, alignment: .top)
        #endif
    }

    #if os(iOS)
    /// The measured content under the bar, with the sheet's bottom margin;
    /// the prompt's height until it's measured.
    private var fittedHeight: CGFloat {
        guard contentHeight > 0 else { return PlanStyle.promptHeight }
        return (contentHeight + barHeight + Spacing.xl).rounded(.up)
    }
    #endif

    private var content: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(when)
                    .font(TypeScale.subhead)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    // The Time stepper reads it in log mode.
                    .accessibilityHidden(log != nil)
                if let done {
                    Toggle("Done", isOn: done)
                        .font(TypeScale.body)
                        .toggleStyle(.switch)
                        .accessibilityHint("Saves it as work already done")
                }
            }
            TextField("Title", text: $title)
                .font(TypeScale.body)
                .focused($titleFocused)
                .submitLabel(.done)
                .onSubmit(add)
                .padding(.vertical, Spacing.s)
                .padding(.horizontal, Spacing.m)
                .background(.fill.tertiary, in: .rect(cornerRadius: Radius.panel))
            if let log {
                logSteppers(log)
            }
            if picksLength {
                EstimatePicker(choice: choice) { new in
                    // A block always has a length: a chip tapped off goes
                    // back to the default rather than to no estimate.
                    choice = new == .none ? EstimateChoice(minutes: HoldCreate.defaultMinutes) : new
                    minutes = choice.minutes ?? HoldCreate.defaultMinutes
                }
            }
            if failed {
                Text("Couldn't save the task. Try again.")
                    .font(TypeScale.footnote)
                    .foregroundStyle(Palette.error)
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.s)
        #if os(macOS)
        .padding(.bottom, Spacing.l)
        #endif
    }

    /// Time moves the range and keeps its length; Length moves its end.
    /// Each stops at its bound, where that way is disabled.
    private func logSteppers(_ log: Log) -> some View {
        let range = log.range.wrappedValue
        func change(_ new: HoldCreate.LogRange) -> (() -> Void)? {
            new == range ? nil : { log.range.wrappedValue = new }
        }
        let hour = HoldCreate.LogRange.hourSteps
        return VStack(alignment: .leading, spacing: Spacing.s) {
            Stepper(onIncrement: change(range.moved(by: 1)), onDecrement: change(range.moved(by: -1))) {
                // The times are the line above, which follows the steps.
                Text("Time")
                    .font(TypeScale.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityLabel("Time")
            .accessibilityValue(range.spokenTime(overlapping: log.onDay))
            .accessibilityActions {
                if let earlier = change(range.moved(by: -hour)) { Button("1 Hour Earlier", action: earlier) }
                if let later = change(range.moved(by: hour)) { Button("1 Hour Later", action: later) }
            }
            Stepper(onIncrement: change(range.resized(by: 1)), onDecrement: change(range.resized(by: -1))) {
                // Stacked at accessibility sizes, where "Length" beside its
                // value would break mid-word.
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.half))
                    : AnyLayout(HStackLayout(spacing: Spacing.s))
                layout {
                    Text("Length")
                        .font(TypeScale.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(Estimate.short(minutes: range.minutes))
                        .font(TypeScale.duration)
                        .contentTransition(.numericText())
                }
            }
            .accessibilityLabel("Length")
            .accessibilityValue(Estimate.spoken(minutes: range.minutes))
        }
    }

    private func add() {
        guard !trimmedTitle.isEmpty else { return }
        if onAdd(trimmedTitle) {
            dismiss()
        } else {
            failed = true
        }
    }
}

#if DEBUG
/// Log Work Done at 9:58, on 9:30–10:00 over a block logged by drag.
private struct LogPreview: View {
    var size: DynamicTypeSize = .large
    @State private var range = HoldCreate.LogRange(start: 570, minutes: 30, bounds: 360..<600)

    var body: some View {
        Color.clear.sheet(isPresented: .constant(true)) {
            NewTimelineTaskSheet(
                dayName: "Today", start: range.start, dayEnd: TimelineHours.latestMinute,
                minutes: Binding(get: { range.minutes }, set: { range.minutes = $0 }),
                picksLength: false, done: nil,
                log: .init(range: $range, onDay: [("Cleaned my room", 570..<600)]),
                onAdd: { _ in true }
            )
            // On the sheet: a size set outside doesn't reach into it.
            .dynamicTypeSize(size)
        }
    }
}

#Preview("Log work done") {
    LogPreview()
}

#Preview("Log work done, accessibility5") {
    LogPreview(size: .accessibility5)
}
#endif
