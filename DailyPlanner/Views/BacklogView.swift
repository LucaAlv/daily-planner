import os
import SwiftData
import SwiftUI

struct BacklogView: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Backlog")

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Query(Todo.openDescriptor) private var openTodos: [Todo]

    @State private var draft = ""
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
                    List(backlog, id: \.id) { Text($0.title) }
                }
            }
            // Outside the if/else, so the field keeps focus when the first
            // capture turns the empty state into the list.
            .safeAreaInset(edge: .bottom) {
                QuickEntryField(text: $draft, onReturn: submitDraft)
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
            guard let todo = try Todo.capture(title: draft, in: modelContext) else {
                // Return on a blank field is the way out of brain-dump mode.
                draft = ""
                return false
            }
            draft = ""
            scrollTarget = todo.id
        } catch {
            // Keep the draft so nothing typed is lost.
            Self.logger.error("Saving captured todo failed: \(error.localizedDescription)")
        }
        return true
    }
}

/// Always-visible quick entry, pinned below the backlog. Its own view so the
/// duration buttons can sit next to it later.
private struct QuickEntryField: View {
    @Binding var text: String
    /// Called on return; true keeps the field focused, false ends editing.
    var onReturn: () -> Bool

    var body: some View {
        field
            .padding()
            .background(.bar)
    }

    #if os(iOS)
    private var field: some View {
        KeyboardKeepingTextField(placeholder: "New task", text: $text, onReturn: onReturn)
    }
    #else
    @FocusState private var isFocused: Bool

    private var field: some View {
        TextField("New task", text: $text)
            .focused($isFocused)
            .submitLabel(.done)
            .onSubmit { isFocused = onReturn() }
            .textFieldStyle(.roundedBorder)
    }
    #endif
}

#if os(iOS)
/// A `UITextField`, because returning false from `textFieldShouldReturn` keeps
/// the keyboard up. SwiftUI's field ends editing on return, and re-focusing it
/// makes the keyboard drop and come back on every task.
private struct KeyboardKeepingTextField: UIViewRepresentable {
    var placeholder: String
    @Binding var text: String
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
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView field: UITextField, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        return CGSize(width: width, height: field.intrinsicContentSize.height)
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: KeyboardKeepingTextField

        init(parent: KeyboardKeepingTextField) { self.parent = parent }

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

    init(titles: [String]) {
        container = try! ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        for (index, title) in titles.enumerated() {
            container.mainContext.insert(Todo(title: title, backlogSortIndex: Double(index)))
        }
    }

    var body: some View {
        NavigationStack { BacklogView() }
            .environment(DayClock())
            .modelContainer(container)
    }
}

#Preview("Empty") {
    BacklogPreview(titles: [])
}

#Preview("Tasks") {
    BacklogPreview(titles: ["Call the bank", "Renew passport", "Fix the bike light", "Read chapter 4"])
}
