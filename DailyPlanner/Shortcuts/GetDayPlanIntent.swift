import AppIntents
import Foundation

/// Lists a day's plan as the Timeline shows it, with Plan's free time
/// (`PlannerActions.dayPlan(on:)`). Runs in the background.
struct GetDayPlanIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Day Plan"
    static let description = IntentDescription(
        "Returns the blocks planned on a day in Daily Planner, and says how much free time is left."
    )
    #if os(iOS)
    // Task titles are private: not from a locked iPhone.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    #endif
    // No `supportedModes`: it runs in the background, and `IntentModes` is
    // macOS 26+ while the Mac target is macOS 15.

    @Parameter(title: "Day", description: "Today's plan when empty.", kind: .date)
    var day: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Get the plan for \(\.$day)")
    }

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[PlanItemEntity]> & ProvidesDialog {
        // The calendar date picked; with none, the Timeline's today.
        let plan = try actions.dayPlan(on: day.map { CalendarDay($0) })
        return .result(value: plan.items.map(PlanItemEntity.init), dialog: IntentDialog(plan.spokenSummary))
    }
}
