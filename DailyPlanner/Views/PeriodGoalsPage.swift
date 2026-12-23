import os
import SwiftData
import SwiftUI

/// Goals for the Week, and Goals for the Month before it at a month's first
/// week: the period's goals (the ones continued into it, and any made for it
/// ahead of time), each taking tasks, then New Goal, then Suggestions: the
/// open goals of a longer horizon with open tasks and no goal in the period
/// (monthly goals and projects for a week, projects for a month), where one
/// tap starts a goal under it. The month page's New Goal also offers the next
/// two months, and goals set for them wait under Coming Up at the end.
/// `PlanView`'s Next marks the period as planned, with or without goals.
struct PeriodGoalsPage: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Goals")

    /// `.week` or `.month`.
    let horizon: Horizon
    let period: Range<CalendarDay>
    /// The period's goals, in the goals' order.
    let goals: [Goal]
    let suggestions: [Goal]
    /// `Goal.continuedIDs(among:)` of every goal, for the rows.
    let continuedIDs: Set<UUID>
    /// The month page's Coming Up: open goals of the later months its New
    /// Goal offers (`WeeklySession.aheadGoals`). Empty on the week page.
    var ahead: [Goal] = []

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(PlanningDay.key) private var planningWeekday = PlanningDay.default.weekday

    @State private var addingGoal = false
    /// A goal New Goal just saved for a later month, to scroll to and
    /// announce once the sheet has closed and Coming Up lists it.
    @State private var reveal = ComingUpReveal()

    var body: some View {
        ScrollViewReader { proxy in
            List {
                if goals.isEmpty {
                    Section {
                        Text("No goals for \(periodName) yet. Add one, start from a suggestion, or go on without.")
                            .font(TypeScale.subhead)
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(goals) { goal in
                    PeriodGoalSection(goal: goal, continuedIDs: continuedIDs)
                }
                Section {
                    Button("New Goal", systemImage: "plus") {
                        reveal.sheetOpened()
                        addingGoal = true
                    }
                }
                if !suggestions.isEmpty {
                    Section {
                        ForEach(suggestions) { parent in
                            Button { start(under: parent) } label: { suggestionLabel(parent) }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(parent.title), \(caption(for: parent))")
                                .accessibilityHint("Starts \(newGoal) under it")
                        }
                    } header: {
                        Text("Suggestions")
                    } footer: {
                        Text("A tap starts \(newGoal) under it.")
                    }
                }
                if !ahead.isEmpty {
                    Section {
                        ForEach(ahead) { goal in
                            NavigationLink(value: goal) { GoalRow(goal: goal, period: monthLabel(of: goal), continuedIDs: continuedIDs) }
                                .stackLinkRow()
                                .id(goal.id)
                        }
                    } header: {
                        Text("Coming Up")
                    } footer: {
                        Text("Goals for a later month. Each comes back when you set that month's goals.")
                    }
                }
            }
            // `onDismiss` only records the close: its closure can hold `ahead`
            // from before the save, while `onChange` runs with the current page.
            .sheet(isPresented: $addingGoal, onDismiss: { reveal.sheetClosed() }) {
                GoalEditor(periods: periods, horizon: horizon) { goal in
                    reveal.added(goal.id, periodStart: goal.periodStart, page: period)
                }
            }
            .onChange(of: reveal) { revealIfReady(proxy) }
            .onChange(of: ahead.map(\.id)) { revealIfReady(proxy) }
        }
    }

    /// What New Goal offers: the week, or the month and the next two.
    private var periods: [Range<CalendarDay>] {
        horizon == .month ? GoalPeriod.monthChoices(from: period) : [period]
    }

    /// "this week", "December".
    private var periodName: String {
        horizon == .month ? GoalPeriod.monthName(of: period) : "this week"
    }

    /// "a goal for the week", "a December goal", "an October goal".
    private var newGoal: String {
        horizon == .month ? GoalPeriod.monthGoalPhrase(of: period) : "a goal for the week"
    }

    /// "January 2027".
    private func monthLabel(of goal: Goal) -> String? {
        goal.period(planningDay: PlanningDay(weekday: planningWeekday))
            .map { GoalPeriod.label(for: $0, horizon: goal.horizon) }
    }

    /// Scrolls to the goal New Goal saved under Coming Up and says where it
    /// went, once `reveal` says it's time.
    private func revealIfReady(_ proxy: ScrollViewProxy) {
        guard let id = reveal.take(listed: ahead.map(\.id)) else { return }
        // Not `Motion.standard(reduceMotion:)`, which still fades the scroll.
        if reduceMotion {
            proxy.scrollTo(id)
        } else {
            withAnimation(Motion.standard) { proxy.scrollTo(id) }
        }
        if let label = ahead.first(where: { $0.id == id }).flatMap(monthLabel) {
            announceEdit("Added to \(label)")
        }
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
                _ = try WeeklySession.startGoal(under: parent, in: period, horizon, context: modelContext)
            }
        } catch {
            Self.logger.error("Starting a goal from a suggestion failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

/// One of the period's goals as a section: its row, which opens the goal, its
/// open tasks, and (while it's open) Add Task and Add from Backlog, as in the
/// goal's detail.
private struct PeriodGoalSection: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Goals")

    let goal: Goal
    let continuedIDs: Set<UUID>

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    /// The window's: Back and Next take the page away.
    @Environment(\.saveFailures) private var failures
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Add Task's title, and whether its last save failed, as in quick entry.
    @State private var newTask = QuickEntryState()
    @FocusState private var newTaskFocused: Bool
    @State private var addingFromBacklog = false

    var body: some View {
        Section {
            NavigationLink(value: goal) { GoalRow(goal: goal, continuedIDs: continuedIDs) }
                .stackLinkRow()
            ForEach(goal.sortedTodos.open) { todo in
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
                        .focused($newTaskFocused)
                        .submitLabel(.done)
                        .onSubmit(addTask)
                        // A title typed but not returned is a task too: Next
                        // takes the page away without a submit.
                        .onChange(of: newTaskFocused) { _, focused in
                            if !focused { saveDraft() }
                        }
                        .onDisappear(perform: fieldLeft)
                    if newTask.saveFailed { SaveFailedLine() }
                }
                Button("Add from Backlog", systemImage: "tray") { addingFromBacklog = true }
                    .goalBacklogPicker(for: goal, isPresented: $addingFromBacklog)
            }
        }
    }

    /// Keeps the field focused for the next task, or to try again after a
    /// failed save, as quick entry does; return on a blank field ends adding.
    private func addTask() {
        if submit(announcesFailure: true) { newTaskFocused = true }
    }

    /// Adds what's typed when the field loses focus, without taking the focus
    /// back. A blank field adds nothing. A return that failed can take the
    /// focus too, and has already said so.
    private func saveDraft() {
        _ = submit(announcesFailure: !newTask.saveFailed)
    }

    /// Whether the field keeps the focus.
    private func submit(announcesFailure: Bool) -> Bool {
        QuickCapture.submit(
            &newTask, goal: goal, announcesFailure: announcesFailure, in: modelContext,
            animation: GoalStyle.animation(reduceMotion: reduceMotion), logger: Self.logger
        ).keepsFocus
    }

    /// Adds what's typed as the field leaves the screen (Back, Next, another
    /// tab), where its line would go unseen: see `GoalEditing.addTask`.
    private func fieldLeft() {
        editing.addTask(titled: newTask.title, to: goal)
        newTask = QuickEntryState()
    }

    private var editing: GoalEditing {
        GoalEditing(
            context: modelContext, failures: failures, logger: Self.logger,
            animation: GoalStyle.animation(reduceMotion: reduceMotion)
        )
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Goals for the week") {
    let container = SampleGoals.container()
    let goals = try! container.mainContext.fetch(FetchDescriptor<Goal>())
    let week = GoalPeriod.next(
        after: GoalPeriod.week(containing: .today(), planningDay: .default), horizon: .week, planningDay: .default
    )!
    NavigationStack {
        PeriodGoalsPage(
            horizon: .week, period: week, goals: WeeklySession.goals(of: week, from: goals, planningDay: .default),
            suggestions: WeeklySession.suggestions(from: goals, for: week, planningDay: .default),
            continuedIDs: Goal.continuedIDs(among: goals)
        )
        .navigationTitle("Goals for the Week")
    }
    .environment(DayClock())
    .modelContainer(container)
}

#Preview("Goals for the month") {
    let container = SampleGoals.container()
    let goals = try! container.mainContext.fetch(FetchDescriptor<Goal>())
    let month = GoalPeriod.month(containing: .today())
    NavigationStack {
        PeriodGoalsPage(
            horizon: .month, period: month,
            goals: WeeklySession.goals(of: month, .month, from: goals, planningDay: .default),
            suggestions: WeeklySession.suggestions(from: goals, for: month, .month, planningDay: .default),
            continuedIDs: Goal.continuedIDs(among: goals),
            ahead: WeeklySession.aheadGoals(after: month, from: goals, planningDay: .default)
        )
        .navigationTitle("Goals for the Month")
    }
    .environment(DayClock())
    .modelContainer(container)
}

#Preview("Goals for the month, none set") {
    let container = SampleGoals.container()
    let goals = try! container.mainContext.fetch(FetchDescriptor<Goal>())
    let month = GoalPeriod.next(after: GoalPeriod.month(containing: .today()), horizon: .month, planningDay: .default)!
    NavigationStack {
        PeriodGoalsPage(
            horizon: .month, period: month,
            goals: WeeklySession.goals(of: month, .month, from: goals, planningDay: .default),
            suggestions: WeeklySession.suggestions(from: goals, for: month, .month, planningDay: .default),
            continuedIDs: Goal.continuedIDs(among: goals),
            ahead: WeeklySession.aheadGoals(after: month, from: goals, planningDay: .default)
        )
        .navigationTitle("Goals for the Month")
    }
    .environment(DayClock())
    .modelContainer(container)
}
#endif
