import SwiftUI

/// Tab bar on iPhone, sidebar on iPad and Mac.
struct RootView: View {
    enum Section: Hashable {
        case backlog, today, plan
    }

    @State private var selection: Section = .today

    var body: some View {
        TabView(selection: $selection) {
            Tab("Backlog", systemImage: "tray", value: .backlog) {
                NavigationStack { BacklogView() }
            }
            Tab("Today", systemImage: "calendar.day.timeline.left", value: .today) {
                NavigationStack { TodayView() }
            }
            Tab("Plan", systemImage: "moon.stars", value: .plan) {
                NavigationStack { PlanView() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}

#Preview {
    RootView()
        .environment(DayClock())
        .modelContainer(for: [Todo.self, ChecklistItem.self, Block.self, DayReview.self], inMemory: true)
}
