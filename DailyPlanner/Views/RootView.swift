import SwiftUI

/// Tab bar on iPhone, sidebar on iPad and Mac.
struct RootView: View {
    enum Section: Hashable {
        case backlog, today, plan
    }

    /// The main `WindowGroup`'s id, for File > New Window.
    static let windowID = "main"

    @State private var selection: Section = .today
    @State private var backlogPath = NavigationPath()
    /// Set by ⌘N; the quick-entry field takes focus and clears it.
    @State private var focusQuickEntry = false
    /// True only in the key window, so ⌘N acts on one window.
    @Environment(\.appearsActive) private var appearsActive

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
        .onReceive(NotificationCenter.default.publisher(for: .newTask)) { _ in
            if appearsActive { newTask() }
        }
    }

    /// ⌘N: back to the Backlog's list, where the quick-entry field lives.
    private func newTask() {
        selection = .backlog
        backlogPath = NavigationPath()
        focusQuickEntry = true
    }
}

#Preview {
    RootView()
        .environment(DayClock())
        .modelContainer(for: [Todo.self, ChecklistItem.self, Block.self, DayReview.self], inMemory: true)
}
