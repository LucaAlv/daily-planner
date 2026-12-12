import AppIntents
import Foundation

/// Lists goals as the Goals tab groups them: this week's and this month's
/// open goals, then projects, those still to come and those left open from
/// earlier; closed ones last when asked for (`PlannerActions.goals`). Siri
/// says each with its progress. Runs in the background.
struct GetGoalsIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Goals"
    static let description = IntentDescription(
        "Returns your Daily Planner goals, current ones first, and says how far each one is."
    )
    #if os(iOS)
    // Goal titles are private: not from a locked iPhone.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    #endif
    // No `supportedModes`: it runs in the background, and `IntentModes` is
    // macOS 26+ while the Mac target is macOS 15.

    @Parameter(title: "Horizon", description: "Every horizon when empty.")
    var horizon: Horizon?

    @Parameter(title: "Include Closed", description: "Also return achieved, continued and dropped goals.", default: false)
    var includeClosed: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Get \(\.$horizon) goals") { \.$includeClosed }
    }

    init() {}

    /// For the App Shortcut, which asks about the week's goals.
    init(horizon: Horizon) {
        self.horizon = horizon
    }

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[GoalEntity]> & ProvidesDialog {
        let page = try actions.goals(horizon: horizon, includeClosed: includeClosed)
        return .result(value: page.goals.map(GoalEntity.init), dialog: IntentDialog(page.spokenSummary))
    }
}
