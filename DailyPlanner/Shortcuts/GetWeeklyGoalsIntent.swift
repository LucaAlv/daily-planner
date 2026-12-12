import AppIntents
import Foundation

/// The open weekly goals, each with its progress, this week's first: Get
/// Goals for the week horizon, with nothing to fill in. It's what "How are my goals" runs. An
/// App Shortcut can't preset Get Goals' `horizon`: the App Intents metadata
/// keeps only the intent's type, so Siri would run it for every horizon.
/// Runs in the background.
struct GetWeeklyGoalsIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Weekly Goals"
    static let description = IntentDescription(
        "Returns your open weekly Daily Planner goals, this week's first, and says how far each one is."
    )
    #if os(iOS)
    // Goal titles are private: not from a locked iPhone.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    #endif
    // No `supportedModes`: it runs in the background, and `IntentModes` is
    // macOS 26+ while the Mac target is macOS 15.

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[GoalEntity]> & ProvidesDialog {
        let page = try actions.goals(horizon: .week, includeClosed: false)
        return .result(value: page.goals.map(GoalEntity.init), dialog: IntentDialog(page.spokenSummary))
    }
}
