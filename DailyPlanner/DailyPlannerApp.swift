import SwiftData
import SwiftUI

@main
struct DailyPlannerApp: App {
    let container: ModelContainer
    @State private var clock = DayClock()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let schema = Schema([Todo.self, ChecklistItem.self, Block.self, DayReview.self])
        // Local-only until the Apple Developer account exists; then switch to
        // `.automatic` and add the iCloud/CloudKit entitlements.
        let config = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        do {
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
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(clock)
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            // A suspended app misses the day-changed notification, so re-check
            // the date whenever it comes back (e.g. the next morning).
            if phase == .active { clock.refresh() }
        }
    }
}
