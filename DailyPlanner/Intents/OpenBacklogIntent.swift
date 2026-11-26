#if os(iOS)
import AppIntents

/// Opens the app on the Backlog: the Lock Screen and Control Center button
/// (`OpenBacklogControl`). Compiled into the app and the widget extension;
/// it runs in the app, which it brings forward first.
struct OpenBacklogIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Backlog"
    static let description = IntentDescription("Opens Daily Planner on the Backlog.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        ScreenRequest.shared.open(.backlog)
        return .result()
    }
}
#endif
