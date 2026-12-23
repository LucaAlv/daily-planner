import os
import SwiftData
import SwiftUI

/// A goal: its title and progress, what it's part of, the goals it continues
/// and was continued in, the goals under it, its tasks with where each
/// stands, a project's weeks, and notes. The ⋯ menu closes it: Achieved,
/// Continue, Back to its parent or Drop.
struct GoalDetailView: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Goals")

    let goal: Goal

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// The window's: Delete, and going back with an unsaved title or notes,
    /// close this screen as they save.
    @Environment(\.saveFailures) private var failures
    /// For the Part of menu.
    @Query private var goals: [Goal]
    @AppStorage(PlanningDay.key) private var planningWeekday = PlanningDay.default.weekday

    /// Drafts, written on return, focus loss, leaving the view or the scene
    /// going inactive, as in the task's detail.
    @State private var titleDraft: String
    @State private var notesDraft: String
    /// Add Task's title, and whether its last save failed, as in quick entry.
    @State private var newTask = QuickEntryState()
    @FocusState private var focus: Field?
    @State private var addingFromBacklog = false
    @State private var addingGoal = false
    @State private var confirmingDelete = false

    private enum Field: Hashable {
        case title, newTask, notes
    }

    init(goal: Goal) {
        self.goal = goal
        _titleDraft = State(initialValue: goal.title)
        _notesDraft = State(initialValue: goal.notes)
    }

    private var planningDay: PlanningDay { PlanningDay(weekday: planningWeekday) }

    var body: some View {
        let todos = goal.sortedTodos
        // A List rather than a Form, as the task's detail is.
        List {
            Section {
                TextField("Title", text: $titleDraft)
                    .font(GoalStyle.headingFont)
                    .focused($focus, equals: .title)
                    .submitLabel(.done)
                    .onSubmit(commitTitle)
                summary
            }
            partOf
            continuity
            if goal.horizon != .week, goal.isOpen || !subGoals.isEmpty {
                Section("Goals") {
                    let continued = Goal.continuedIDs(among: goals)
                    ForEach(subGoals) { child in
                        NavigationLink(value: child) {
                            GoalRow(goal: child, period: periodLabel(of: child), continuedIDs: continued)
                        }
                            .stackLinkRow()
                    }
                    if goal.isOpen {
                        Button("New Goal", systemImage: "plus") { addingGoal = true }
                    }
                }
            }
            if goal.isOpen || !todos.open.isEmpty {
                Section("Tasks") {
                    ForEach(todos.open) { todo in
                        NavigationLink(value: todo) { GoalTaskRow(todo: todo, today: clock.today) }
                            .stackLinkRow()
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("Remove", systemImage: "minus.circle") { editing.remove(todo) }
                            }
                            // The Mac has no swipe.
                            .contextMenu {
                                Button("Remove from Goal", systemImage: "minus.circle") { editing.remove(todo) }
                            }
                            .accessibilityAction(named: "Remove from Goal") { editing.remove(todo) }
                    }
                    if goal.isOpen {
                        VStack(alignment: .leading, spacing: GoalStyle.captionSpacing) {
                            TextField("Add Task", text: $newTask.title)
                                .focused($focus, equals: .newTask)
                                .submitLabel(.done)
                                .onSubmit(addTask)
                            if newTask.saveFailed { SaveFailedLine() }
                        }
                        Button("Add from Backlog", systemImage: "tray") { addingFromBacklog = true }
                    }
                }
            }
            if !todos.done.isEmpty {
                Section("Done") {
                    ForEach(todos.done) { todo in
                        NavigationLink(value: todo) { GoalTaskRow(todo: todo, today: clock.today) }
                            .stackLinkRow()
                    }
                }
            }
            if goal.horizon == .project {
                let weeks = goal.weeks(planningDay: planningDay)
                if !weeks.isEmpty {
                    Section("Weeks") {
                        let continued = Goal.continuedIDs(among: goals)
                        ForEach(weeks) { record in
                            NavigationLink(value: record.key) {
                                GoalPeriodRow(record: record, showsTitles: true, continuedIDs: continued)
                            }
                                .stackLinkRow()
                        }
                    }
                }
            }
            Section("Notes") {
                TextField("Notes", text: $notesDraft, axis: .vertical)
                    .lineLimit(GoalStyle.notesMinLines...)
                    .focused($focus, equals: .notes)
            }
        }
        #if os(macOS)
        .listStyle(.inset)
        #endif
        .navigationTitle(goal.horizon == .project ? "Project" : "Goal")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            // A continued goal with a record has nothing left to do to it.
            if goal.isOpen || goal.isReopenable || !goal.hasRecord {
                ToolbarItem(placement: .primaryAction) { actions }
            }
        }
        .confirmationDialog(
            "Delete \u{201C}\(goal.title)\u{201D}?", isPresented: $confirmingDelete, titleVisibility: .visible
        ) {
            Button("Delete Goal", role: .destructive, action: delete)
        } message: {
            Text("Its tasks stay, without a goal.")
        }
        .goalBacklogPicker(for: goal, isPresented: $addingFromBacklog)
        .sheet(isPresented: $addingGoal) { GoalEditor(under: goal) }
        .onChange(of: focus) { old, _ in
            switch old {
            case .title: commitTitle()
            case .notes: commitNotes()
            case .newTask, nil: break
            }
        }
        .onChange(of: goal.title) { old, new in
            if titleDraft == old { titleDraft = new }
        }
        .onChange(of: goal.notes) { old, new in
            if notesDraft == old { notesDraft = new }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { commitDrafts() }
        }
        .onDisappear(perform: commitDrafts)
    }

    // MARK: Parts

    /// "1 of 3 tasks done" beside the goal's dates, over the bar; and how it
    /// ended, once closed.
    private var summary: some View {
        let progress = goal.progress
        return VStack(alignment: .leading, spacing: Spacing.s) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(progress.spoken)
                    Spacer(minLength: Spacing.m)
                    Text(periodLine)
                }
                VStack(alignment: .leading, spacing: Spacing.half) {
                    Text(progress.spoken)
                    Text(periodLine)
                }
            }
            .font(GoalStyle.summaryFont)
            .foregroundStyle(.secondary)
            GoalProgressBar(progress: progress, isClosed: !goal.isOpen)
            if let outcome = goal.effectiveOutcome {
                GoalOutcomeLabel(outcome: outcome)
                    .font(GoalStyle.captionFont)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, GoalStyle.rowVerticalPadding)
        .accessibilityElement(children: .combine)
    }

    /// The goal it's part of: a menu while open and there's a choice, a plain
    /// line once closed.
    @ViewBuilder
    private var partOf: some View {
        let candidates = Goal.parentCandidates(for: goal.horizon, from: goals)
        if goal.isOpen, !candidates.isEmpty || goal.parent != nil {
            Section {
                Picker("Part of", selection: parentSelection) {
                    Text("None").tag(UUID?.none)
                    // A parent that's no candidate any more (closed since)
                    // still shows as chosen.
                    if let parent = goal.parent, !candidates.contains(where: { $0 === parent }) {
                        Text(parent.title).tag(UUID?.some(parent.id))
                    }
                    ForEach(candidates) { Text($0.title).tag(UUID?.some($0.id)) }
                }
            }
        } else if let parent = goal.parent {
            Section { LabeledContent("Part of", value: parent.title) }
        }
    }

    /// The goal this one continues and the one that continued it, each with
    /// its dates, so a goal carried over several weeks can be walked along.
    @ViewBuilder
    private var continuity: some View {
        let previous = goal.predecessor
        let next = goal.effectiveOutcome == .continued ? goal.continuation : nil
        if previous != nil || next != nil {
            Section {
                if let previous { continuityLink("Continues", previous) }
                if let next { continuityLink("Continued in", next) }
            }
        }
    }

    private func continuityLink(_ title: String, _ other: Goal) -> some View {
        NavigationLink(value: other) {
            LabeledContent(title, value: periodLabel(of: other) ?? other.title)
        }
        .stackLinkRow()
    }

    /// A project's goals under it, without its closed weeks, which Weeks
    /// lists by week.
    private var subGoals: [Goal] {
        let children = goal.sortedChildren
        guard goal.horizon == .project else { return children }
        return children.filter { $0.isOpen || $0.horizon != .week }
    }

    private var parentSelection: Binding<UUID?> {
        Binding {
            goal.parent?.id
        } set: { id in
            guard !goal.isGone, id != goal.parent?.id else { return }
            editing.setParent(goals.first { $0.id == id }, of: goal)
        }
    }

    /// The ⋯ menu: the ways to close an open goal, Reopen for one closed by
    /// mistake, and Delete while nothing was achieved under it.
    private var actions: some View {
        Menu("Goal Actions", systemImage: "ellipsis.circle") {
            if goal.isOpen {
                Button("Mark as Achieved", systemImage: "checkmark.circle") { close(.achieved) }
                if let title = continueTitle {
                    Button(title, systemImage: "arrow.right.circle") { close(.continued) }
                }
                if let parent = goal.parent {
                    Button("Back to \u{201C}\(parent.title)\u{201D}", systemImage: "arrow.uturn.backward.circle") {
                        close(.returned)
                    }
                }
                Button("Drop Goal", systemImage: "xmark.circle") { close(.dropped) }
            } else if goal.isReopenable {
                Button("Reopen Goal", systemImage: "arrow.uturn.backward.circle", action: reopen)
            }
            if !goal.hasRecord {
                Divider()
                Button("Delete Goal", systemImage: "trash", role: .destructive) { confirmingDelete = true }
            }
        }
    }

    // MARK: Words

    /// "This week · 16 – 22 Nov", "November 2026", or "Project".
    private var periodLine: String {
        guard let label = periodLabel(of: goal) else { return "Project" }
        return label
    }

    private func periodLabel(of goal: Goal) -> String? {
        goal.period(planningDay: planningDay).map { GoalPeriod.label(for: $0, horizon: goal.horizon) }
    }

    /// "Continue Next Week", or "Continue This Week" for a goal left open
    /// past its own; nil for a project.
    private var continueTitle: String? {
        guard let start = goal.continuationStart(today: clock.today, planningDay: planningDay),
              let current = GoalPeriod.period(of: goal.horizon, containing: clock.today, planningDay: planningDay)
        else { return nil }
        return "Continue \(start == current.lowerBound ? "This" : "Next") \(goal.horizon.title)"
    }

    // MARK: Writes

    private var editing: GoalEditing {
        GoalEditing(
            context: modelContext, failures: failures, logger: Self.logger,
            animation: GoalStyle.animation(reduceMotion: reduceMotion)
        )
    }

    private func close(_ outcome: Goal.Outcome) {
        commitDrafts()
        let nextStart = goal.continuationStart(today: clock.today, planningDay: planningDay)
        editing.close(goal, outcome, continuingAt: nextStart, now: clock.currentDate)
    }

    private func reopen() {
        editing.reopen(goal)
    }

    /// `WhileStored` closes this view once the goal is gone.
    private func delete() {
        editing.delete(goal, now: clock.currentDate)
    }

    /// Keeps the field focused for the next task, or to try again after a
    /// failed save, as quick entry does; return on a blank field ends adding.
    private func addTask() {
        let result = QuickCapture.submit(
            &newTask, goal: goal, in: modelContext, animation: GoalStyle.animation(reduceMotion: reduceMotion),
            logger: Self.logger
        )
        if result.keepsFocus { focus = .newTask }
    }

    /// Neither draft is written to a goal deleted meanwhile: this runs as the
    /// view closes, also when that's why it closes.
    private func commitDrafts() {
        commitTitle()
        commitNotes()
    }

    private func commitTitle() {
        guard !goal.isGone, titleDraft != goal.title else { return }
        editing.rename(goal, to: titleDraft)
        // Trimmed, or the old one after a blank draft.
        titleDraft = goal.title
    }

    private func commitNotes() {
        editing.setNotes(notesDraft, of: goal)
    }
}

/// A goal's task: the title, and where it stands on the trailing edge
/// ("Tomorrow, 14:00", "Backlog"). A finished one is a grey check and a
/// secondary title.
struct GoalTaskRow: View {
    let todo: Todo
    let today: CalendarDay

    var body: some View {
        let standing = todo.standing(today: today)
        let isDone = standing == .done
        HStack(alignment: .firstTextBaseline, spacing: Spacing.m) {
            if isDone {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            Text(todo.title)
                .font(GoalStyle.titleFont)
                .foregroundStyle(isDone ? .secondary : .primary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let words = Self.words(for: standing, today: today) {
                Text(words)
                    .font(GoalStyle.standingFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(isDone ? "done" : "")
    }

    /// Nil for a finished task, whose check says it.
    static func words(for standing: Todo.Standing, today: CalendarDay) -> String? {
        switch standing {
        case .done, .cancelled:
            nil
        case .backlog:
            "Backlog"
        case let .planned(day, startMinute):
            "\(DayTitle(day: day, today: today).title), "
                + (startMinute.map { TimelineHours.label(forMinute: $0) } ?? "Anytime")
        }
    }
}

/// Add from Backlog: the backlog's tasks to tick into a goal, its parent's
/// tasks first, since a week's goal mostly takes from the month or project
/// above it.
private struct GoalBacklogPicker: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Goals")

    let goal: Goal
    /// The sheet's own (`GoalBacklogSheet`).
    let failures: SaveFailureHost

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(Todo.openDescriptor) private var openTodos: [Todo]

    @State private var selected: Set<UUID> = []

    /// The backlog without the goal's own tasks, the parent's first.
    private var candidates: [Todo] {
        let backlog = Todo.backlog(from: openTodos, today: clock.today).filter { $0.goal !== goal }
        guard let parent = goal.parent else { return backlog }
        return backlog.filter { $0.goal === parent } + backlog.filter { $0.goal !== parent }
    }

    var body: some View {
        let candidates = candidates
        NavigationStack {
            List(candidates) { todo in
                let isOn = selected.contains(todo.id)
                Button {
                    if isOn { selected.remove(todo.id) } else { selected.insert(todo.id) }
                } label: {
                    HStack(spacing: Spacing.m) {
                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                            .font(TypeScale.checkboxLarge)
                            .foregroundStyle(isOn ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.secondary))
                        BacklogRow(todo: todo)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
            .overlay {
                if candidates.isEmpty {
                    ContentUnavailableView(
                        "Nothing to Add", systemImage: "tray",
                        description: Text("Every task in the backlog is already part of this goal.")
                    )
                }
            }
            .navigationTitle("Add from Backlog")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selected.isEmpty ? "Add" : "Add \(selected.count)", action: add)
                        .disabled(selected.isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: GoalStyle.sheetMinWidth, minHeight: GoalStyle.sheetMinHeight)
        #endif
        // Autosave can still save the tasks while the sheet closes.
        .onReceive(SaveFailureAlert.goodSaves(of: modelContext)) { _ in failures.succeeded() }
    }

    private func add() {
        GoalEditing(context: modelContext, failures: failures, logger: Self.logger)
            .add(openTodos.filter { selected.contains($0.id) }, to: goal)
        dismiss()
    }
}

extension View {
    /// Add from Backlog for `goal`, over a goal's page or Plan's goals page.
    func goalBacklogPicker(for goal: Goal, isPresented: Binding<Bool>) -> some View {
        modifier(GoalBacklogSheet(goal: goal, isPresented: isPresented))
    }
}

/// The sheet closes itself as it saves, and iOS can drop an alert the window
/// raises while a sheet is still closing. So a failed save waits on a host of
/// the sheet's own, and the window shows it once the sheet has closed. The
/// sheet has no alert: it would only flash up in it.
private struct GoalBacklogSheet: ViewModifier {
    let goal: Goal
    @Binding var isPresented: Bool

    @State private var failures = SaveFailureHost()
    @Environment(\.saveFailures) private var windowFailures

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented, onDismiss: sheetClosed) {
            GoalBacklogPicker(goal: goal, failures: failures)
        }
    }

    /// The next opening gets a new host: this one is the window's from now on.
    private func sheetClosed() {
        failures.close(handingOverTo: windowFailures)
        failures = SaveFailureHost()
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Weekly goal") {
    let container = SampleGoals.container()
    let goal = try! container.mainContext.fetch(FetchDescriptor<Goal>()).first { $0.horizon == .week && $0.parent != nil }!
    NavigationStack {
        GoalDetailView(goal: goal)
            .navigationDestination(for: Todo.self) { TodoDetailView(todo: $0, showsBacklogActions: true) }
    }
    .environment(DayClock())
    .modelContainer(container)
}

#Preview("Project") {
    let container = SampleGoals.container()
    let goal = try! container.mainContext.fetch(FetchDescriptor<Goal>()).first { $0.horizon == .project }!
    NavigationStack {
        GoalDetailView(goal: goal)
            .goalDestinations()
    }
    .environment(DayClock())
    .modelContainer(container)
}
#endif
