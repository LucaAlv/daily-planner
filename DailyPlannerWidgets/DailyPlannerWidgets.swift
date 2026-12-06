import AppIntents
import SwiftUI
import WidgetKit

@main
struct DailyPlannerWidgets: WidgetBundle {
    var body: some Widget {
        OpenBacklogControl()
        OpenEveningSessionControl()
        BacklogShortcutWidget()
    }
}

/// A static shortcut needs no scheduled refreshes or shared task data.
private struct BacklogShortcutEntry: TimelineEntry {
    let date: Date
}

private struct BacklogShortcutProvider: TimelineProvider {
    func placeholder(in context: Context) -> BacklogShortcutEntry {
        BacklogShortcutEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (BacklogShortcutEntry) -> Void) {
        completion(BacklogShortcutEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BacklogShortcutEntry>) -> Void) {
        completion(Timeline(entries: [BacklogShortcutEntry(date: .now)], policy: .never))
    }
}

struct BacklogShortcutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: "de.lucaveh.DailyPlanner.BacklogShortcut",
            provider: BacklogShortcutProvider()
        ) { _ in
            Image(systemName: "tray")
                .font(.title)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .containerBackground(for: .widget) {
                    AccessoryWidgetBackground()
                }
                .widgetURL(URL(string: "dailyplanner://backlog"))
                .accessibilityLabel("Open Backlog")
        }
        .configurationDisplayName("Open Backlog")
        .description("Opens Daily Planner on the Backlog.")
        .supportedFamilies([.accessoryCircular])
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

/// A button for the Lock Screen's bottom corners, Control Center and the
/// Action button that opens the app on the evening session: Plan on the
/// standard day, review first, as the Open Evening Session shortcut does.
struct OpenEveningSessionControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "de.lucaveh.DailyPlanner.OpenEveningSession") {
            ControlWidgetButton(action: OpenEveningSessionControlIntent()) {
                Label("Evening Session", systemImage: "moon.stars")
            }
        }
        .displayName("Open Evening Session")
        .description("Opens Daily Planner on the evening session.")
    }
}
