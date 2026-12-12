import AppIntents
import Foundation

/// Lists the days the evening review still has to see, as the evening
/// session does: past days with a block left unreviewed, and today from the
/// evening start (`PlannerActions.unreviewedDays`). Read-only: the review
/// itself stays in the app. Runs in the background.
struct GetUnreviewedDaysIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Unreviewed Days"
    static let description = IntentDescription(
        "Returns the days your Daily Planner evening review still has to look at, oldest first."
    )
    #if os(iOS)
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    #endif
    // No `supportedModes`: it runs in the background, and `IntentModes` is
    // macOS 26+ while the Mac target is macOS 15.

    static var parameterSummary: some ParameterSummary {
        Summary("Get the unreviewed days")
    }

    @Dependency private var actions: PlannerActions

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[Date]> & ProvidesDialog {
        let days = try actions.unreviewedDays()
        let names = ListFormatter.localizedString(byJoining: days.map { SpokenDay.name($0) })
        let dialog: IntentDialog = switch days.count {
        case 0: "Every day is reviewed."
        case 1: "1 day to review: \(names)."
        default: "\(days.count) days to review: \(names)."
        }
        return .result(value: days.map { $0.start(in: .current) }, dialog: dialog)
    }
}
