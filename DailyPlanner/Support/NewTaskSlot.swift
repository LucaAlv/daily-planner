import Foundation

/// Where a new task made on the timeline goes and how long it is, while its
/// sheet asks for the title: from a hold (the chips change the length), a
/// drag that sized it, or Log Work Done (`log(day:range:)`).
nonisolated struct NewTaskSlot: Equatable {
    /// The day the hold was on. Kept, not read from the page: at midnight
    /// today's page moves on to the next date under it.
    let day: CalendarDay
    var start: Int
    var minutes: Int
    /// A drag sized it, so the sheet asks only for the title, and the
    /// block isn't cut at the day's end (the range already stops there).
    var isRanged = false
    /// The sheet's Done toggle, which saves it as work already done;
    /// nil shows none (`Todo.logDefault`).
    var done: Bool?
    /// Log Work Done's range, which the sheet's Time and Length steppers
    /// change in place of a toggle and chips; nil for a hold or a drag.
    var logRange: HoldCreate.LogRange?

    /// Log Work Done's slot: a done range, saved as a drag's log is.
    static func log(day: CalendarDay, range: HoldCreate.LogRange) -> NewTaskSlot {
        NewTaskSlot(day: day, start: range.start, minutes: range.minutes, isRanged: true, done: true, logRange: range)
    }
}
