import SwiftData
import SwiftUI

/// The Goals tab: this week's and this month's goals and the open projects,
/// each with its progress. Goals whose period passed while they were open
/// come first, since they wait to be closed; goals for a period still to come
/// sit under Coming Up. Earlier, at the foot, looks back: past weeks and
/// months with their result lines, and closed projects.
struct GoalsView: View {
    @Environment(DayClock.self) private var clock
    // Every goal: there are a few dozen at most, and the sections and each
    // row's rolled-up progress need the whole tree.
    @Query private var goals: [Goal]
    @AppStorage(PlanningDay.key) private var planningWeekday = PlanningDay.default.weekday

    @State private var addingGoal = false

    private var planningDay: PlanningDay { PlanningDay(weekday: planningWeekday) }

    var body: some View {
        let list = GoalList(goals: goals, today: clock.today, planningDay: planningDay)
        let history = GoalHistory(goals: goals, today: clock.today, planningDay: planningDay)
        // Once per pass, for every row: a fetch for each closed goal added up.
        let continued = Goal.continuedIDs(among: goals)
        List {
            section("Still Open", list.overdue, continuedIDs: continued, showsPeriod: true)
            section("This Week", list.thisWeek, continuedIDs: continued, detail: periodLabel(.week))
            section("This Month", list.thisMonth, continuedIDs: continued, detail: periodLabel(.month))
            section("Coming Up", list.upcoming, continuedIDs: continued, showsPeriod: true)
            section("Projects", list.projects, continuedIDs: continued)
            earlier(history, continuedIDs: continued)
        }
        .overlay {
            if list.isEmpty, history.isEmpty {
                ContentUnavailableView {
                    Label("Set a Goal", systemImage: "target")
                } description: {
                    Text("A goal holds the tasks that get you there. Set one for the week, the month or a whole project.")
                } actions: {
                    Button("New Goal") { addingGoal = true }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.accentFill)
                }
            }
        }
        .navigationTitle("Goals")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Goal", systemImage: "plus") { addingGoal = true }
            }
        }
        .goalDestinations()
        .sheet(isPresented: $addingGoal) { GoalEditor() }
    }

    @ViewBuilder
    private func section(
        _ title: String, _ goals: [Goal], continuedIDs: Set<UUID>, detail: String? = nil,
        showsPeriod: Bool = false
    ) -> some View {
        if !goals.isEmpty {
            Section {
                ForEach(goals) { goal in
                    NavigationLink(value: goal) {
                        GoalRow(goal: goal, period: showsPeriod ? periodLabel(of: goal) : nil, continuedIDs: continuedIDs)
                    }
                    .stackLinkRow()
                }
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                    Spacer(minLength: Spacing.s)
                    if let detail {
                        Text(detail)
                            .monospacedDigit()
                    }
                }
            }
        }
    }

    /// Past weeks and months with how each went, newest first, then the
    /// closed projects.
    @ViewBuilder
    private func earlier(_ history: GoalHistory, continuedIDs: Set<UUID>) -> some View {
        if !history.periods.isEmpty {
            Section("Earlier") {
                ForEach(history.periods) { record in
                    NavigationLink(value: record.key) { GoalPeriodRow(record: record, continuedIDs: continuedIDs) }
                        .stackLinkRow()
                }
            }
        }
        section("Closed Projects", history.projects, continuedIDs: continuedIDs)
    }

    /// The current period's dates, for its section's heading.
    private func periodLabel(_ horizon: Horizon) -> String? {
        GoalPeriod.period(of: horizon, containing: clock.today, planningDay: planningDay)
            .map { GoalPeriod.label(for: $0, horizon: horizon) }
    }

    private func periodLabel(of goal: Goal) -> String? {
        goal.period(planningDay: planningDay).map { GoalPeriod.label(for: $0, horizon: goal.horizon) }
    }
}

/// A goal in a list: its title over what it's part of (or how it ended), the
/// count of its tasks, and the progress bar under both.
struct GoalRow: View {
    let goal: Goal
    /// The goal's own dates, where the section doesn't give them.
    let period: String?
    /// Read when the list builds the row, not in `body`: it changes when
    /// another goal arrives, which a row for this one wouldn't notice.
    /// `continuedIDs` comes from the list's own query, so it does change then.
    private let outcome: Goal.Outcome?

    @Environment(\.dynamicTypeSize) private var typeSize

    /// `continuedIDs`: `Goal.continuedIDs(among:)` of the goals the list
    /// holds, built once for the list.
    init(goal: Goal, period: String? = nil, continuedIDs: Set<UUID>) {
        self.goal = goal
        self.period = period
        outcome = goal.effectiveOutcome(continuedIDs: continuedIDs)
    }

    var body: some View {
        let progress = goal.progress
        // At accessibility sizes the count goes under the caption: beside
        // it, it left the title a broken word and the month "Ja…".
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: GoalStyle.captionSpacing))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.m))
        VStack(alignment: .leading, spacing: GoalStyle.rowSpacing) {
            layout {
                VStack(alignment: .leading, spacing: GoalStyle.captionSpacing) {
                    Text(goal.title)
                        .font(GoalStyle.titleFont)
                        .foregroundStyle(goal.isOpen ? .primary : .secondary)
                        .lineLimit(stacked ? GoalStyle.stackedTitleLines : 2)
                    caption
                        .font(GoalStyle.captionFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(stacked ? 2 : 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(progress.label)
                    .font(GoalStyle.countFont)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            GoalProgressBar(progress: progress, isClosed: !goal.isOpen)
        }
        .padding(.vertical, GoalStyle.rowVerticalPadding)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(progress))
    }

    /// The outcome once closed; before that the dates and the parent, as far
    /// as there are any. Dates first, so a long parent name or a large text
    /// size cuts the parent, not the month.
    @ViewBuilder
    private var caption: some View {
        if let outcome {
            GoalOutcomeLabel(outcome: outcome)
        } else if let line = captionLine {
            Text(line)
        }
    }

    private var captionLine: String? {
        let parts = [period, goal.parent?.title].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func accessibilityLabel(_ progress: GoalProgress) -> String {
        var parts = [goal.title, progress.spoken]
        if let outcome { parts.append(outcome.title) }
        if goal.isOpen, let parent = goal.parent { parts.append("part of \(parent.title)") }
        if let period { parts.append(period) }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Goals") {
    NavigationStack { GoalsView() }
        .environment(DayClock())
        .modelContainer(SampleGoals.container())
}

#Preview("No goals") {
    NavigationStack { GoalsView() }
        .environment(DayClock())
        .modelContainer(try! AppSchema.inMemoryContainer())
}
#endif
