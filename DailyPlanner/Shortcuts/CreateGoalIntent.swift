import AppIntents
import Foundation

/// Creates a goal for a week New Goal offers (this week or next), a month
/// (this one or the next two) or a project, as New Goal does
/// (`PlannerActions.createGoal`). With no period, it's for the one holding
/// the standard day: on the planning-day evening, the week being planned.
/// Doesn't plan the week: a weekly session due stays due, and lists the goal
/// as made for it ahead. Runs in the background; waits for the store's first
/// import after launch, as every write does.
struct CreateGoalIntent: AppIntent {
    static let title: LocalizedStringResource = "Create Goal"
    static let description = IntentDescription(
        "Creates a Daily Planner goal for a week, a month or a project, optionally under a longer goal."
    )
    #if os(iOS)
    // Its parent picker and dialog say goal titles: not from a locked iPhone.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    #endif
    // No `supportedModes`: it runs in the background, and `IntentModes` is
    // macOS 26+ while the Mac target is macOS 15.

    @Parameter(title: "Title", requestValueDialog: "What's the goal?")
    var title: String

    @Parameter(title: "Horizon", requestValueDialog: "Is it for a week, a month or a project?")
    var horizon: Horizon

    @Parameter(
        title: "Period", description: "Any day of the week or month. When empty, the one holding today, or tomorrow from the evening start.",
        kind: .date
    )
    var period: Date?

    @Parameter(title: "Parent", description: "A longer goal to put it under.")
    var parent: GoalEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Create the \(\.$horizon) goal \(\.$title)") {
            \.$period
            \.$parent
        }
    }

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<GoalEntity> & ProvidesDialog {
        let goal: GoalInfo
        do {
            goal = try await actions.createGoal(
                title: title, horizon: horizon, period: period.map { CalendarDay($0) }, parentID: parent?.id
            )
        } catch PlannerError.blankGoalTitle {
            // Siri asks again rather than failing.
            throw $title.needsValueError("What's the goal?")
        }
        let dialog: IntentDialog = if let start = goal.periodStart, let end = goal.periodEnd {
            "Created “\(goal.title)” for \(GoalPeriod.label(for: start..<end.next, horizon: goal.horizon))."
        } else {
            "Created the project “\(goal.title)”."
        }
        return .result(value: GoalEntity(goal), dialog: dialog)
    }
}
