import SwiftUI

/// The weekly session's first page: every goal left open from a week before
/// the planned one, oldest week first, then those of a month before the
/// planned week's, under the result line ("2 of 3 goals achieved · 11 tasks
/// done"). Each goal ends as Achieved, Continue (into the planned week or its
/// month) or Back to its parent; Drop is in its menu. The choices live in `PlanView` until
/// Next or Skip applies them (`WeeklySession.close`).
struct CloseWeekPage: View {
    /// The open goals to close: weeks, then months, oldest first.
    let goals: [Goal]
    /// The goals this session already closed, for the page after Back.
    let closed: [Goal]
    /// Every goal of the weeks being closed, for the result line: the ones
    /// above and any closed before the session (`WeeklySession.goalsInResult`).
    let reviewed: [Goal]
    /// `Goal.continuedIDs(among:)` of every goal, for the result line.
    let continuedIDs: Set<UUID>
    let closing: WeekClosing
    let planningDay: PlanningDay
    let onChoose: (Goal.Outcome, Goal) -> Void

    var body: some View {
        if goals.isEmpty {
            ContentUnavailableView {
                Label("Week Closed", systemImage: "checkmark.circle")
            } description: {
                Text(closed.isEmpty ? "No goal is waiting to be closed." : WeekResult(goals: reviewed, continuedIDs: continuedIDs).line)
            }
        } else {
            List {
                Section {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(WeekResult(goals: reviewed, closing: closing, continuedIDs: continuedIDs).line)
                            .font(CloseWeekStyle.resultFont)
                        Text(hint)
                            .font(CloseWeekStyle.hintFont)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, GoalStyle.rowVerticalPadding)
                    .accessibilityElement(children: .combine)
                }
                ForEach(periods, id: \.id) { period in
                    Section(period.label) {
                        ForEach(period.goals) { goal in
                            CloseGoalRow(goal: goal, choice: closing.choice(for: goal)) { onChoose($0, goal) }
                        }
                    }
                }
            }
        }
    }

    private var hint: String {
        let then = goals.contains { $0.horizon == .month } ? "into the next week or month" : "next week"
        return "Say how each goal ended. One that isn't finished can continue \(then)."
    }

    /// The goals by their week or month, in the order given: "16 – 22 Nov",
    /// "October 2026".
    private var periods: [(id: String, label: String, goals: [Goal])] {
        var result: [(id: String, label: String, goals: [Goal])] = []
        for goal in goals {
            guard let period = goal.period(planningDay: planningDay) else { continue }
            let id = "\(goal.horizon.rawValue)-\(period.lowerBound.number)"
            if let last = result.indices.last, result[last].id == id {
                result[last].goals.append(goal)
            } else {
                result.append((id, GoalPeriod.label(for: period, horizon: goal.horizon), [goal]))
            }
        }
        return result
    }
}

/// One goal on Close the Week: its title and count over the progress bar,
/// then the outcome chips, in the review rows' language. Picking another chip
/// replaces the choice; there's no clearing it, since every goal needs one.
private struct CloseGoalRow: View {
    let goal: Goal
    let choice: Goal.Outcome?
    let onChoose: (Goal.Outcome) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let progress = goal.progress
        VStack(alignment: .leading, spacing: GoalStyle.rowSpacing) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: GoalStyle.captionSpacing) {
                    Text(goal.title)
                        .font(GoalStyle.titleFont)
                        .lineLimit(2)
                    if let parent = goal.parent {
                        Text(parent.title)
                            .font(GoalStyle.captionFont)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(progress.label)
                    .font(GoalStyle.countFont)
                    .foregroundStyle(.secondary)
                    .fixedSize()
                menu
            }
            GoalProgressBar(progress: progress)
            chips
        }
        .padding(.vertical, GoalStyle.rowVerticalPadding)
        .animation(ReviewStyle.choiceAnimation(reduceMotion: reduceMotion), value: choice)
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: choice)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(progress))
        .accessibilityActions {
            Button("Achieved") { onChoose(.achieved) }
            Button("Continue") { onChoose(.continued) }
            if let parent = goal.parent {
                Button("Back to \(parent.title)") { onChoose(.returned) }
            }
            Button("Drop") { onChoose(.dropped) }
        }
    }

    /// Achieved · Continue · Back to "…", plus Drop once it's chosen; stacked
    /// when they don't fit on one line.
    private var chips: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: ReviewStyle.outcomeSpacing) { chipButtons }
            VStack(alignment: .leading, spacing: 0) { chipButtons }
        }
    }

    @ViewBuilder private var chipButtons: some View {
        chip("Achieved", .achieved)
        chip("Continue", .continued)
        if let parent = goal.parent {
            chip("Back to \u{201C}\(parent.title)\u{201D}", .returned)
        }
        if choice == .dropped { chip("Drop", .dropped) }
    }

    private func chip(_ title: String, _ candidate: Goal.Outcome) -> some View {
        Button { onChoose(candidate) } label: {
            Text(title).lineLimit(1)
        }
        .buttonStyle(EstimateChipStyle(isSelected: choice == candidate))
    }

    private var menu: some View {
        Menu {
            Button("Drop", systemImage: "xmark.circle", role: .destructive) { onChoose(.dropped) }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(ReviewStyle.menuFont)
                .frame(width: ReviewStyle.menuSize, height: ReviewStyle.menuSize)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        // A 44 pt target that doesn't make the row's first line taller.
        .padding(.vertical, -Spacing.m)
        .accessibilityHidden(true)
    }

    private func accessibilityLabel(_ progress: GoalProgress) -> String {
        let state = switch choice {
        case .achieved: "Achieved"
        case .continued: "Continue"
        case .returned: "Back to \(goal.parent?.title ?? "its goal")"
        case .dropped: "Drop"
        case nil: "Not decided"
        }
        return "\(goal.title), \(progress.spoken), \(state)"
    }
}

/// Close the Week's own values, built from the tokens.
enum CloseWeekStyle {
    /// The result line: the one figure the page opens with.
    static let resultFont = TypeScale.heading.monospacedDigit()
    static let hintFont = TypeScale.footnote
}

// MARK: - Previews

#if DEBUG
import SwiftData

#Preview("Close the week") {
    let container = SampleGoals.container()
    let goals = try! container.mainContext.fetch(FetchDescriptor<Goal>())
    let next = GoalPeriod.next(
        after: GoalPeriod.week(containing: .today(), planningDay: .default), horizon: .week, planningDay: .default
    )!
    let toClose = WeeklySession.goalsToClose(from: goals, before: next, planningDay: .default)
    NavigationStack {
        CloseWeekPage(
            goals: toClose, closed: [],
            reviewed: WeeklySession.goalsInResult(from: goals, periodsOf: toClose, planningDay: .default),
            continuedIDs: Goal.continuedIDs(among: goals), closing: WeekClosing(), planningDay: .default
        ) { _, _ in }
        .navigationTitle("Close the Week")
    }
    .modelContainer(container)
}
#endif
