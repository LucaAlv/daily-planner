import SwiftUI

/// The backlog on the Plan tab: rows to drag onto the planned day's timeline, in the
/// Backlog tab's order. Capture and reordering stay in that tab, and rows don't
/// open the task, since that would push over the planning view.
struct PlanBacklogList: View {
    let backlog: [Todo]
    /// "Add to Today" or "Add to Tomorrow".
    let addTitle: String
    /// A row's drag began. Can run twice for one drag (iPad does).
    var onDragStart: (Todo) -> Void
    /// The way to plan a task without dragging it.
    var onAdd: (Todo) -> Void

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
                    #if os(macOS)
                    // A long press is the drag on iOS.
                    .contextMenu {
                        Button(addTitle) { onAdd(todo) }
                    }
                    #endif
            }
        }
    }
}
