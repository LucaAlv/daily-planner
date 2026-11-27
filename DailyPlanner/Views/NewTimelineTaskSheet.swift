import SwiftUI

/// A task a hold on empty timeline space is making: where it goes, a title
/// field with the keyboard up, and the estimate chips, which stretch the
/// ghost behind the sheet as they change. Add (or return) saves the task with
/// its block; Cancel makes nothing.
struct NewTimelineTaskSheet: View {
    /// "Today", "Tomorrow" or the weekday, before the times.
    let dayName: String
    let start: Int
    /// Where the day ends (`TimelineHours.endMinute`), which the block stops at.
    let dayEnd: Int
    @Binding var minutes: Int
    /// Saves; true when the sheet is done (saved, or refused for good), false
    /// when the save failed, and the sheet stays for a retry.
    let onAdd: (String) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var choice = EstimateChoice(minutes: HoldCreate.defaultMinutes)
    @State private var failed = false
    @FocusState private var titleFocused: Bool

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The block's length, kept before the day's end.
    private var fittedMinutes: Int { max(1, min(minutes, dayEnd - start)) }

    private var when: String {
        let end = BlockLength.end(start: start, minutes: fittedMinutes)
        return "\(dayName), \(TimelineHours.label(forMinute: start)) – \(TimelineHours.label(forMinute: end))"
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text(when)
                    .font(TypeScale.subhead)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                TextField("Title", text: $title)
                    .font(TypeScale.body)
                    .focused($titleFocused)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .padding(.vertical, Spacing.s)
                    .padding(.horizontal, Spacing.m)
                    .background(.fill.tertiary, in: .rect(cornerRadius: Radius.panel))
                EstimatePicker(choice: choice) { new in
                    // A block always has a length: a chip tapped off goes
                    // back to the default rather than to no estimate.
                    choice = new == .none ? EstimateChoice(minutes: HoldCreate.defaultMinutes) : new
                    minutes = choice.minutes ?? HoldCreate.defaultMinutes
                }
                if failed {
                    Text("Couldn't save the task. Try again.")
                        .font(TypeScale.footnote)
                        .foregroundStyle(Palette.error)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.top, Spacing.s)
            .frame(maxHeight: .infinity, alignment: .top)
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
        .presentationDetents([.height(220)])
        #else
        .frame(minWidth: 360, minHeight: 200)
        #endif
        .onAppear { titleFocused = true }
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
