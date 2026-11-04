import SwiftData
import SwiftUI

@main
struct DailyPlannerApp: App {
    let container: ModelContainer
    @State private var clock = DayClock()
    @State private var calendarEvents = CalendarEventStore()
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
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(DebugSeed.launchArgument) {
            do {
                try DebugSeed.seedTodayIfEmpty(in: container.mainContext, now: .now)
            } catch {
                print("Debug seed failed: \(error)")
            }
        }
        if ProcessInfo.processInfo.arguments.contains(DebugSeed.eventsArgument) {
            _calendarEvents = State(initialValue: CalendarEventStore(fixedEvents: DebugSeed.events(now: .now)))
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(clock)
                .environment(calendarEvents)
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            // A suspended app misses the day-changed notification, so re-check
            // the date whenever it comes back (e.g. the next morning).
            if phase == .active {
                clock.refresh()
                calendarEvents.refresh()
            }
        }
    }
}
