import SwiftUI

/// A task a hold on empty timeline space is making: where it goes, a title
/// field with the keyboard up and, for a hold let go in place, the estimate
/// chips, which stretch the ghost behind the sheet as they change. A range
/// a drag sized has its length already, so it asks only for the title. A
/// slot that has started on today adds a Done toggle, which saves it as
/// work already done. Add (or return) saves the task with its block; Cancel
/// makes nothing.
struct NewTimelineTaskSheet: View {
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
    /// Saves; true when the sheet is done (saved, or refused for good), false
    /// when the save failed, and the sheet stays for a retry.
    let onAdd: (String) -> Bool

    @Environment(\.dismiss) private var dismiss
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
                .navigationTitle("New Task")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", role: .cancel) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add", action: add)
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

    private func add() {
        guard !trimmedTitle.isEmpty else { return }
        if onAdd(trimmedTitle) {
            dismiss()
        } else {
            failed = true
        }
    }
}
