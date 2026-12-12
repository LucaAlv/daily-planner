import AppIntents

// App target only, unlike `Intents/` (which the widget extension compiles
// too): the intent reaches the app's `EveningReminder`, which the extension
// doesn't have.

/// Opens the evening session from Shortcuts (an automation, too), Siri or the
/// Action button, exactly as tapping the evening reminder does: both go
/// through `EveningReminder.openSession(from:)`, as the Evening Session
/// control does (`OpenEveningSessionControlIntent`).
struct OpenEveningSessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Evening Session"
    static let description = IntentDescription("Opens Daily Planner on the evening session.")
    #if os(iOS)
    static let supportedModes: IntentModes = .foreground
    #else
    // `IntentModes` is macOS 26+, and the Mac target is macOS 15.
    static let openAppWhenRun = true
    #endif

    /// Registered by `EveningReminder`'s `init`, in `DailyPlannerApp.init`.
    @Dependency private var reminder: EveningReminder

    @MainActor
    func perform() async throws -> some IntentResult {
        reminder.openSession(from: .intent)
        return .result()
    }
}

/// The app's App Shortcuts: listed in Shortcuts without setup, spoken to
/// Siri, and offered for the Action button.
struct DailyPlannerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenEveningSessionIntent(),
            phrases: [
                "Open the evening session in \(.applicationName)",
                "Start my evening session in \(.applicationName)",
                "Open my evening session in \(.applicationName)",
            ],
            shortTitle: "Evening Session",
            systemImageName: "moon.stars"
        )
        // Siri asks for the title (`AddTaskIntent.title`'s dialog).
        AppShortcut(
            intent: AddTaskIntent(),
            phrases: [
                "Add a task in \(.applicationName)",
                "Add to my backlog in \(.applicationName)",
            ],
            shortTitle: "Add Task",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: GetDayPlanIntent(),
            phrases: [
                "What's on my plan in \(.applicationName)",
                "What's planned today in \(.applicationName)",
            ],
            shortTitle: "Day Plan",
            systemImageName: "calendar.day.timeline.left"
        )
        // The task phrases match the names `TodoEntity`'s suggested entities
        // give, kept current by `ShortcutParametersUpdater`. Without a task,
        // Siri asks (`task`'s dialog). Plan Task plans on the standard day,
        // anytime.
        AppShortcut(
            intent: PlanTaskIntent(),
            phrases: [
                "Plan \(\.$task) in \(.applicationName)",
                "Plan a task in \(.applicationName)",
            ],
            shortTitle: "Plan Task",
            systemImageName: "calendar.badge.plus"
        )
        AppShortcut(
            intent: CompleteTaskIntent(),
            phrases: [
                "Complete \(\.$task) in \(.applicationName)",
                "Tick off \(\.$task) in \(.applicationName)",
                "Complete a task in \(.applicationName)",
            ],
            shortTitle: "Complete Task",
            systemImageName: "checkmark.circle"
        )
        // The goal week's goals, each with its progress.
        AppShortcut(
            intent: GetGoalsIntent(horizon: .week),
            phrases: [
                "How are my goals in \(.applicationName)",
                "How are my weekly goals in \(.applicationName)",
            ],
            shortTitle: "Goals",
            systemImageName: "target"
        )
    }
}
