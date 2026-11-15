import SwiftUI

/// The backlog on the Plan tab: rows to drag onto the planned day's timeline
/// or its Anytime strip, in the Backlog tab's order. Capture and reordering
/// stay in that tab, and rows don't open the task, since that would push over
/// the planning view.
struct PlanBacklogList: View {
    let backlog: [Todo]
    /// "Today" or "Tomorrow", for "Add to Today" and "Add to Today (Anytime)".
    let dayName: String
    /// A row's drag began. Can run twice for one drag (iPad does).
    var onDragStart: (Todo) -> Void
    /// The ways to plan a task without dragging it: after the day's last
    /// block, or anytime on the day.
    var onAdd: (Todo) -> Void
    var onAddAnytime: (Todo) -> Void

    private var addTitle: String { "Add to \(dayName)" }
    private var addAnytimeTitle: String { "Add to \(dayName) (Anytime)" }

    var body: some View {
        if backlog.isEmpty {
            ContentUnavailableView(
                "Backlog Empty", systemImage: "tray",
                description: Text("Capture tasks in the Backlog tab.")
            )
        } else {
            List(backlog) { todo in
                BacklogRow(todo: todo)
                    .contentShape(Rectangle())
                    .onDrag {
                        onDragStart(todo)
                        let provider = NSItemProvider()
                        provider.register(PlanDragItem(todoID: todo.id))
                        return provider
                    } preview: {
                        BacklogRow(todo: todo)
                            .frame(width: PlanStyle.dragPreviewWidth)
                            .padding(PlanStyle.dragPreviewPadding)
                            .background(.background, in: TimelineStyle.shape)
                    }
                    .accessibilityAction(named: addTitle) { onAdd(todo) }
                    .accessibilityAction(named: addAnytimeTitle) { onAddAnytime(todo) }
                    #if os(macOS)
                    // A long press is the drag on iOS.
                    .contextMenu {
                        Button(addTitle) { onAdd(todo) }
                        Button(addAnytimeTitle) { onAddAnytime(todo) }
                    }
                    #endif
            }
        }
    }
}
