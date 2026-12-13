import AppIntents
import Foundation

/// Adds a task to the end of the backlog, with its notes and its goal in the
/// same save (`PlannerActions.addTask`); a closed goal is refused. Runs in the
/// background; waits for the store's first import after launch, as every
/// write does.
struct AddTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Task"
    static let description = IntentDescription("Adds a task to the end of your Daily Planner backlog.")
    #if os(iOS)
    // Its goal picker and dialog say goal titles: not from a locked iPhone.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    #endif
    // No `supportedModes`: it runs in the background, and `IntentModes` is
    // macOS 26+ while the Mac target is macOS 15.

    @Parameter(title: "Title", requestValueDialog: "What's the task?")
    var title: String

    @Parameter(title: "Estimate (minutes)", inclusiveRange: (1, 1440))
    var estimateMinutes: Int?

    @Parameter(title: "Notes", inputOptions: String.IntentInputOptions(multiline: true))
    var notes: String?

    @Parameter(title: "Goal", description: "An open goal to put it under.")
    var goal: GoalEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$title) to the backlog") {
            \.$estimateMinutes
            \.$notes
            \.$goal
        }
    }

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<TodoEntity> & ProvidesDialog {
        do {
            let task = try await actions.addTask(
                title: title, estimateMinutes: estimateMinutes, notes: notes, goalID: goal?.id
            )
            let dialog: IntentDialog = if let goal = task.goal {
                "Added “\(task.title)” to your backlog, under “\(goal.title)”."
            } else {
                "Added “\(task.title)” to your backlog."
            }
            return .result(value: TodoEntity(task), dialog: dialog)
        } catch PlannerError.blankTitle {
            // Siri asks again rather than failing.
            throw $title.needsValueError("What's the task?")
        }
    }
}
