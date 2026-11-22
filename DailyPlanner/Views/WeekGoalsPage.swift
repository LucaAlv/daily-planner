import os
import SwiftData
import SwiftUI

/// The weekly session's second page: the planned week's goals (the ones
/// continued into it, and any made for it ahead of time), each taking tasks,
/// then New Goal, then Suggestions: the open monthly goals and projects with
/// open tasks and no goal this week, where one tap starts a weekly goal under
/// it. `PlanView`'s Next marks the week as planned, with or without goals.
struct WeekGoalsPage: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Goals")

    let week: Range<Date>
    /// The week's goals, in the goals' order.
    let goals: [Goal]
    let suggestions: [Goal]

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(PlanningDay.key) private var planningWeekday = PlanningDay.default.weekday

    @State private var addingGoal = false

    var body: some View {
        List {
            if goals.isEmpty {
                Section {
                    Text("No goals for this week yet. Add one, start from a suggestion, or go on without.")
                        .font(TypeScale.subhead)
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(goals) { goal in
                WeekGoalSection(goal: goal)
            }
            Section {
                Button("New Goal", systemImage: "plus") { addingGoal = true }
            }
            if !suggestions.isEmpty {
                Section {
                    ForEach(suggestions) { parent in
                        Button { start(under: parent) } label: { suggestionLabel(parent) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(parent.title), \(caption(for: parent))")
                            .accessibilityHint("Starts a goal for the week under it")
                    }
                } header: {
                    Text("Suggestions")
                } footer: {
                    Text("A tap starts a goal for the week under it.")
                }
            }
        }
        .sheet(isPresented: $addingGoal) { GoalEditor(week: week) }
    }

    private func suggestionLabel(_ parent: Goal) -> some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: GoalStyle.captionSpacing) {
                Text(parent.title)
                    .font(GoalStyle.titleFont)
                    .lineLimit(2)
                Text(caption(for: parent))
                    .font(GoalStyle.captionFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "plus.circle")
                .font(TypeScale.checkboxLarge)
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }

    /// "Project · 2 open tasks", "November 2026 · 1 open task".
    private func caption(for parent: Goal) -> String {
        let open = (parent.todos ?? []).count(where: \.isOpen)
        let kind = parent.period(planningDay: PlanningDay(weekday: planningWeekday))
            .map { GoalPeriod.label(for: $0, horizon: parent.horizon) } ?? parent.horizon.title
        return "\(kind) · \(open) open \(open == 1 ? "task" : "tasks")"
    }

    private func start(under parent: Goal) {
        do {
            try withAnimation(GoalStyle.animation(reduceMotion: reduceMotion)) {
                _ = try WeeklySession.startGoal(under: parent, in: week, context: modelContext)
            }
        } catch {
            Self.logger.error("Starting a weekly goal failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

/// One of the week's goals as a section: its row, which opens the goal, its
/// open tasks, and (while it's open) Add Task and Add from Backlog, as in the
/// goal's detail.
private struct WeekGoalSection: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Goals")

    let goal: Goal

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var newTaskDraft = ""
    @FocusState private var newTaskFocused: Bool
    @State private var addingFromBacklog = false

    var body: some View {
        Section {
            NavigationLink(value: goal) { GoalRow(goal: goal) }
            ForEach(goal.sortedTodos.open) { todo in
                NavigationLink(value: todo) { GoalTaskRow(todo: todo, today: clock.today) }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Remove", systemImage: "minus.circle") { remove(todo) }
                    }
                    // The Mac has no swipe.
                    .contextMenu {
                        Button("Remove from Goal", systemImage: "minus.circle") { remove(todo) }
                    }
                    .accessibilityAction(named: "Remove from Goal") { remove(todo) }
            }
            if goal.isOpen {
                TextField("Add Task", text: $newTaskDraft)
                    .focused($newTaskFocused)
                    .submitLabel(.done)
                    .onSubmit(addTask)
                    // A title typed but not returned is a task too: Next
                    // takes the page away without a submit.
                    .onChange(of: newTaskFocused) { _, focused in
                        if !focused { saveDraft() }
                    }
                    .onDisappear(perform: saveDraft)
                Button("Add from Backlog", systemImage: "tray") { addingFromBacklog = true }
                    .sheet(isPresented: $addingFromBacklog) { GoalBacklogPicker(goal: goal) }
            }
        }
    }

    /// Keeps the field focused for the next task; return on a blank field
    /// ends adding.
    private func addTask() {
        do {
            let captured = try Todo.capture(title: newTaskDraft, goal: goal, in: modelContext)
            newTaskDraft = ""
            if captured != nil { newTaskFocused = true }
        } catch {
            // The typed title stays in the field.
            Self.logger.error("Capturing a goal's task failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Adds what's typed when the field loses focus or leaves the screen,
    /// without taking the focus back. A blank field adds nothing.
    private func saveDraft() {
        do {
            _ = try Todo.capture(title: newTaskDraft, goal: goal, in: modelContext)
            newTaskDraft = ""
        } catch {
            // The typed title stays in the field.
            Self.logger.error("Capturing a goal's task failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func remove(_ todo: Todo) {
        withAnimation(GoalStyle.animation(reduceMotion: reduceMotion)) { _ = todo.setGoal(nil) }
        do {
            try modelContext.save()
        } catch {
            Self.logger.error("Removing a task from a goal failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Goals for the week") {
    let container = SampleGoals.container()
    let goals = try! container.mainContext.fetch(FetchDescriptor<Goal>())
    let week = GoalPeriod.next(
        after: GoalPeriod.week(containing: .now, planningDay: .default), horizon: .week, planningDay: .default
    )!
    NavigationStack {
        WeekGoalsPage(
            week: week, goals: WeeklySession.goals(of: week, from: goals, planningDay: .default),
            suggestions: WeeklySession.suggestions(from: goals, for: week, planningDay: .default)
        )
        .navigationTitle("Goals for the Week")
    }
    .environment(DayClock())
    .modelContainer(container)
}
#endif
