import AppIntents
import Foundation

/// Lists the backlog as planning does: the tasks marked for a day first, then
/// the rest in backlog order (`PlannerActions.backlog(limit:goalID:)`); with
/// a goal, only that open goal's own tasks. Runs in the background.
struct GetBacklogIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Backlog"
    static let description = IntentDescription(
        "Returns the tasks in your Daily Planner backlog, those marked for a day first."
    )
    #if os(iOS)
    // Task titles are private: not from a locked iPhone.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    #endif
    // No `supportedModes`: it runs in the background, and `IntentModes` is
    // macOS 26+ while the Mac target is macOS 15.

    @Parameter(title: "Limit", description: "How many tasks to return at most. All when empty.", inclusiveRange: (1, 1000))
    var limit: Int?

    @Parameter(title: "Goal", description: "Only this goal's own tasks. Every task when empty.")
    var goal: GoalEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Get the backlog") {
            \.$goal
            \.$limit
        }
    }

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[TodoEntity]> & ProvidesDialog {
        let page = try actions.backlog(limit: limit, goalID: goal?.id)
        return .result(value: page.tasks.map(TodoEntity.init), dialog: IntentDialog(page.spokenSummary))
    }
}
