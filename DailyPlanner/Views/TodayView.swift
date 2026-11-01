import os
import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(TimelineHours.startKey) private var startHour = TimelineHours.defaultStart
    @AppStorage(TimelineHours.endKey) private var endHour = TimelineHours.defaultEnd
    // All blocks, filtered in Swift: a dated predicate would freeze at init
    // and miss midnight.
    @Query private var allBlocks: [Block]

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Today")

    var body: some View {
        let blocks = Block.timeline(on: clock.today, from: allBlocks)
        // Widened so a block outside the Settings range is never hidden.
        let hours = TimelineHours(start: startHour, end: endHour).widened(toFit: blocks.compactMap(\.minuteSpan))
        TimelineView(.everyMinute) { _ in
            // `clock.currentDate`, not the context's date, so a fixed preview
            // clock agrees with `clock.today`.
            DayTimeline(
                day: clock.today, hours: hours, blocks: blocks,
                nowMinute: TimelineGeometry.minuteIfToday(now: clock.currentDate, today: clock.today),
                onToggle: toggle, onMove: move, onResize: resize
            )
        }
        .overlay {
            if blocks.isEmpty { EmptyDayMessage() }
        }
        .navigationTitle("Today")
        // The day comes only from `clock.today`, so it rolls over at midnight.
        .navigationSubtitle(clock.today.formatted(date: .complete, time: .omitted))
    }

    private func toggle(_ block: Block) {
        commit("tick", animation: TimelineStyle.tickAnimation) {
            if block.outcome == .done {
                block.reopen()
            } else {
                block.markDone(at: clock.currentDate)
            }
            return true
        }
    }

    private func move(_ block: Block, to start: Int) -> Bool {
        commit("move", animation: TimelineStyle.dropAnimation) { block.move(toStartMinute: start) }
    }

    private func resize(_ block: Block, to minutes: Int) -> Bool {
        commit("resize", animation: TimelineStyle.dropAnimation) { block.resize(toMinutes: minutes) }
    }

    /// Applies `change` animated and saves it, unless it reports no change.
    /// Returns whether it changed anything.
    @discardableResult
    private func commit(_ name: String, animation: Animation, _ change: () -> Bool) -> Bool {
        guard withAnimation(reduceMotion ? TimelineStyle.reducedTickAnimation : animation, change) else { return false }
        // Explicit, so a change survives the app being killed right after.
        // The store is local, so on failure the change stays in memory.
        do {
            try modelContext.save()
        } catch {
            Self.logger.error("Saving a block \(name, privacy: .public) failed: \(error.localizedDescription)")
        }
        return true
    }
}

/// Shown over the grid when today has no timed blocks. The grid and now-line
/// stay visible behind it.
private struct EmptyDayMessage: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("Nothing scheduled today")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("Plan your day from the Plan tab.")
                .font(.footnote)
                .foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.center)
        .padding()
        .allowsHitTesting(false)
    }
}

// MARK: - Previews

#if DEBUG
/// Today over an in-memory store with `blocks` on `day`, at a fixed time.
private struct TodayPreview: View {
    typealias Sample = (title: String, start: Int, minutes: Int, outcome: Block.Outcome?)

    let container: ModelContainer
    let clock: DayClock
    let defaults: UserDefaults

    init(
        day: DateComponents = DateComponents(year: 2026, month: 10, day: 30),
        hour: Int, minute: Int = 0, hours: TimelineHours = .default, blocks: [Sample]
    ) {
        var components = day
        components.hour = hour
        components.minute = minute
        let now = Calendar.current.date(from: components)!
        container = try! ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        for sample in blocks {
            let todo = Todo(title: sample.title)
            container.mainContext.insert(todo)
            let block = Block(todo: todo, day: now, startMinute: sample.start, plannedMinutes: sample.minutes)
            container.mainContext.insert(block)
            if sample.outcome == .done { block.markDone(at: now) } else { block.outcome = sample.outcome }
        }
        clock = DayClock(now: { now })
        defaults = UserDefaults(suiteName: "TodayPreview.\(hours.start)-\(hours.end)")!
        defaults.set(hours.start, forKey: TimelineHours.startKey)
        defaults.set(hours.end, forKey: TimelineHours.endKey)
    }

    var body: some View {
        NavigationStack { TodayView() }
            .environment(clock)
            .modelContainer(container)
            .defaultAppStorage(defaults)
    }

    /// Missed, done, current and upcoming around 14:10.
    static let pastAndDone: [Sample] = [
        ("Morning run", 7 * 60, 45, .done),
        ("Write weekly review", 13 * 60, 45, nil),
        ("Call the bank", 13 * 60 + 15, 30, nil),
        ("Gym", 13 * 60 + 45, 45, .done),
        ("Draft proposal", 14 * 60, 90, nil),
        ("Groceries", 16 * 60, 30, nil),
    ]
}

// Must show Friday, 30 October 2026 at 14:10.
#Preview("Past and done") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone)
}

#Preview("Past and done, dark") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone)
        .preferredColorScheme(.dark)
}

#Preview("Past and done, xxxLarge") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone)
        .dynamicTypeSize(.xxxLarge)
}

#Preview("Past and done, accessibility1") {
    TodayPreview(hour: 14, minute: 10, blocks: TodayPreview.pastAndDone)
        .dynamicTypeSize(.accessibility1)
}

/// A three-way overlap, two touching blocks sharing a column, and a chain.
#Preview("Overlaps") {
    TodayPreview(hour: 8, blocks: [
        ("Standup", 9 * 60, 90, nil),
        ("Review PR", 9 * 60 + 15, 60, nil),
        ("Reply to email", 9 * 60 + 30, 30, nil),
        ("Lunch", 12 * 60, 30, nil),
        ("Walk", 12 * 60 + 30, 30, nil),
        ("Design sync", 14 * 60, 60, nil),
        ("Write notes", 14 * 60 + 30, 60, nil),
        ("Plan sprint", 15 * 60, 60, nil),
    ])
}

/// 15-minute titles must be unclipped, and four columns degrade to checkboxes.
#Preview("Short blocks") {
    TodayPreview(hour: 8, blocks: [
        ("Water the plants", 9 * 60, 15, nil),
        ("Take out the trash", 9 * 60 + 15, 15, .done),
        ("Stretch", 9 * 60 + 30, 20, nil),
        ("Pay rent", 10 * 60, 15, nil),
        ("Call mum", 10 * 60, 15, nil),
        ("Book dentist", 10 * 60, 15, nil),
        ("Order filters", 10 * 60, 15, nil),
        ("Read", 11 * 60, 35, nil),
        ("Zero minutes", 11 * 60 + 45, 0, nil),
    ])
}

/// Settings say 9–17, but blocks at 8:30 and 16:45–17:15 widen it to 8–18.
#Preview("Edge of range") {
    TodayPreview(hour: 12, hours: TimelineHours(start: 9, end: 17), blocks: [
        ("Early swim", 8 * 60 + 30, 45, nil),
        ("Wrap up", 16 * 60 + 45, 30, nil),
    ])
}

/// Hold and drag to try moving and resizing: a short block (no touch resize
/// zone), a long one, a missed one that turns blue past now, and a done one
/// that doesn't lift.
#Preview("Drag") {
    TodayPreview(hour: 14, minute: 10, blocks: [
        ("Water the plants", 9 * 60, 15, nil),
        ("Write weekly review", 12 * 60, 60, nil),
        ("Gym", 13 * 60, 45, .done),
        ("Draft proposal", 15 * 60, 120, nil),
    ])
}

#Preview("Empty day") {
    TodayPreview(hour: 14, minute: 10, blocks: [])
}

// The subtitle must show Sunday, 29 March 2026 (the EU DST day), proving the
// date comes from `DayClock` and not from the system clock.
#Preview("Fixed day") {
    TodayPreview(day: DateComponents(year: 2026, month: 3, day: 29), hour: 12, blocks: TodayPreview.pastAndDone)
}
#endif
