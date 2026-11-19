import SwiftData
import SwiftUI

/// The Backlog with no tasks to plan. Before the first task it says what the
/// list is for and how capture works; once tasks have come and gone it only
/// says the list is clear, since the reader knows the rest.
struct BacklogEmptyState: View {
    @Query(FirstRun.anyTodo) private var anyTodo: [Todo]

    var body: some View {
        if anyTodo.isEmpty {
            ContentUnavailableView {
                Label("Start Your Backlog", systemImage: "tray")
            } description: {
                Text("Type a task below and press return. An estimate is optional: tasks get their time when you plan them in the evening.")
            }
        } else {
            ContentUnavailableView {
                Label("Backlog Clear", systemImage: "tray")
            } description: {
                Text("Everything is planned or done. New tasks go in below.")
            }
        }
    }
}

/// The Plan tab's backlog pane (or the iPhone's drawer) with nothing to drag
/// onto the day: where the tasks come from, and a way there.
struct PlanBacklogEmptyState: View {
    var body: some View {
        ContentUnavailableView {
            Label("No Tasks to Plan", systemImage: "tray")
        } description: {
            Text("Tasks you capture in the Backlog show up here, ready to drag onto the day.")
        } actions: {
            NewTaskButton()
        }
    }
}
