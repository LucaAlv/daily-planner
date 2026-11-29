#if DEBUG
import Foundation
import SwiftData

/// The DEBUG `-sampleBlocks N` launch argument's data, for checking Today,
/// Plan and their fetches on a simulator without typing tasks in: `N`
/// reviewed days of history before today, one confirmed done block each,
/// open blocks on today and tomorrow, timed and anytime, and leftovers (open
/// blocks of the ticked morning run: tomorrow at 07:00, today at 12:00 and
/// in today's strip).
enum SampleBlocks {
    static let launchArgument = "-sampleBlocks"

    /// Inserts and saves the sample, relative to `now` (the app's clock, so
    /// a shifted debug clock gets its own today), into a store without
    /// blocks. A store that has some is left alone, so a relaunch with the
    /// argument doesn't add a second set.
    static func insert(historyDays: Int, now: Date, into context: ModelContext, calendar: Calendar = .current) throws {
        guard try context.fetchCount(FetchDescriptor<Block>()) == 0 else { return }
        func day(_ offset: Int) -> CalendarDay { CalendarDay(now, calendar: calendar).adding(days: offset) }
        /// An instant on that day, at `now`'s time of day.
        func instant(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: now) ?? now }
        func plan(_ title: String, on offset: Int, start: Int?, minutes: Int) -> Block {
            let todo = Todo(title: title, estimateMinutes: minutes)
            context.insert(todo)
            let block = Block(todo: todo, day: day(offset), startMinute: start, plannedMinutes: minutes)
            context.insert(block)
            return block
        }
        /// Another block for `todo`, which `plan` made.
        func addBlock(to todo: Todo, on offset: Int, start: Int?, minutes: Int) {
            context.insert(Block(todo: todo, day: day(offset), startMinute: start, plannedMinutes: minutes))
        }
        for daysAgo in stride(from: historyDays, to: 0, by: -1) {
            let block = plan("Done \(daysAgo) days ago", on: -daysAgo, start: 9 * 60, minutes: 30)
            block.markDone(at: instant(-daysAgo))
            block.actualMinutes = 35
            context.insert(DayReview(day: day(-daysAgo)))
        }
        // Ticked, so a review in the evening has a done row to confirm.
        let run = plan("Today: morning run", on: 0, start: 7 * 60, minutes: 45)
        run.markDone(at: now)
        // Leftovers: the run is done, but these blocks stay open.
        if let todo = run.todo {
            addBlock(to: todo, on: 1, start: 7 * 60, minutes: 30)
            addBlock(to: todo, on: 0, start: 12 * 60, minutes: 30)
            addBlock(to: todo, on: 0, start: nil, minutes: 15)
        }
        _ = plan("Today: write the report", on: 0, start: 10 * 60, minutes: 60)
        // Right after it, so at 11:10 a missed block sits on a current one.
        _ = plan("Today: answer email", on: 0, start: 11 * 60, minutes: 30)
        _ = plan("Today: buy stamps", on: 0, start: nil, minutes: 15)
        // Still ahead at the evening start: "Later today" in review.
        _ = plan("Today: read before bed", on: 0, start: 22 * 60, minutes: 30)
        // Past midnight, in the night that still belongs to today.
        _ = plan("Today: late film", on: 0, start: 24 * 60 + 30, minutes: 90)
        _ = plan("Tomorrow: dentist", on: 1, start: 9 * 60, minutes: 45)
        _ = plan("Tomorrow: call the bank", on: 1, start: nil, minutes: 15)
        try context.save()
    }
}
#endif
