import Foundation

/// How much of a day is planned against how much of it is free, for the
/// capacity bar.
///
/// Free time is the counted range (the working hours within the timeline's
/// Settings hours, `WorkingHours.counted(within:)`) minus `busy`, the
/// calendar events. It doesn't subtract planned work. Planned time is the
/// blocks' minutes inside that range, anytime blocks in full: overlapping
/// blocks count in full, since two overlapping hours of tasks are still two
/// hours of work.
nonisolated struct DayCapacity: Equatable, Sendable {
    /// A block's planned time.
    enum Planned: Equatable, Sendable {
        /// A timed block's wall-clock minutes: only the part inside the
        /// counted range counts.
        case timed(Range<Int>)
        /// An anytime block's length, counted in full.
        case anytime(Int)
    }

    /// Whether there are hours left to count free time in.
    enum Hours: Equatable, Sendable {
        case open
        /// It's past the end of the counted range (on today).
        case over
        /// The counted range is empty: the timeline shows none of the
        /// working hours.
        case hidden
    }

    let plannedMinutes: Int
    let freeMinutes: Int
    let hours: Hours

    /// `planned` are the blocks. An anytime length counts as
    /// `BlockLength.clamped` (one minute to a day, as the timeline draws it),
    /// so a corrupt synced length can't overflow the sum; the sum also
    /// saturates rather than trap. A timed block counts its minutes inside
    /// the range from `from`. `busy` are wall-clock minute spans of calendar
    /// events, in any order; overlapping spans are merged and spans are
    /// clipped to the range. `from` is a minute free time counts from (now,
    /// on today): time before it is gone, and from past the range end there
    /// is none.
    init(planned: [Planned], counting: Range<Int>, busy: [Range<Int>] = [], from: Int? = nil) {
        let lower = min(max(counting.lowerBound, from ?? counting.lowerBound), counting.upperBound)
        let range = lower..<counting.upperBound
        plannedMinutes = planned.map { Self.minutes(of: $0, within: range) }.saturatingSum()
        freeMinutes = max(range.count - Self.busyMinutes(busy, within: range), 0)
        hours = counting.isEmpty ? .hidden : range.isEmpty ? .over : .open
    }

    private static func minutes(of planned: Planned, within range: Range<Int>) -> Int {
        switch planned {
        case .anytime(let minutes):
            return BlockLength.clamped(minutes)
        case .timed(let span):
            let lower = max(span.lowerBound, range.lowerBound)
            let upper = min(span.upperBound, range.upperBound)
            // Compared before subtracting: a corrupt synced start far outside
            // the day would overflow the difference.
            return upper > lower ? upper - lower : 0
        }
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

    /// Planned beyond the free time. Never with no hours left to count:
    /// that's said in the label instead, not in amber.
    var isOver: Bool { hours == .open && plannedMinutes > freeMinutes }

    /// Minutes planned beyond the free time; 0 unless `isOver`.
    var overMinutes: Int { isOver ? plannedMinutes - freeMinutes : 0 }

    /// Planned over free. Not capped, so callers cap it for drawing. With no
    /// free time it's 1 when anything is planned and 0 when nothing is, and
    /// 0 with no hours left to count.
    var fraction: Double {
        guard hours == .open else { return 0 }
        guard freeMinutes > 0 else { return plannedMinutes > 0 ? 1 : 0 }
        return Double(plannedMinutes) / Double(freeMinutes)
    }

    /// "6h 30m planned · 9h free", "Nothing planned · 9h free", or
    /// "30m planned · working hours are over".
    var label: String {
        let planned = plannedMinutes > 0 ? "\(Estimate.short(minutes: plannedMinutes)) planned" : "Nothing planned"
        return "\(planned) · \(noHoursReason ?? "\(Estimate.short(minutes: freeMinutes)) free")"
    }

    /// Why no free time is counted, when there are no hours to count it in.
    private var noHoursReason: String? {
        switch hours {
        case .open: nil
        case .over: "working hours are over"
        case .hidden: "working hours not on the timeline"
        }
    }

    /// "6 hours 30 minutes planned, 9 hours free", with ", 1 hour 30 minutes
    /// over" appended past capacity.
    var spokenLabel: String {
        let planned = plannedMinutes > 0 ? "\(Estimate.spoken(minutes: plannedMinutes)) planned" : "Nothing planned"
        var spoken = "\(planned), \(noHoursReason ?? "\(Estimate.spoken(minutes: freeMinutes)) free")"
        if isOver { spoken += ", \(Estimate.spoken(minutes: overMinutes)) over" }
        return spoken
    }
}
