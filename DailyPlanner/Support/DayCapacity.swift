import Foundation

/// How much of a day is planned against how much of it is free, for the
/// capacity bar.
///
/// Free time is the Settings hour range (pass it unwidened, so a stray block
/// at 05:00 doesn't change it) minus `busy`, the calendar events. It doesn't
/// subtract planned work. Planned time is the sum of the blocks' lengths:
/// overlapping blocks count in full, since two overlapping hours of tasks are
/// still two hours of work.
nonisolated struct DayCapacity: Equatable, Sendable {
    let plannedMinutes: Int
    let freeMinutes: Int

    /// `planned` is each block's length in minutes, clamped like
    /// `Block.clampedPlannedMinutes` (one minute to a day), so a corrupt synced
    /// length can't overflow the sum; the sum also saturates rather than trap.
    /// `busy` are wall-clock minute spans of calendar events, in any order;
    /// overlapping spans are merged and spans are clipped to `hours`.
    init(planned: [Int], hours: TimelineHours, busy: [Range<Int>] = []) {
        plannedMinutes = planned.map(Block.clampedPlannedMinutes).saturatingSum()
        let range = hours.startMinute..<hours.endMinute
        freeMinutes = max(range.count - Self.busyMinutes(busy, within: range), 0)
    }

    /// The length of the union of `spans` inside `range`.
    private static func busyMinutes(_ spans: [Range<Int>], within range: Range<Int>) -> Int {
        let clipped = spans
            .map { (lower: max($0.lowerBound, range.lowerBound), upper: min($0.upperBound, range.upperBound)) }
            // A span entirely outside the range clips to a backwards one.
            .filter { $0.lower < $0.upper }
            .sorted { $0.lower < $1.lower }
        var total = 0
        var reached = range.lowerBound
        for span in clipped {
            let start = max(span.lower, reached)
            if span.upper > start { total += span.upper - start }
            reached = max(reached, span.upper)
        }
        return total
    }

    var isOver: Bool { plannedMinutes > freeMinutes }

    /// Minutes planned beyond the free time; 0 unless `isOver`.
    var overMinutes: Int { max(plannedMinutes - freeMinutes, 0) }

    /// Planned over free. Not capped, so callers cap it for drawing. With no
    /// free time it's 1 when anything is planned and 0 when nothing is.
    var fraction: Double {
        guard freeMinutes > 0 else { return plannedMinutes > 0 ? 1 : 0 }
        return Double(plannedMinutes) / Double(freeMinutes)
    }

    /// "6h 30m planned · 9h free", or "Nothing planned · 18h free".
    var label: String {
        let planned = plannedMinutes > 0 ? "\(Estimate.short(minutes: plannedMinutes)) planned" : "Nothing planned"
        return "\(planned) · \(Estimate.short(minutes: freeMinutes)) free"
    }

    /// "6 hours 30 minutes planned, 9 hours free", with ", 1 hour 30 minutes
    /// over" appended past capacity.
    var spokenLabel: String {
        let planned = plannedMinutes > 0 ? "\(Estimate.spoken(minutes: plannedMinutes)) planned" : "Nothing planned"
        var spoken = "\(planned), \(Estimate.spoken(minutes: freeMinutes)) free"
        if isOver { spoken += ", \(Estimate.spoken(minutes: overMinutes)) over" }
        return spoken
    }
}

nonisolated extension Sequence<Int> {
    /// The sum, held at `Int.max` or `Int.min` at a step that would overflow
    /// instead of trapping.
    func saturatingSum() -> Int {
        reduce(0) { sum, value in
            let (total, overflow) = sum.addingReportingOverflow(value)
            return overflow ? (value < 0 ? .min : .max) : total
        }
    }
}
