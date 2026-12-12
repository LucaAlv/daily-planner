import AppIntents
import Foundation

/// Puts an open task under an open goal, or under none
/// (`PlannerActions.setTaskGoal`). Runs in the background; waits for the
/// store's first import after launch, as every write does. Asks for no
/// confirmation: the goal is changed back in the app.
struct SetTaskGoalIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Task Goal"
    static let description = IntentDescription(
        "Puts a Daily Planner task under a goal, or takes it out of its goal when the goal is empty."
    )
    #if os(iOS)
    // Its pickers and dialog say task and goal titles: not from a locked iPhone.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    #endif
    // No `supportedModes`: it runs in the background, and `IntentModes` is
    // macOS 26+ while the Mac target is macOS 15.

    @Parameter(title: "Task", requestValueDialog: "Which task?")
    var task: TodoEntity

    @Parameter(title: "Goal", description: "No goal when empty.")
    var goal: GoalEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Put \(\.$task) under \(\.$goal)")
    }

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<TodoEntity> & ProvidesDialog {
        // The write is the last step: a retried `perform` repeats nothing else.
        let set = try await actions.setTaskGoal(taskID: task.id, goalID: goal?.id)
        let dialog: IntentDialog = if let goal = set.goal {
            "“\(set.title)” is under “\(goal.title)”."
        } else {
            "“\(set.title)” has no goal."
        }
        return .result(value: TodoEntity(set), dialog: dialog)
    }
}
