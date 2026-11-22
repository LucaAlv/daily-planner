import SwiftData
import SwiftUI

/// One past week or month: how it went, over its goals. Opened from the
/// Goals tab's Earlier and from a project's weeks.
struct GoalPeriodView: View {
    let key: GoalPeriodKey

    @Query private var goals: [Goal]
    @AppStorage(PlanningDay.key) private var planningWeekday = PlanningDay.default.weekday

    private var planningDay: PlanningDay { PlanningDay(weekday: planningWeekday) }

    var body: some View {
        let record = GoalHistory.record(of: key, from: goals, planningDay: planningDay)
        List {
            if let record {
                Section {
                    ForEach(record.goals) { goal in
                        NavigationLink(value: goal) { GoalRow(goal: goal) }
                    }
                } header: {
                    Text(record.result.line)
                        .monospacedDigit()
                }
            }
        }
        .overlay {
            if record == nil {
                ContentUnavailableView("No Goals", systemImage: "target")
            }
        }
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    /// "Week of 16 – 22 Nov", "November 2026".
    private var title: String {
        guard let period = GoalPeriod.period(of: key.horizon, containing: key.start, planningDay: planningDay)
        else { return "Goals" }
        let label = GoalPeriod.label(for: period, horizon: key.horizon)
        return key.horizon == .week ? "Week of \(label)" : label
    }
}

/// A past week or month in a list: its dates over its result line, or over
/// its goals' titles where the result says less (a project's weeks).
struct GoalPeriodRow: View {
    let record: GoalPeriodRecord
    var showsTitles = false

    var body: some View {
        let result = record.result
        VStack(alignment: .leading, spacing: GoalStyle.captionSpacing) {
            Text(label)
                .font(GoalStyle.titleFont)
                .monospacedDigit()
            Text(caption(result))
                .font(GoalStyle.captionFont)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, GoalStyle.rowVerticalPadding)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(caption(result))")
    }

    private var label: String { GoalPeriod.label(for: record.period, horizon: record.key.horizon) }

    private func caption(_ result: WeekResult) -> String {
        guard showsTitles else { return result.line }
        let done = "\(result.tasksDone) \(result.tasksDone == 1 ? "task" : "tasks") done"
        return (record.goals.map(\.title) + [done]).joined(separator: " · ")
    }
}

extension View {
    /// Where the goals' lists lead: a goal, a task, and a past week or month.
    /// For every stack that shows goals, so each opens the same way.
    func goalDestinations() -> some View {
        navigationDestination(for: Goal.self) { GoalDetailView(goal: $0).id($0.persistentModelID) }
            // With the Backlog's actions, which the detail shows only while
            // they apply: a task captured into a goal can be completed or
            // deleted from here, and a done one reopened.
            .navigationDestination(for: Todo.self) {
                TodoDetailView(todo: $0, showsBacklogActions: true).id($0.persistentModelID)
            }
            .navigationDestination(for: GoalPeriodKey.self) { GoalPeriodView(key: $0) }
    }
}
