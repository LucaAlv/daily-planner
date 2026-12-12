import AppIntents
import Foundation

/// Ticks a task off (`PlannerActions.completeTask`): an open block on the
/// Timeline's today is marked done, a backlog task is completed, and one
/// planned on a later day is refused, as later days have no checkbox. Runs
/// in the background; waits for the store's first import after launch, as
/// every write does. Asks for no confirmation: a tick is undone in the app
/// (untick the block, or Reopen in Recently Completed).
struct CompleteTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Complete Task"
    static let description = IntentDescription(
        "Ticks off a task planned for today in Daily Planner, or completes one from your backlog."
    )
    #if os(iOS)
    // Its task picker and dialog say task titles: not from a locked iPhone.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    #endif
    // No `supportedModes`: it runs in the background, and `IntentModes` is
    // macOS 26+ while the Mac target is macOS 15.

    @Parameter(title: "Task", requestValueDialog: "Which task?")
    var task: TodoEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Complete \(\.$task)")
    }

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // The write is the last step: a retried `perform` repeats nothing else.
        let completed = try await actions.completeTask(id: task.id)
        return .result(dialog: IntentDialog(completed.spokenConfirmation()))
    }
}
