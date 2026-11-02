import os
import SwiftData
import SwiftUI

/// Step 2 of the evening session: tomorrow's timeline under a capacity bar.
/// Blocks move and resize as on Today, and an open one can be taken off
/// tomorrow again. The title and subtitle are `PlanView`'s.
struct PlanTomorrowView: View {
    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart
    @AppStorage(TimelineHours.endKey) private var endHour = TimelineHours.defaultEnd
    // All blocks, filtered in Swift: a dated predicate would freeze at init
    // and miss midnight.
    @Query private var allBlocks: [Block]

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Plan")

    private var editing: BlockEditing {
        BlockEditing(context: modelContext, reduceMotion: reduceMotion, logger: Self.logger)
    }

    var body: some View {
        let day = clock.tomorrow
        // Not an open block of a todo closed some other way (a tick on Today,
        // another device): the task is finished, as `Block.committed` says.
        let blocks = Block.timeline(on: day, from: allBlocks).filter(\.isCommittedWork)
        let settings = TimelineHours(start: startHour, end: endHour)
        // Widened so a block outside the Settings range is never hidden; the
        // capacity keeps the Settings range, so a stray block doesn't change it.
        let hours = settings.widened(toFit: blocks.compactMap(\.minuteSpan))
        // Counts anytime blocks too: committed work the timeline doesn't draw.
        let committed = Block.committed(on: day, from: allBlocks)
        let capacity = DayCapacity(planned: committed.map(\.plannedMinutes), hours: settings)
        // No `TimelineView`: tomorrow has no now-line to redraw. The bar is a
        // sibling above the timeline rather than a safe-area inset on it: the
        // large title went blank behind an inset on the scroll view.
        VStack(spacing: 0) {
            CapacityBar(capacity: capacity)
            DayTimeline(
                // No `onToggle`, so no checkboxes: ticking tomorrow's block
                // would complete the task early (R10).
                day: day, hours: hours, blocks: blocks, nowMinute: nil,
                onMove: editing.move, onResize: editing.resize,
                removal: BlockRemoval(title: "Remove from Tomorrow") { editing.remove($0, today: clock.today) }
            )
            .overlay {
                // By committed, not drawn, blocks: an anytime-only day is
                // planned, as the capacity bar says.
                if committed.isEmpty { EmptyTomorrowMessage() }
            }
        }
    }
}

/// Shown over the grid when tomorrow has no committed blocks.
private struct EmptyTomorrowMessage: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("Nothing planned for tomorrow")
                .font(PlanStyle.emptyTitleFont)
                .foregroundStyle(.secondary)
            Text("Tasks you move to Tomorrow in review show up here.")
                .font(PlanStyle.emptyHintFont)
                .foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.center)
        .padding()
        .allowsHitTesting(false)
    }
}

// MARK: - Previews

#if DEBUG
/// Tomorrow's plan over an in-memory store, Friday 30 October 2026 at 20:00,
/// so tomorrow is Saturday 31 October. `hours` is the Settings range.
private struct PlanTomorrowPreview: View {
    typealias Sample = (title: String, start: Int?, minutes: Int, outcome: Block.Outcome?)

    let container: ModelContainer
    let clock: DayClock
    let defaults: UserDefaults

    init(hours: TimelineHours = .default, blocks: [Sample]) {
        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: 20))!
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        container = try! ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        for sample in blocks {
            let todo = Todo(title: sample.title, estimateMinutes: sample.minutes)
            container.mainContext.insert(todo)
            let block = Block(todo: todo, day: tomorrow, startMinute: sample.start, plannedMinutes: sample.minutes)
            container.mainContext.insert(block)
            if sample.outcome == .done { block.markDone(at: now) } else { block.outcome = sample.outcome }
        }
        clock = DayClock(now: { now })
        defaults = UserDefaults(suiteName: "PlanTomorrowPreview.\(hours.start)-\(hours.end)")!
        defaults.set(hours.start, forKey: TimelineHours.startKey)
        defaults.set(hours.end, forKey: TimelineHours.endKey)
    }

    var body: some View {
        NavigationStack {
            PlanTomorrowView()
                .navigationTitle("Tomorrow")
                .navigationSubtitle(clock.tomorrow.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        }
        .environment(clock)
        .modelContainer(container)
        .defaultAppStorage(defaults)
    }

    /// 4h 45m planned of 18h free.
    static let planned: [Sample] = [
        ("Dentist", 9 * 60, 60, nil),
        ("Write the proposal", 10 * 60 + 30, 120, nil),
        ("Call the bank", 11 * 60, 30, nil),
        ("Groceries", 16 * 60, 45, nil),
        ("Water the plants", nil, 30, nil),
    ]
}

#Preview("Planned") {
    PlanTomorrowPreview(blocks: PlanTomorrowPreview.planned)
}

#Preview("Planned, dark") {
    PlanTomorrowPreview(blocks: PlanTomorrowPreview.planned)
        .preferredColorScheme(.dark)
}

#Preview("Planned, accessibility3") {
    PlanTomorrowPreview(blocks: PlanTomorrowPreview.planned)
        .dynamicTypeSize(.accessibility3)
}

#Preview("Empty") {
    PlanTomorrowPreview(blocks: [])
}

/// 9–17 is 8h free, and 11h are planned: the bar and label turn amber.
#Preview("Over capacity") {
    PlanTomorrowPreview(hours: TimelineHours(start: 9, end: 17), blocks: [
        ("Workshop", 9 * 60, 240, nil),
        ("Write the proposal", 13 * 60, 180, nil),
        ("Taxes", 16 * 60, 120, nil),
        ("Water the plants", nil, 60, nil),
    ])
}

/// Hold and drag to move or resize; on the Mac, right-click a block for
/// Remove from Tomorrow. Tomorrow's blocks have no checkbox; one ticked
/// elsewhere (a synced device) keeps its slot and can't be removed.
#Preview("Edit") {
    PlanTomorrowPreview(blocks: [
        ("Dentist", 9 * 60, 60, nil),
        ("Write the proposal", 11 * 60, 120, nil),
        ("Groceries", 15 * 60, 45, .done),
    ])
}
#endif
