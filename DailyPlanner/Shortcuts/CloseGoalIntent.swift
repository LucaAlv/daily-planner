import AppIntents
import Foundation

/// Closes a goal as the Goal screen does (`PlannerActions.closeGoal`):
/// achieved, continued into this or the next week or month, its work handed
/// back to its parent, or dropped. Asks first, naming where the open tasks
/// go; what changes before the write (sync) is refused rather than applied.
/// Runs in the background; waits for the store's first import after launch,
/// as every write does.
struct CloseGoalIntent: AppIntent {
    static let title: LocalizedStringResource = "Close Goal"
    static let description = IntentDescription(
        "Closes a Daily Planner goal as achieved, continued, back to its parent or dropped, after asking."
    )
    #if os(iOS)
    // Its picker and dialogs say goal titles: not from a locked iPhone.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    #endif
    // No `supportedModes`: it runs in the background, and `IntentModes` is
    // macOS 26+ while the Mac target is macOS 15.

    @Parameter(title: "Goal", requestValueDialog: "Which goal?")
    var goal: GoalEntity

    @Parameter(title: "Outcome", requestValueDialog: "How did it go?")
    var outcome: GoalCloseOutcome

    static var parameterSummary: some ParameterSummary {
        Summary("Close \(\.$goal) as \(\.$outcome)")
    }

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<GoalEntity> & ProvidesDialog {
        let preview = try actions.closePreview(goalID: goal.id, outcome: outcome)
        // A close whose save failed was already confirmed: it's saved again.
        if !preview.isPending {
            // A cancel throws, and nothing is written.
            try await requestConfirmation(dialog: IntentDialog(preview.spokenQuestion()))
        }
        // The write is the last step: a retried `perform` asks again first.
        let closed = try await actions.closeGoal(preview)
        return .result(value: GoalEntity(closed), dialog: IntentDialog(preview.spokenResult()))
    }
}
