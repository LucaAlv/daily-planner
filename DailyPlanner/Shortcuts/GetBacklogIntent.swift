import AppIntents
import Foundation

/// Lists the backlog as planning does: the tasks marked for a day first, then
/// the rest in backlog order (`PlannerActions.backlog(limit:)`). Runs in the
/// background.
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

    static var parameterSummary: some ParameterSummary {
        Summary("Get the backlog") { \.$limit }
    }

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[TodoEntity]> & ProvidesDialog {
        let tasks = try actions.backlog(limit: limit).map(TodoEntity.init)
        return .result(value: tasks, dialog: Self.dialog(for: tasks.map(\.title)))
    }

    /// Names five at most: Siri reads it aloud.
    private static func dialog(for titles: [String]) -> IntentDialog {
        let count = titles.count
        let named = ListFormatter.localizedString(byJoining: Array(titles.prefix(5)))
        return switch count {
        case 0: "Your backlog is empty."
        case 1: "1 task in your backlog: \(named)."
        case 2...5: "\(count) tasks in your backlog: \(named)."
        default: "\(count) tasks in your backlog, starting with \(named)."
        }
    }
}
