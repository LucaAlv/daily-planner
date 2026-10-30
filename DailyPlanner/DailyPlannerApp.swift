import SwiftData
import SwiftUI

@main
struct DailyPlannerApp: App {
    let container: ModelContainer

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
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
