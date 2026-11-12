import SwiftUI

/// Tab bar on iPhone, sidebar on iPad and Mac.
struct RootView: View {
    enum Section: Hashable {
        case backlog, today, plan
    }

    @State private var selection: Section = .today
    @State private var backlogPath: [Todo] = []
    /// Set by ⌘N; the quick-entry field takes focus and clears it.
    @State private var focusQuickEntry = false
    /// This view's window, which File > New Task posts to.
    @State private var host = HostWindow()

    var body: some View {
        TabView(selection: $selection) {
            Tab("Backlog", systemImage: "tray", value: .backlog) {
                NavigationStack(path: $backlogPath) { BacklogView(focusQuickEntry: $focusQuickEntry) }
            }
            Tab("Today", systemImage: "calendar.day.timeline.left", value: .today) {
                NavigationStack { TodayView() }
            }
            Tab("Plan", systemImage: "moon.stars", value: .plan) {
                NavigationStack { PlanView() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .background(HostWindowReader(host: host))
        // Every window hears the post; it names the one to act in.
        .onReceive(NotificationCenter.default.publisher(for: .newTask)) { note in
            if let window = host.window, note.object as AnyObject? === window { newTask() }
        }
        #if os(macOS)
        .onAppear {
            // ⌘N opened this window because none was open.
            if NewTaskCommands.newTaskInNextWindow {
                NewTaskCommands.newTaskInNextWindow = false
                newTask()
            }
        }
        #endif
    }

    /// ⌘N: back to the Backlog's list, where the quick-entry field lives.
    private func newTask() {
        selection = .backlog
        backlogPath.removeAll()
        focusQuickEntry = true
    }
}

#Preview {
    RootView()
        .environment(DayClock())
        .modelContainer(for: [Todo.self, ChecklistItem.self, Block.self, DayReview.self], inMemory: true)
}
