import os
import SwiftData
import SwiftUI

/// A todo's title, estimate, checklist and notes. Makes no backlog
/// assumptions, so Today's "tap a block" can open it too.
struct TodoDetailView: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "TodoDetail")

    let todo: Todo
    /// Actions on the block that opened this task, e.g. Today's "Move to
    /// Anytime" and Plan's "Remove from Tomorrow" for touch, where a block has
    /// no menu. Empty shows none, as from the Backlog.
    var blockActions: [BlockAction] = []
    /// A footer under the block actions, e.g. Plan's "The task stays done."
    /// under a leftover's Remove (`BlockRemoval.footnote`). Nil shows none.
    var blockFootnote: String?
    /// Mark as Complete and Delete Task, for a task opened from the Backlog,
    /// shown only while the task is still in it; Reopen Task instead while
    /// it's completed (Recently Completed).
    var showsBacklogActions = false
    /// Delete Task alone, for an open task opened from the Timeline, planned
    /// or not: the block's checkbox is there to complete it.
    var deletesPlannedTask = false
    /// Tells the screen this one goes back to that Mark as Complete or Delete
    /// Task failed to save, since this one closes either way. Nil (from Goal
    /// screens and Recently Completed) has VoiceOver say it instead.
    var onSaveFailed: (() -> Void)?

    /// A button for one of the opening block's edits.
    struct BlockAction {
        let title: String
        /// `.destructive` for a removal.
        var role: ButtonRole?
        let perform: () -> Void
    }

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// For the Goal menu.
    @Query private var goals: [Goal]
    /// For the checklist's Templates menu.
    @Query private var templates: [ChecklistTemplate]
    @AppStorage(PlanningDay.key) private var planningWeekday = PlanningDay.default.weekday

    /// Title and notes are drafts, written on return, focus loss, leaving the
    /// view or the scene going inactive, so nothing saves per keystroke and a
    /// blank title can revert.
    @State private var titleDraft: String
    @State private var notesDraft: String
    @State private var newItemDraft = ""
    /// Starts from the stored estimate without writing it; only picker
    /// actions write, so a 750m todo stays 750m when opened.
    @State private var choice: EstimateChoice
    @FocusState private var focus: Field?
    @State private var confirmingDelete = false
    /// Save as Template's alert, and the name typed in it.
    @State private var savingTemplate = false
    @State private var templateName = ""
    /// Where Reopen Task sent the task (`ReopenNote`), while this view shows.
    @State private var reopenNote: String?
    /// Shown when an edit here fails to save.
    @State private var failures = SaveFailureAlert()

    private enum Field: Hashable {
        case title, newItem, notes
    }

    init(
        todo: Todo, blockActions: [BlockAction] = [], blockFootnote: String? = nil, showsBacklogActions: Bool = false,
        deletesPlannedTask: Bool = false, onSaveFailed: (() -> Void)? = nil
    ) {
        self.todo = todo
        self.blockActions = blockActions
        self.blockFootnote = blockFootnote
        self.showsBacklogActions = showsBacklogActions
        self.deletesPlannedTask = deletesPlannedTask
        self.onSaveFailed = onSaveFailed
        _titleDraft = State(initialValue: todo.title)
        _notesDraft = State(initialValue: todo.notes)
        _choice = State(initialValue: EstimateChoice(minutes: todo.estimateMinutes))
    }

    var body: some View {
        // A List rather than a Form: `onMove` and `onDelete` need one on macOS.
        List {
            Section {
                TextField("Title", text: $titleDraft)
                    .font(TypeScale.heading)
                    .focused($focus, equals: .title)
                    .submitLabel(.done)
                    .onSubmit(commitTitle)
            }
            Section("Estimate") {
                EstimatePicker(choice: choice, onChange: setEstimate)
            }
            goalSection
            if !blockActions.isEmpty {
                Section {
                    ForEach(blockActions, id: \.title) { action in
                        Button(action.title, role: action.role, action: action.perform)
                    }
                } footer: {
                    if let blockFootnote {
                        Text(blockFootnote)
                    }
                }
            }
            Section("Checklist") {
                ForEach(todo.sortedChecklist, id: \.id) { item in
                    ChecklistRow(item: item) { toggle(item) }
                        // The Mac has no swipe, and `onDelete` there needs a selection.
                        .contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) { delete(item) }
                        }
                }
                .onMove(perform: moveItems)
                .onDelete(perform: deleteItems)
                TextField("Add Item", text: $newItemDraft)
                    .focused($focus, equals: .newItem)
                    .submitLabel(.done)
                    .onSubmit(addItem)
                templatesMenu
            }
            Section("Notes") {
                TextField("Notes", text: $notesDraft, axis: .vertical)
                    .lineLimit(DetailStyle.notesMinLines...)
                    .focused($focus, equals: .notes)
            }
            // Above the actions, where Reopen Task was tapped, so it's in
            // view on a phone.
            if let reopenNote {
                Section { ReopenNoteRow(note: reopenNote) }
            }
            if showsBacklogActions && todo.isPlannable(today: clock.today) {
                Section {
                    Button("Mark as Complete", systemImage: "checkmark.circle", action: complete)
                    deleteButton
                }
            } else if showsBacklogActions && todo.isReopenable {
                Section {
                    Button("Reopen Task", systemImage: "arrow.uturn.backward.circle", action: reopen)
                }
            } else if deletesPlannedTask && todo.isOpen {
                Section { deleteButton }
            }
        }
        #if os(macOS)
        .listStyle(.inset)
        #endif
        .navigationTitle("Task")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onChange(of: focus) { old, _ in
            switch old {
            case .title: commitTitle()
            case .notes: commitNotes()
            case .newItem, nil: break
            }
        }
        // Another window on the same todo may save first. An untouched draft
        // still equals the old value, so it follows the store; otherwise
        // leaving this view would write the stale text back.
        .onChange(of: todo.title) { old, new in
            if titleDraft == old { titleDraft = new }
        }
        .onChange(of: todo.notes) { old, new in
            if notesDraft == old { notesDraft = new }
        }
        // A focused field gets no focus loss when the user switches apps, and
        // the system may end a backgrounded app without `onDisappear`.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { commitDrafts() }
        }
        .onDisappear(perform: commitDrafts)
        .saveFailureAlert($failures)
    }

    private var deleteButton: some View {
        Button("Delete Task", systemImage: "trash", role: .destructive) { confirmingDelete = true }
            // Asked here, not on the Backlog's swipe or a block's menu: the
            // detail is where notes and a checklist were just in view. On the
            // button, so iOS 26's popover points at it.
            .confirmationDialog(
                "Delete \u{201C}\(todo.title)\u{201D}?", isPresented: $confirmingDelete, titleVisibility: .visible
            ) {
                Button("Delete Task", role: .destructive, action: delete)
            } message: {
                Text(
                    deletesPlannedTask
                        ? BlockRemoval.deletionMessage(for: todo)
                        : "Its notes and checklist go with it."
                )
            }
    }

    // MARK: Templates

    /// Adds a template's items to the checklist, or saves the checklist as
    /// one. Left out while there's neither to do.
    @ViewBuilder
    private var templatesMenu: some View {
        let ordered = ChecklistTemplate.inOrder(templates)
        let canSave = !todo.sortedChecklist.isEmpty
        if !ordered.isEmpty || canSave {
            Menu {
                if !ordered.isEmpty {
                    Section("Add Items From") {
                        ForEach(ordered) { template in
                            Button(template.name) { addItems(from: template) }
                        }
                    }
                }
                if canSave {
                    Button("Save as Template…", systemImage: "square.and.arrow.down") {
                        templateName = todo.title
                        savingTemplate = true
                    }
                }
            } label: {
                Label("Templates", systemImage: "list.bullet.clipboard")
            }
            .alert("Save as Template", isPresented: $savingTemplate) {
                TextField("Name", text: $templateName)
                Button("Cancel", role: .cancel) {}
                Button("Save", action: saveTemplate)
                    .disabled(templateName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } message: {
                Text("If a template already has this name, this checklist replaces its items.")
            }
        }
    }

    // MARK: Goal

    /// The goal the task works towards: a menu of the open goals by horizon,
    /// and None. Left out while there's no goal to pick.
    @ViewBuilder
    private var goalSection: some View {
        let open = goals.filter(\.isOpen).sorted(by: Goal.isInOrder)
        if !open.isEmpty || todo.goal != nil {
            Section {
                Picker("Goal", selection: goalSelection) {
                    Text("None").tag(UUID?.none)
                    // A goal closed since still shows as chosen.
                    if let goal = todo.goal, !goal.isOpen {
                        Text(goal.title).tag(UUID?.some(goal.id))
                    }
                    ForEach(Horizon.allCases, id: \.self) { horizon in
                        let group = open.filter { $0.horizon == horizon }
                        if !group.isEmpty {
                            Section(horizon.title) {
                                ForEach(group) { Text(goalTitle($0)).tag(UUID?.some($0.id)) }
                            }
                        }
                    }
                }
            }
        }
    }

    private var goalSelection: Binding<UUID?> {
        Binding {
            todo.goal?.id
        } set: { id in
            guard todo.setGoal(goals.first { $0.id == id }) else { return }
            save("goal")
        }
    }

    /// The title, with the goal's dates when it isn't this week's or this
    /// month's, so two weeks' goals of one name stay apart.
    private func goalTitle(_ goal: Goal) -> String {
        let planningDay = PlanningDay(weekday: planningWeekday)
        guard goal.timing(today: clock.today, planningDay: planningDay) != .current,
              let period = goal.period(planningDay: planningDay)
        else { return goal.title }
        return "\(goal.title) · \(GoalPeriod.label(for: period, horizon: goal.horizon))"
    }

    // MARK: Writes

    /// See `Todo.complete`. Drafts are written first, so a renamed title is
    /// kept. Goes back to the Backlog unless the task left it meanwhile and
    /// nothing changed; a failed save leaves the change pending, as the
    /// Backlog's swipe does, and the screen it goes back to says so.
    private func complete() {
        commitDrafts()
        do {
            guard try todo.complete(today: clock.today, now: clock.currentDate, in: modelContext) else { return }
        } catch {
            Self.logger.error("Completing a todo failed: \(error.localizedDescription, privacy: .public)")
            reportClosing()
        }
        dismiss()
    }

    /// See `Todo.reopen`. Stays on the task and says where it went; the
    /// section above then offers what fits it now. A failed save leaves the
    /// change pending, as `complete` does, and shows the alert here along with
    /// the note, since the task moved all the same.
    private func reopen() {
        commitDrafts()
        let reopened = failures.attemptReopen(logger: Self.logger, "Reopening a todo") {
            try todo.reopen(today: clock.today, in: modelContext)
        }
        guard let reopening = reopened else { return }
        let line = ReopenNote.reopened(title: todo.title, reopening: reopening, today: clock.today)
        withAnimation(Motion.standard(reduceMotion: reduceMotion)) { reopenNote = line }
        ReopenNote.announce(line)
    }

    /// See `Todo.delete`. `WhileStored` closes this view once the todo is
    /// gone; a cancelled one is still there, so that closes it here. Opened
    /// from the Timeline, it goes by the Timeline's today, as its menu does.
    private func delete() {
        do {
            let deletion = try todo.delete(
                includingPlanned: deletesPlannedTask, today: deletesPlannedTask ? clock.timelineToday : clock.today,
                now: clock.currentDate, in: modelContext
            )
            guard deletion != .refused else { return }
        } catch {
            Self.logger.error("Deleting a todo failed: \(error.localizedDescription, privacy: .public)")
            reportClosing()
        }
        if !todo.isGone { dismiss() }
    }

    /// A Complete or Delete that failed to save as this view closes: its
    /// alert would go with it, so the screen it goes back to shows one.
    private func reportClosing() {
        if let onSaveFailed { onSaveFailed() } else { SaveFailureAlert.announce() }
    }

    /// Neither draft is written to a todo deleted meanwhile: this runs as the
    /// view closes, also when that's why it closes.
    private func commitDrafts() {
        commitTitle()
        commitNotes()
    }

    /// A blank title reverts; either way the field shows what's stored. An
    /// untouched draft writes nothing, so it can't clobber another window.
    private func commitTitle() {
        guard !todo.isGone, titleDraft != todo.title else { return }
        todo.rename(to: titleDraft)
        titleDraft = todo.title
        save("title")
    }

    private func commitNotes() {
        guard !todo.isGone else { return }
        if todo.notes != notesDraft { todo.notes = notesDraft }
        save("notes")
    }

    private func setEstimate(_ new: EstimateChoice) {
        guard !todo.isGone else { return }
        withAnimation(BacklogStyle.choiceAnimation(reduceMotion: reduceMotion)) { choice = new }
        todo.setEstimate(minutes: new.minutes)
        save("estimate")
    }

    /// Keeps the field focused for the next item; return on a blank field ends adding.
    private func addItem() {
        guard !todo.isGone, todo.addChecklistItem(title: newItemDraft, in: modelContext) != nil else {
            newItemDraft = ""
            return
        }
        newItemDraft = ""
        save("checklist item")
        focus = .newItem
    }

    /// Items already on the checklist are skipped (`addChecklistItems`), so
    /// VoiceOver hears how many came, also when none did.
    private func addItems(from template: ChecklistTemplate) {
        guard !todo.isGone, !template.isGone else { return }
        let added = withAnimation(BacklogStyle.choiceAnimation(reduceMotion: reduceMotion)) {
            todo.addChecklistItems(from: template, in: modelContext)
        }
        save("template items")
        AccessibilityNotification.Announcement(
            added == 0 ? "The checklist already has every item" : "\(added) \(added == 1 ? "item" : "items") added"
        ).post()
    }

    private func saveTemplate() {
        guard !todo.isGone else { return }
        ChecklistTemplate.save(checklistOf: todo, named: templateName, among: templates, in: modelContext)
        save("template")
    }

    private func toggle(_ item: ChecklistItem) {
        guard !item.isGone else { return }
        withAnimation(BacklogStyle.choiceAnimation(reduceMotion: reduceMotion)) { item.isDone.toggle() }
        save("checklist tick")
    }

    private func moveItems(from source: IndexSet, to destination: Int) {
        guard !todo.isGone else { return }
        todo.moveChecklistItems(fromOffsets: source, toOffset: destination)
        save("checklist order")
    }

    private func deleteItems(at offsets: IndexSet) {
        guard !todo.isGone else { return }
        todo.deleteChecklistItems(atOffsets: offsets, in: modelContext)
        save("checklist delete")
    }

    private func delete(_ item: ChecklistItem) {
        guard !todo.isGone, let offset = todo.sortedChecklist.firstIndex(where: { $0 === item }) else { return }
        deleteItems(at: IndexSet(integer: offset))
    }

    /// Explicit, so an edit survives the app being killed right after. On
    /// failure the edit stays in memory and the alert says so.
    private func save(_ what: String) {
        failures.save(modelContext, logger: Self.logger, what)
    }
}

/// A checklist item: a checkbox button and the title, struck through when done.
private struct ChecklistRow: View {
    let item: ChecklistItem
    var onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .firstTextBaseline, spacing: DetailStyle.checkboxSpacing) {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(item.isDone ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                Text(item.title)
                    .strikethrough(item.isDone)
                    .foregroundStyle(item.isDone ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityValue(item.isDone ? "done" : "not done")
        .accessibilityHint(item.isDone ? "Marks the item not done" : "Marks the item done")
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: item.isDone)
        #endif
    }
}

/// The detail view's visual values, kept in one place until DESIGN.md exists
/// (see docs/TODOS.md).
private enum DetailStyle {
    static let checkboxSpacing: CGFloat = 10
    static let notesMinLines = 4
}

// MARK: - Previews

#Preview {
    let container = try! AppSchema.inMemoryContainer()
    let todo = Todo(title: "Renew passport", estimateMinutes: 750)
    todo.notes = "Bring the old passport and two photos."
    container.mainContext.insert(todo)
    for title in ["Book appointment", "Get photos taken", "Pay the fee"] {
        todo.addChecklistItem(title: title, in: container.mainContext)
    }
    todo.sortedChecklist.first?.isDone = true
    return NavigationStack { TodoDetailView(todo: todo, showsBacklogActions: true) }
        .environment(DayClock())
        .modelContainer(container)
}
