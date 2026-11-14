import SwiftData
import SwiftUI

@main
struct DailyPlannerApp: App {
    let container: ModelContainer
    @State private var clock = DayClock()
    @State private var calendarEvents = CalendarEventStore()
    /// No default value: a default would build a second instance whose `init`
    /// task and Mac observer would run too. `init` makes it from a local.
    @State private var reminder: EveningReminder
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let schema = Schema([Todo.self, ChecklistItem.self, Block.self, DayReview.self])
        // Local-only until the Apple Developer account exists; then switch to
        // `.automatic` and add the iCloud/CloudKit entitlements.
        do {
            #if os(macOS)
            // The Mac app is unsandboxed, so the default URL is the shared
            // ~/Library/Application Support/default.store that other apps use too.
            let directory = URL.applicationSupportDirectory
                .appending(path: "de.lucaveh.DailyPlanner", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let config = ModelConfiguration(
                schema: schema,
                url: directory.appending(path: "DailyPlanner.store"),
                cloudKitDatabase: .none
            )
            #else
            let config = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
            #endif
            container = try ModelContainer(for: schema, configurations: config)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
        // The notification center's delegate is set here, before launch
        // finishes, so a tap that launches the app is delivered.
        let service = EveningReminder()
        service.installAsDelegate()
        #if os(macOS)
        service.openMainWindowIfNone = { NewTaskCommands.openMainWindowIfNone() }
        #endif
        _reminder = State(initialValue: service)
        #if DEBUG
        // `-eveningReminderTest N` schedules one extra, one-off reminder N
        // seconds after launch (it needs notifications allowed, so turn
        // Daily reminder on first), with the daily one's category and text,
        // so delivery and taps can be checked without moving the evening
        // start. `-eveningReminderReset` removes pending and delivered
        // requests at launch: reinstalling doesn't reset a Mac.
        if ProcessInfo.processInfo.arguments.contains("-eveningReminderReset") {
            service.removeAllRequests()
        }
        let reminderTestSeconds = UserDefaults.standard.integer(forKey: "eveningReminderTest")
        if ProcessInfo.processInfo.arguments.contains("-eveningReminderTest") {
            service.scheduleTestReminder(inSeconds: reminderTestSeconds)
        }
        // `-clockOffsetDays N` shifts the app's clock by N days, so a planned
        // day can become yesterday for testing the morning gate;
        // `-clockOffsetMinutes M` shifts it by minutes too, so the evening
        // start can be checked in the morning. One clock for both.
        let offsetDays = UserDefaults.standard.integer(forKey: "clockOffsetDays")
        let offsetMinutes = UserDefaults.standard.integer(forKey: "clockOffsetMinutes")
        if offsetDays != 0 || offsetMinutes != 0 {
            _clock = State(initialValue: DayClock(now: {
                let calendar = Calendar.current
                let shifted = calendar.date(byAdding: .day, value: offsetDays, to: .now)!
                return calendar.date(byAdding: .minute, value: offsetMinutes, to: shifted)!
            }))
        }
        if ProcessInfo.processInfo.arguments.contains(SampleEvents.launchArgument) {
            _calendarEvents = State(initialValue: CalendarEventStore(fixedEvents: SampleEvents.events(now: .now)))
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(clock)
                .environment(calendarEvents)
                .environment(reminder)
        }
        .modelContainer(container)
        .commands { NewTaskCommands() }
        .onChange(of: scenePhase) { _, phase in
            // A suspended app misses the day-changed notification, so re-check
            // the date whenever it comes back (e.g. the next morning).
            if phase == .active {
                clock.refresh()
                #if !os(macOS)
                // The Mac's store and reminder refresh themselves on activation.
                calendarEvents.refresh()
                reminder.refresh()
                #endif
            }
        }
        #if os(macOS)
        // iPhone and iPad open it from Today's toolbar instead.
        Settings {
            SettingsView()
                .frame(width: 460)
                .environment(calendarEvents)
                .environment(reminder)
                // Tells the main windows when it closes, so a new evening
                // start applies.
                .background(SettingsCloseReader())
        }
        #endif
    }
}
