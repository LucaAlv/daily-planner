import os
import SwiftData
import SwiftUI

/// Settings' list of checklist templates: open one to change it, swipe (or
/// right-click on the Mac) to delete it, and New Template to start one.
/// A task's Templates menu adds one's items to its checklist.
struct ChecklistTemplatesView: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "ChecklistTemplates")

    @Environment(\.modelContext) private var modelContext
    @Query private var templates: [ChecklistTemplate]
    @State private var naming = false
    @State private var newName = ""
    /// The template New Template just made, pushed once it's named.
    @State private var created: ChecklistTemplate?
    /// Shown when a template fails to save, here or in its editor as it closes.
    @State private var failures = SaveFailureAlert()
    /// The template New Template just made failed to save: its editor says
    /// so, since the push would swallow an alert raised here.
    @State private var createFailed = false

    private var ordered: [ChecklistTemplate] { ChecklistTemplate.inOrder(templates) }

    var body: some View {
        // The rows as drawn, which swipe to delete's offsets count: a
        // template synced in since mustn't shift them onto another.
        let shown = ordered
        List {
            Section {
                ForEach(shown) { template in
                    NavigationLink {
                        WhileStored(template) {
                            ChecklistTemplateEditor(template: template, onSaveFailed: reportAfterClose)
                        }
                    } label: {
                        LabeledContent(template.name, value: Self.count(template))
                    }
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) { delete(template) }
                    }
                }
                .onDelete { offsets in
                    for offset in offsets where shown.indices.contains(offset) { delete(shown[offset]) }
                }
                Button("New Template", systemImage: "plus") {
                    newName = ""
                    naming = true
                }
            } footer: {
                Text("In a task, Templates adds one's items to the checklist or saves the checklist as one. Changing a template leaves checklists already made from it as they are.")
            }
        }
        #if os(macOS)
        .listStyle(.inset)
        #endif
        .navigationTitle("Checklist Templates")
        .alert("New Template", isPresented: $naming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Create", action: create)
                .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text("For example, Trip Home.")
        }
        .navigationDestination(item: $created) { template in
            WhileStored(template, onGone: { created = nil }) {
                ChecklistTemplateEditor(
                    template: template, onSaveFailed: reportAfterClose, opensWithSaveFailure: createFailed
                )
            }
        }
        .saveFailureAlert($failures)
    }

    /// "12 items".
    static func count(_ template: ChecklistTemplate) -> String {
        "\(template.items.count) \(template.items.count == 1 ? "item" : "items")"
    }

    /// A blank name, or one that's taken, makes nothing; a taken one opens
    /// that template instead.
    private func create() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        if let existing = ChecklistTemplate.named(name, among: templates) {
            createFailed = false
            created = existing
            return
        }
        let template = ChecklistTemplate(name: name)
        modelContext.insert(template)
        do {
            try modelContext.save()
            failures.succeeded()
            createFailed = false
        } catch {
            Self.logger.error("Saving new template failed: \(error.localizedDescription, privacy: .public)")
            createFailed = true
        }
        created = template
    }

    private func delete(_ template: ChecklistTemplate) {
        guard !template.isGone else { return }
        modelContext.delete(template)
        save("template delete")
    }

    /// The editor's Delete Template failed to save as it closed. On the next
    /// turn, so the alert isn't set while the editor is popping.
    private func reportAfterClose() {
        Task { failures.report() }
    }

    /// On failure the change stays in memory and the alert says so.
    private func save(_ what: String) {
        failures.save(modelContext, logger: Self.logger, what)
    }
}

/// One template: its name and its items, which can be retyped, reordered,
/// deleted and added to, as a task's checklist can.
struct ChecklistTemplateEditor: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "ChecklistTemplates")

    let template: ChecklistTemplate
    /// Tells the templates list that Delete Template failed to save, since a
    /// pending delete closes this view (`WhileStored`).
    var onSaveFailed: (() -> Void)?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    /// For `rename(to:among:)`, which keeps two templates from sharing a name.
    @Query private var templates: [ChecklistTemplate]
    @State private var nameDraft: String
    @State private var newItemDraft = ""
    @State private var confirmingDelete = false
    @FocusState private var focus: Field?
    /// Shown when an edit here fails to save.
    @State private var failures = SaveFailureAlert()
    /// The opening failure is reported once per editor, not on each reappearance.
    @State private var opening = OpeningSaveFailure()

    private enum Field: Hashable {
        case name, newItem
    }

    /// New Template made this template but couldn't save it: the editor
    /// shows the alert once it's on screen.
    private let opensWithSaveFailure: Bool

    init(template: ChecklistTemplate, onSaveFailed: (() -> Void)? = nil, opensWithSaveFailure: Bool = false) {
        self.template = template
        self.onSaveFailed = onSaveFailed
        self.opensWithSaveFailure = opensWithSaveFailure
        _nameDraft = State(initialValue: template.name)
    }

    var body: some View {
        // The items as drawn, which drag and swipe offsets count
        // (`moveItems(fromOffsets:toOffset:shown:)`).
        let shown = template.items
        List {
            Section {
                TextField("Name", text: $nameDraft)
                    .font(TypeScale.heading)
                    .focused($focus, equals: .name)
                    .submitLabel(.done)
                    .onSubmit(commitName)
            }
            Section("Items") {
                // Titles are unique within a template (`addItem`, `retitleItem`).
                ForEach(shown, id: \.self) { title in
                    TemplateItemRow(title: title) { new in retitleItem(title, to: new) }
                        .contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) { deleteItem(title) }
                        }
                }
                .onMove { source, destination in moveItems(from: source, to: destination, shown: shown) }
                .onDelete { offsets in deleteItems(at: offsets, shown: shown) }
                TextField("Add Item", text: $newItemDraft)
                    .focused($focus, equals: .newItem)
                    .submitLabel(.done)
                    .onSubmit(addItem)
            }
            Section {
                Button("Delete Template", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                    .confirmationDialog(
                        "Delete \u{201C}\(template.name)\u{201D}?", isPresented: $confirmingDelete,
                        titleVisibility: .visible
                    ) {
                        Button("Delete Template", role: .destructive, action: deleteTemplate)
                    } message: {
                        Text("Checklists already made from it stay as they are.")
                    }
            }
        }
        #if os(macOS)
        .listStyle(.inset)
        #endif
        .navigationTitle("Template")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onChange(of: focus) { old, _ in
            if old == .name { commitName() }
        }
        .onChange(of: template.name) { old, new in
            if nameDraft == old { nameDraft = new }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { commitName() }
        }
        .onDisappear(perform: commitName)
        .saveFailureAlert($failures)
        .task {
            opening.report(opensWithFailure: opensWithSaveFailure, into: &failures)
        }
    }

    /// A blank name, or another template's, reverts.
    private func commitName() {
        guard !template.isGone, nameDraft != template.name else { return }
        template.rename(to: nameDraft, among: templates)
        nameDraft = template.name
        save("template name")
    }

    /// Keeps the field focused for the next item; return on a blank field
    /// ends adding.
    private func addItem() {
        guard !template.isGone, template.addItem(newItemDraft) else {
            newItemDraft = ""
            return
        }
        newItemDraft = ""
        save("template item")
        focus = .newItem
    }

    /// Returns whether the title was taken; a refused one reverts its row.
    private func retitleItem(_ oldTitle: String, to title: String) -> Bool {
        guard !template.isGone, template.retitleItem(oldTitle, to: title) else { return false }
        save("template item title")
        return true
    }

    private func moveItems(from source: IndexSet, to destination: Int, shown: [String]) {
        guard !template.isGone else { return }
        template.moveItems(fromOffsets: source, toOffset: destination, shown: shown)
        save("template order")
    }

    /// By title, not the row's position when the menu opened (`deleteItem`).
    private func deleteItem(_ title: String) {
        guard !template.isGone else { return }
        template.deleteItem(title)
        save("template item delete")
    }

    /// By title too (`deleteItems(atOffsets:shown:)`).
    private func deleteItems(at offsets: IndexSet, shown: [String]) {
        guard !template.isGone else { return }
        template.deleteItems(atOffsets: offsets, shown: shown)
        save("template item delete")
    }

    /// `WhileStored` closes this view once the template is gone, also while
    /// the delete is pending after a failed save, so the list says so.
    private func deleteTemplate() {
        guard !template.isGone else { return }
        modelContext.delete(template)
        guard modelContext.hasChanges else { return }
        do {
            try modelContext.save()
        } catch {
            Self.logger.error("Saving template delete failed: \(error.localizedDescription, privacy: .public)")
            if let onSaveFailed { onSaveFailed() } else { SaveFailureAlert.announce() }
        }
    }

    /// On failure the edit stays in memory and the alert says so.
    private func save(_ what: String) {
        failures.save(modelContext, logger: Self.logger, what)
    }
}

/// A template item, typed over in place. Written on return, focus loss,
/// leaving the editor or the app leaving the foreground (the system may end
/// a backgrounded app without `onDisappear`); a blank or doubled title
/// reverts.
private struct TemplateItemRow: View {
    let title: String
    /// Returns whether the new title was kept.
    let onCommit: (String) -> Bool

    @Environment(\.scenePhase) private var scenePhase
    @State private var draft: String
    @FocusState private var isFocused: Bool

    init(title: String, onCommit: @escaping (String) -> Bool) {
        self.title = title
        self.onCommit = onCommit
        _draft = State(initialValue: title)
    }

    var body: some View {
        TextField("Item", text: $draft)
            .focused($isFocused)
            .submitLabel(.done)
            .onSubmit(commit)
            .onChange(of: isFocused) { _, focused in
                if !focused { commit() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { commit() }
            }
            .onDisappear(perform: commit)
            .onChange(of: title) { _, new in draft = new }
    }

    private func commit() {
        guard draft != title else { return }
        if !onCommit(draft) { draft = title }
    }
}

// MARK: - Previews

#Preview("Templates") {
    let container = try! AppSchema.inMemoryContainer()
    container.mainContext.insert(ChecklistTemplate(name: "Trip home", items: ["Charger", "Laundry", "Gift for Mum"]))
    container.mainContext.insert(ChecklistTemplate(name: "Gym bag", items: ["Towel"]))
    return NavigationStack { ChecklistTemplatesView() }
        .modelContainer(container)
}
