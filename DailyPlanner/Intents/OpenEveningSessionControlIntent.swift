#if os(iOS)
import AppIntents

/// Opens the app on the evening session: the Control Center, Lock Screen and
/// Action button control (`OpenEveningSessionControl`). It exists next to
/// `OpenEveningSessionIntent` because that one reaches `EveningReminder`,
/// which the widget extension can't compile. Compiled into the app and the
/// extension; it runs in the app, which it brings forward first, and only
/// records the request: `RootView` takes it and calls
/// `EveningReminder.openSession(from: .control)`, as the intent does.
struct OpenEveningSessionControlIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Evening Session"
    static let description = IntentDescription("Opens Daily Planner on the evening session.")
    static let supportedModes: IntentModes = .foreground
    /// Shortcuts already lists `OpenEveningSessionIntent` under this name.
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        ScreenRequest.shared.open(.eveningSession)
        return .result()
    }
}
#endif
