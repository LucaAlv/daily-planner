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
        let continued = Goal.continuedIDs(among: goals)
        List {
            if let record {
                Section {
                    ForEach(record.goals) { goal in
                        NavigationLink(value: goal) { GoalRow(goal: goal, continuedIDs: continued) }
                            .stackLinkRow()
                    }
                } header: {
                    Text(record.result(continuedIDs: continued).line)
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
    /// `Goal.continuedIDs(among:)` of the list the row is in.
    let continuedIDs: Set<UUID>

    var body: some View {
        let result = record.result(continuedIDs: continuedIDs)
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
    func goalDestinations() -> some View { modifier(GoalDestinations()) }

    /// For every `NavigationLink(value:)` row of a list that `goalDestinations`
    /// leads on from. On the Mac (seen on macOS 26.6) such a row breaks the
    /// stack: Back or `dismiss()` from a later screen pops it and then adds
    /// the rest of the path again, so `[1, 2]` becomes `[1, 1]`. A one-file
    /// app does it too. Without the row's selection it doesn't happen; on the
    /// `List` the modifier has no effect. No test can hold this, since the
    /// test bundle has no views.
    func stackLinkRow() -> some View {
        #if os(macOS)
        selectionDisabled()
        #else
        self
        #endif
    }
}

private struct GoalDestinations: ViewModifier {
    /// A goal opens tasks, other goals and weeks over itself.
    @State private var screens = ScreenOrder()

    func body(content: Content) -> some View {
        content
            .navigationDestination(for: Goal.self) { goal in
                WhileStored(goal) { GoalDetailView(goal: goal).id(goal.persistentModelID) }
                    .environment(screens)
            }
            // With the Backlog's actions, which the detail shows only while
            // they apply: a task captured into a goal can be completed or
            // deleted from here, and a done one reopened.
            .navigationDestination(for: Todo.self) { todo in
                WhileStored(todo) {
                    TodoDetailView(todo: todo, showsBacklogActions: true).id(todo.persistentModelID)
                }
                .environment(screens)
            }
            .navigationDestination(for: GoalPeriodKey.self) { key in
                GoalPeriodView(key: key)
                    .countsAsScreen()
                    .environment(screens)
            }
    }
}
