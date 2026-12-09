import AppIntents
import Foundation

/// Plans a backlog task on a day, at a time or anytime
/// (`PlannerActions.planTask`). Runs in the background; waits for the
/// store's first import after launch, as every write does. Asks for the
/// length when there's no estimate, and never makes one up: the estimate
/// counts toward estimate accuracy.
struct PlanTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Plan Task"
    static let description = IntentDescription(
        "Plans a task from your Daily Planner backlog on a day, at a time or anytime."
    )
    #if os(iOS)
    // Its task picker and dialog say backlog titles: not from a locked iPhone.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    #endif
    // No `supportedModes`: it runs in the background, and `IntentModes` is
    // macOS 26+ while the Mac target is macOS 15.

    @Parameter(title: "Task", requestValueDialog: "Which task?")
    var task: TodoEntity

    @Parameter(title: "Day", description: "Today before the evening starts, tomorrow from then, when empty.", kind: .date)
    var day: Date?

    @Parameter(title: "Start", description: "Anytime on the day when empty.", kind: .dateTime)
    var start: Date?

    @Parameter(title: "Minutes", description: "The task's estimate when empty.", inclusiveRange: (1, 1440))
    var minutes: Int?

    static var parameterSummary: some ParameterSummary {
        Summary("Plan \(\.$task)") {
            \.$day
            \.$start
            \.$minutes
        }
    }

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<PlanItemEntity> & ProvidesDialog {
        let placement = try actions.placement(day: day, start: start)
        let item: PlanItemInfo
        do {
            item = try await actions.planTask(
                id: task.id, on: placement.day, startMinute: placement.startMinute, minutes: minutes
            )
        } catch PlannerError.needsMinutes {
            // Asked inline, not by restarting `perform`; checked again.
            let answer: Int? = try await $minutes.requestValue("How many minutes will it take?")
            item = try await actions.planTask(
                id: task.id, on: placement.day, startMinute: placement.startMinute, minutes: answer
            )
        }
        return .result(value: PlanItemEntity(item), dialog: IntentDialog(item.spokenConfirmation()))
    }
}
