import SwiftData
import SwiftUI

// Placeholders for the three v1 screens; each gets its own file once built.
// They already derive their state from `DayClock.today`, so it refreshes at
// midnight and on foreground.

struct BacklogView: View {
    @Environment(DayClock.self) private var clock
    @Query(Todo.openDescriptor) private var openTodos: [Todo]

    var body: some View {
        let backlog = Todo.backlog(from: openTodos, today: clock.today)
        Group {
            if backlog.isEmpty {
                ContentUnavailableView("Backlog", systemImage: "tray", description: Text("Quick capture comes here."))
            } else {
                List(backlog) { Text($0.title) }
            }
        }
        .navigationTitle("Backlog")
    }
}

struct TodayView: View {
    @Environment(DayClock.self) private var clock

    var body: some View {
        ContentUnavailableView {
            Label("Today", systemImage: "calendar.day.timeline.left")
        } description: {
            Text("\(clock.today.formatted(date: .complete, time: .omitted))\nThe timeline comes here.")
        }
        .navigationTitle("Today")
    }
}

struct PlanView: View {
    @Environment(DayClock.self) private var clock
    @Query private var blocks: [Block]
    @Query private var reviews: [DayReview]

    var body: some View {
        // This tab is the evening session, so today counts as reviewable.
        let unreviewed = DayReview.unreviewedDays(
            blocks: blocks, reviews: reviews, today: clock.today, includingToday: true
        )
        ContentUnavailableView {
            Label("Plan Tomorrow", systemImage: "moon.stars")
        } description: {
            Text("^[\(unreviewed.count) unreviewed day](inflect: true)\nReview and planning come here.")
        }
        .navigationTitle("Plan")
    }
}
