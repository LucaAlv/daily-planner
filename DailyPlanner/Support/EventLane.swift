import Foundation

/// Where timed calendar events go on the timeline: a lane of their own at the
/// trailing edge, with columns among events only.
///
/// Events don't share `BlockLayout` columns with blocks: every member of an
/// overlap chain gets the chain's column count, so one 9–17 "Work" event would
/// halve every block that day. Blocks keep `BlockLayout.columns(for:)` in the
/// width left of the lane.
///
/// The lane is reserved only when some event is visible in the hour range, so
/// a day without events, or with events only outside the range, lays out
/// blocks exactly as before.
nonisolated struct EventLane: Equatable, Sendable {
    /// Settled in the visual check against 25 % and 35 %: narrower cuts the
    /// times, wider squeezes side-by-side blocks. The trailing side keeps
    /// blocks, the day's main content, next to the hour labels.
    static let defaultWidthFraction: CGFloat = 0.3

    /// A horizontal slice of the timeline's content width.
    struct Area: Equatable, Sendable {
        let x: CGFloat
        let width: CGFloat
    }

    /// Each visible event's span, clipped to the hour range.
    let spans: [String: Range<Int>]
    /// Columns within the lane, computed among the visible events only.
    let slots: [String: BlockLayout.Slot]

    var isReserved: Bool { !spans.isEmpty }

    init(events: [DayEvents.Timed], hours: TimelineHours) {
        var spans: [String: Range<Int>] = [:]
        for event in events {
            let lower = max(event.startMinute, hours.startMinute)
            let upper = min(event.endMinute, hours.endMinute)
            if lower < upper { spans[event.id] = lower..<upper }
        }
        self.spans = spans
        slots = BlockLayout.columns(for: spans.map { id, span in
            BlockLayout.Span(id: id, start: span.lowerBound, minutes: span.count)
        })
    }

    /// Splits `width` into the block area (leading) and the lane (trailing),
    /// `gap` apart. Without a lane the blocks get the whole width.
    func areas(
        width: CGFloat, gap: CGFloat, widthFraction: CGFloat = defaultWidthFraction
    ) -> (blocks: Area, lane: Area?) {
        guard isReserved else { return (Area(x: 0, width: width), nil) }
        let laneWidth = width * widthFraction
        let blocksWidth = max(0, width - laneWidth - gap)
        return (Area(x: 0, width: blocksWidth), Area(x: width - laneWidth, width: laneWidth))
    }
}
