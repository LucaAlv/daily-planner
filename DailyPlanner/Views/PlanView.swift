import SwiftData
import SwiftUI

/// The evening session. Step 1 reviews the oldest unreviewed day (today
/// included); once every day has an outcome, Step 2 (planning tomorrow) will
/// come here. Derives its state from `DayClock.today`, so it refreshes at
/// midnight and on foreground.
struct PlanView: View {
    @Environment(DayClock.self) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // All blocks, filtered in Swift: a dated predicate would freeze at init
    // and miss midnight.
    @Query private var allBlocks: [Block]
    @Query private var reviews: [DayReview]

    /// Drives the success haptic. Lives here because the finished day's
    /// `ReviewView` is gone by the time the save has landed.
    @State private var finishedCount = 0

    var body: some View {
        // This tab is the evening session, so today counts as reviewable.
        let unreviewed = DayReview.unreviewedDays(
            blocks: allBlocks, reviews: reviews, today: clock.today, includingToday: true
        )
        // A real container (not Group), so the transition and animation apply
        // to the switch between days rather than to each branch.
        ZStack {
            if let day = unreviewed.first {
                ReviewView(
                    day: day,
                    blocks: Block.review(on: day, from: allBlocks),
                    // From the clock, never `day + 1`: a past day's Tomorrow
                    // still means the day after today.
                    targetDay: Calendar.current.date(byAdding: .day, value: 1, to: clock.today)!,
                    onFinished: { finishedCount += 1 }
                )
                // A fresh draft for every day.
                .id(day)
                .transition(ReviewStyle.dayTransition(reduceMotion: reduceMotion))
            } else {
                // In a scroll view, so a bar collapsed by the scrolled review
                // has something to track and shows the large title again;
                // without one it stayed blank.
                ScrollView {
                    ContentUnavailableView {
                        Label("All reviewed", systemImage: "checkmark.circle")
                    } description: {
                        Text("Every day so far has an outcome.")
                    }
                    .containerRelativeFrame(.vertical)
                }
                .transition(ReviewStyle.dayTransition(reduceMotion: reduceMotion))
            }
        }
        // Here rather than on each branch, so the title changes value instead
        // of swapping views mid-transition.
        .navigationTitle(unreviewed.first.map(dayName) ?? "Plan")
        .navigationSubtitle(unreviewed.first.map { subtitle(for: $0, waiting: unreviewed.count) } ?? "")
        // On the shown day rather than around Finish: `@Query` delivers the
        // saved changes later, outside any `withAnimation`.
        .animation(ReviewStyle.dayAnimation, value: unreviewed.first)
        #if os(iOS)
        .sensoryFeedback(.success, trigger: finishedCount)
        #endif
    }

    /// "Today", "Yesterday", else the weekday. From `clock.today` rather than
    /// `isDateInToday`, so a fixed preview clock agrees.
    private func dayName(_ day: Date) -> String {
        if day == clock.today { return "Today" }
        if day == Calendar.current.date(byAdding: .day, value: -1, to: clock.today) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide))
    }

    /// "29 October", plus " · 1 of 3" when more days are waiting.
    private func subtitle(for day: Date, waiting: Int) -> String {
        let date = day.formatted(.dateTime.day().month(.wide))
        return waiting > 1 ? "\(date) · 1 of \(waiting)" : date
    }
}

// MARK: - Previews

#if DEBUG
/// Plan over an in-memory store at a fixed time, Friday 30 October 2026 at
/// 20:00: today's blocks, plus the earlier days in `history`.
private struct PlanPreview: View {
    /// A block `daysAgo` days before today. `alsoPlannedInDays` adds an open
    /// block of the same todo that many days after today.
    struct Sample {
        var title: String
        var daysAgo = 0
        var start: Int?
        var minutes = 30
        var outcome: Block.Outcome?
        var actualMinutes: Int?
        var alsoPlannedInDays: Int?
    }

    let container: ModelContainer
    let clock: DayClock

    init(_ samples: [Sample], reviewedDaysAgo: [Int] = [], hour: Int = 20) {
        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: hour))!
        container = try! ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: now)! }
        for sample in samples {
            let todo = Todo(title: sample.title, estimateMinutes: sample.minutes)
            context.insert(todo)
            let block = Block(
                todo: todo, day: day(-sample.daysAgo), startMinute: sample.start, plannedMinutes: sample.minutes
            )
            context.insert(block)
            if sample.outcome == .done { block.markDone(at: now) } else { block.outcome = sample.outcome }
            block.actualMinutes = sample.actualMinutes
            if let offset = sample.alsoPlannedInDays {
                context.insert(
                    Block(todo: todo, day: day(offset), startMinute: sample.start, plannedMinutes: sample.minutes)
                )
            }
        }
        for daysAgo in reviewedDaysAgo {
            context.insert(DayReview(day: day(-daysAgo)))
        }
        clock = DayClock(now: { now })
    }

    var body: some View {
        NavigationStack { PlanView() }
            .environment(clock)
            .modelContainer(container)
    }

    /// Today at 20:00: confirmed and unconfirmed done blocks, missed blocks,
    /// one still to come, an anytime block and a hint.
    static let today: [Sample] = [
        Sample(title: "Morning run", start: 7 * 60, minutes: 45, outcome: .done, actualMinutes: 50),
        Sample(title: "Write weekly review", start: 9 * 60, minutes: 60, outcome: .done),
        Sample(title: "Call the bank", start: 11 * 60, minutes: 30, alsoPlannedInDays: 2),
        Sample(title: "Sort out the insurance paperwork for the flat before the deadline", start: 14 * 60, minutes: 90),
        Sample(title: "Read before bed", start: 22 * 60, minutes: 30),
        Sample(title: "Water the plants", minutes: 15),
    ]

    /// Yesterday, reviewed once, with a block added afterwards.
    static let reReview: [Sample] = [
        Sample(title: "Gym", daysAgo: 1, start: 8 * 60, minutes: 60, outcome: .done, actualMinutes: 75),
        Sample(title: "Renew passport", daysAgo: 1, start: 10 * 60, outcome: .moved, alsoPlannedInDays: 1),
        Sample(title: "Fix the bike light", daysAgo: 1, start: 12 * 60, outcome: .backlog),
        Sample(title: "Learn Esperanto", daysAgo: 1, outcome: .dropped),
        Sample(title: "Pay rent", daysAgo: 1, start: 16 * 60, minutes: 15),
    ]
}

#Preview("Today") {
    PlanPreview(PlanPreview.today)
}

#Preview("Today, dark") {
    PlanPreview(PlanPreview.today)
        .preferredColorScheme(.dark)
}

#Preview("Today, accessibility3") {
    PlanPreview(PlanPreview.today)
        .dynamicTypeSize(.accessibility3)
}

/// Yesterday comes first ("1 of 2"), with its decided rows.
#Preview("Re-review, 1 of 2") {
    PlanPreview(PlanPreview.reReview + PlanPreview.today, reviewedDaysAgo: [1])
}

#Preview("All reviewed") {
    PlanPreview([])
}
#endif
