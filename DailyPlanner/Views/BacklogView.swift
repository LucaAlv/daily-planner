import os
import SwiftData
import SwiftUI

struct BacklogView: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Backlog")

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(Todo.openDescriptor) private var openTodos: [Todo]

    @State private var draft = ""
    /// The estimate the next captured todo gets.
    @State private var choice = EstimateChoice.none
    /// The todo just captured; scrolled to once `@Query` has rendered its row.
    @State private var scrollTarget: UUID?

    var body: some View {
        let backlog = Todo.backlog(from: openTodos, today: clock.today)
        ScrollViewReader { proxy in
            // A real container (not Group), so the inset below is attached once
            // around the if/else rather than to each branch.
            ZStack {
                if backlog.isEmpty {
                    ContentUnavailableView(
                        "Backlog Empty", systemImage: "tray",
                        description: Text("Type a task below and press return.")
                    )
                } else {
                    List(backlog, id: \.id) { BacklogRow(todo: $0) }
                }
            }
            // Outside the if/else, so the field keeps focus when the first
            // capture turns the empty state into the list.
            .safeAreaInset(edge: .bottom) {
                QuickEntryField(text: $draft, choice: $choice, onReturn: submitDraft)
            }
            .onChange(of: backlog.last?.id) { _, id in
                guard let id, id == scrollTarget else { return }
                withAnimation { proxy.scrollTo(id, anchor: .bottom) }
                scrollTarget = nil
            }
        }
        .navigationTitle("Backlog")
    }

    /// Captures the draft. Returns true to keep the field focused for the next
    /// task, false to end editing.
    private func submitDraft() -> Bool {
        do {
            guard let todo = try Todo.capture(
                title: draft, estimateMinutes: choice.minutes, in: modelContext
            ) else {
                // Return on a blank field is the way out of brain-dump mode. The
                // estimate goes too, so it can't land on some later, unrelated task.
                draft = ""
                clearChoice()
                return false
            }
            draft = ""
            // Per task: a kept selection would stamp it on every task that follows.
            clearChoice()
            scrollTarget = todo.id
        } catch {
            // Keep the draft and the estimate so nothing typed is lost.
            Self.logger.error("Saving captured todo failed: \(error.localizedDescription)")
        }
        return true
    }

    /// Doesn't touch focus: only picker actions do (see `QuickEntryField`).
    private func clearChoice() {
        withAnimation(BacklogStyle.choiceAnimation(reduceMotion: reduceMotion)) { choice = .none }
    }
}

/// A backlog todo: its title, and its estimate or a marker on the trailing edge.
private struct BacklogRow: View {
    let todo: Todo

    @ScaledMetric private var trailingMinWidth = BacklogStyle.trailingMinWidth

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: BacklogStyle.rowSpacing) {
            Text(todo.title)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
                .fixedSize()
                .frame(minWidth: trailingMinWidth, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder private var trailing: some View {
        if let minutes = todo.estimateMinutes {
            Text(Estimate.short(minutes: minutes))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        } else {
            Image(systemName: "circle.dashed")
                .font(BacklogStyle.markerFont)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }

    private var accessibilityLabel: String {
        let estimate = todo.estimateMinutes.map { Estimate.spoken(minutes: $0) } ?? "no estimate"
        return "\(todo.title), \(estimate)"
    }
}

/// Always-visible quick entry, pinned below the backlog: the estimate chips
/// above the field.
private struct QuickEntryField: View {
    @Binding var text: String
    @Binding var choice: EstimateChoice
    /// Called on return; true keeps the field focused, false ends editing.
    var onReturn: () -> Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: BacklogStyle.entrySpacing) {
            EstimatePicker(choice: choice, onChange: handlePicker)
            field
        }
        .padding()
        .background(.bar)
    }

    /// Every picker action lands here, and it's the only place that focuses
    /// the field: picking an estimate means a title comes next. Capture and
    /// blank return change `choice` too but must leave focus alone, so
    /// nothing watches `choice` for this.
    private func handlePicker(_ new: EstimateChoice) {
        withAnimation(BacklogStyle.choiceAnimation(reduceMotion: reduceMotion)) { choice = new }
        requestFocus()
    }

    #if os(iOS)
    @State private var focusRequest = 0

    private var field: some View {
        KeyboardKeepingTextField(
            placeholder: "New task", text: $text, focusRequest: focusRequest, onReturn: onReturn
        )
    }

    private func requestFocus() {
        focusRequest += 1
    }
    #else
    @FocusState private var isFocused: Bool
    @State private var selection: TextSelection?

    private var field: some View {
        TextField("New task", text: $text, selection: $selection)
            .focused($isFocused)
            .submitLabel(.done)
            .onSubmit { isFocused = onReturn() }
            .textFieldStyle(.roundedBorder)
    }

    /// A click on a chip leaves focus in the field, so this only acts when the
    /// field wasn't focused (Full Keyboard Access, or clicked elsewhere first).
    private func requestFocus() {
        guard !isFocused else { return }
        isFocused = true
        // Gaining focus selects the whole draft, so put the caret at its end a
        // turn later; otherwise the next keystroke would replace the draft.
        DispatchQueue.main.async {
            selection = TextSelection(insertionPoint: text.endIndex)
        }
    }
    #endif
}

/// The estimate chips: 15m · 30m · 1h · 2h · Custom, and a Stepper while
/// Custom is on. Reports every change through `onChange` and never sets
/// `choice` itself, so the field can refocus on user actions only.
private struct EstimatePicker: View {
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
                            change(to: choice.tapping(preset: preset), proxy: proxy)
                        }
                        .id(preset)
                    }
                    chip("Custom", accessibilityLabel: "Custom", isSelected: choice.customMinutes != nil) {
                        chipTaps += 1
                        change(to: choice.tappingCustom(), proxy: proxy)
                    }
                    .id("custom")
                    if let minutes = choice.customMinutes {
                        stepper(minutes: minutes, proxy: proxy)
                            .id("stepper")
                    }
                }
            }
            // Inserting the Stepper grows the content after the Custom action
            // has run, and a `scrollTo` from there loses to the keyboard
            // rising, so let the scroll view keep its trailing end in view.
            .defaultScrollAnchor(.trailing, for: .sizeChanges)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.never)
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

    private func stepper(minutes: Int, proxy: ScrollViewProxy) -> some View {
        let value = Binding(
            get: { choice.customMinutes ?? Estimate.customDefault },
            set: { change(to: choice.settingCustom($0), proxy: proxy) }
        )
        return Stepper(value: value, in: Estimate.range, step: Estimate.step) {
            Text(Estimate.short(minutes: minutes))
                .monospacedDigit()
                .frame(minWidth: stepperValueWidth, alignment: .trailing)
                .contentTransition(.numericText())
        }
        .accessibilityLabel("Custom estimate")
        .accessibilityValue(Estimate.spoken(minutes: minutes))
    }

    /// Reports the change and scrolls the active control into view, which at
    /// large text sizes may be off screen.
    private func change(to new: EstimateChoice, proxy: ScrollViewProxy) {
        onChange(new)
        switch new {
        case .none:
            break
        case .preset(let preset):
            withAnimation { proxy.scrollTo(preset) }
        case .custom:
            // Keeps the Stepper in view as it steps; on the Custom tap it
            // doesn't exist yet, and `defaultScrollAnchor` covers that.
            scrollToStepper(proxy)
        }
    }

    private func scrollToStepper(_ proxy: ScrollViewProxy) {
        withAnimation { proxy.scrollTo("stepper", anchor: .trailing) }
    }
}

#if os(iOS)
/// A `UITextField`, because returning false from `textFieldShouldReturn` keeps
/// the keyboard up. SwiftUI's field ends editing on return, and re-focusing it
/// makes the keyboard drop and come back on every task.
private struct KeyboardKeepingTextField: UIViewRepresentable {
    var placeholder: String
    @Binding var text: String
    /// Each new value focuses the field and raises the keyboard.
    var focusRequest: Int
    /// Called on return; false ends editing and dismisses the keyboard.
    var onReturn: () -> Bool

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.borderStyle = .roundedRect
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.returnKeyType = .done
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.textChanged), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        field.placeholder = placeholder
        if field.text != text { field.text = text }
        if focusRequest != context.coordinator.lastFocusRequest {
            context.coordinator.lastFocusRequest = focusRequest
            // Deferred: becoming first responder during a SwiftUI update is unreliable.
            DispatchQueue.main.async { field.becomeFirstResponder() }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView field: UITextField, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        return CGSize(width: width, height: field.intrinsicContentSize.height)
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: KeyboardKeepingTextField
        /// Starts at the initial request, so the field doesn't take focus on appear.
        var lastFocusRequest: Int

        init(parent: KeyboardKeepingTextField) {
            self.parent = parent
            lastFocusRequest = parent.focusRequest
        }

        @objc func textChanged(_ field: UITextField) {
            parent.text = field.text ?? ""
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            // Return can commit an autocorrection without an editing-changed
            // event, so capture what the field shows, not the last synced text.
            parent.text = field.text ?? ""
            if !parent.onReturn() { field.resignFirstResponder() }
            // Cleared after a capture, unchanged if the save failed. Set here
            // rather than waiting for `updateUIView`, so the next keystroke
            // can't land in the old text.
            field.text = parent.text
            return false
        }
    }
}
#endif

// MARK: - Previews

private struct BacklogPreview: View {
    let container: ModelContainer

    init(_ todos: [(title: String, estimate: Int?)]) {
        container = try! ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        for (index, todo) in todos.enumerated() {
            container.mainContext.insert(
                Todo(title: todo.title, estimateMinutes: todo.estimate, backlogSortIndex: Double(index))
            )
        }
    }

    var body: some View {
        NavigationStack { BacklogView() }
            .environment(DayClock())
            .modelContainer(container)
    }
}

#Preview("Empty") {
    BacklogPreview([])
}

#Preview("Tasks") {
    BacklogPreview([
        ("Call the bank", 30), ("Renew passport", nil), ("Fix the bike light", 90),
        ("Read chapter 4", nil), ("Sort out the insurance paperwork for the flat before the deadline", 750),
    ])
}
