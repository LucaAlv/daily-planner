import AppIntents
import SwiftUI
import WidgetKit

@main
struct DailyPlannerWidgets: WidgetBundle {
    var body: some Widget {
        OpenBacklogControl()
    }
}

/// A button for the Lock Screen's bottom corners, Control Center and the
/// Action button that opens the app on the Backlog.
struct OpenBacklogControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "de.lucaveh.DailyPlanner.OpenBacklog") {
            ControlWidgetButton(action: OpenBacklogIntent()) {
                Label("Backlog", systemImage: "tray")
            }
        }
        .displayName("Open Backlog")
        .description("Opens Daily Planner on the Backlog.")
    }
}
