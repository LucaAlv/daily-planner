import SwiftUI

// Placeholders for the three v1 screens; each gets its own file once built.

struct BacklogView: View {
    var body: some View {
        ContentUnavailableView("Backlog", systemImage: "tray", description: Text("Quick capture comes here."))
            .navigationTitle("Backlog")
    }
}

struct TodayView: View {
    var body: some View {
        ContentUnavailableView("Today", systemImage: "calendar.day.timeline.left", description: Text("The timeline comes here."))
            .navigationTitle("Today")
    }
}

struct PlanView: View {
    var body: some View {
        ContentUnavailableView("Plan Tomorrow", systemImage: "moon.stars", description: Text("Review and planning come here."))
            .navigationTitle("Plan")
    }
}
