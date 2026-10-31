import SwiftData
import SwiftUI

// Placeholder for the Plan screen; it gets its own file once built. It already
// derives its state from `DayClock.today`, so it refreshes at midnight and on
// foreground.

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
