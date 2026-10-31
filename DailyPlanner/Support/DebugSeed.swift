#if DEBUG
import Foundation
import SwiftData

/// Sample blocks for today, so the timeline can be checked in the running app
/// before Plan Tomorrow can create blocks. Launch with `-seedToday`.
/// Remove once Plan Tomorrow exists (see docs/TODOS.md).
enum DebugSeed {
    static let launchArgument = "-seedToday"

    /// (title, start relative to now rounded down to 15 minutes, minutes, done)
    private static let samples: [(String, Int, Int, Bool)] = [
        ("Morning run", -240, 45, true),
        ("Write weekly review", -150, 60, false),
        ("Call the bank", -120, 30, false),
        ("Draft proposal", -30, 90, false),
        ("Water the plants", 75, 15, false),
        ("Take out the trash", 90, 15, false),
        ("Groceries", 120, 45, false),
    ]

    static var blockCount: Int { samples.count }

    /// Seeds only a store with no todos and no blocks, so sample data never
    /// mixes with real tasks. Times are relative to `now` (missed, current,
    /// upcoming, done, an overlap and two short back-to-back blocks), shifted
    /// to stay within the day. Returns whether it seeded.
    @discardableResult
    static func seedTodayIfEmpty(in context: ModelContext, now: Date) throws -> Bool {
        guard try context.fetchCount(FetchDescriptor<Todo>()) == 0,
              try context.fetchCount(FetchDescriptor<Block>()) == 0
        else { return false }

        let anchor = TimelineGeometry.minute(of: now) / 15 * 15
        let earliest = samples.map { anchor + $0.1 }.min() ?? 0
        let latest = samples.map { anchor + $0.1 + $0.2 }.max() ?? 0
        // Slide the whole set so it fits between 00:00 and 24:00.
        let shift = earliest < 0 ? -earliest : min(0, 24 * 60 - latest)

        for (index, (title, offset, minutes, done)) in samples.enumerated() {
            let todo = Todo(title: title, estimateMinutes: minutes, backlogSortIndex: Double(index))
            context.insert(todo)
            let block = Block(todo: todo, day: now, startMinute: anchor + offset + shift, plannedMinutes: minutes)
            context.insert(block)
            if done { block.markDone(at: now) }
        }
        try context.save()
        return true
    }
}
#endif
