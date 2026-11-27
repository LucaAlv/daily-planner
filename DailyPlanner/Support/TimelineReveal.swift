import CoreGraphics

/// Scrolling a timeline just far enough to show a block: one a key step
/// moved (`BlockKeyCommand`), or one a menu action placed (Add to …, Move
/// to Timeline), which `DayTimeline.revealing` names.
nonisolated enum TimelineReveal {
    /// The block's span to reveal, in wall-clock minutes, once it's ready:
    /// timed (`start`), all of it inside the `drawn` range, and a view to
    /// scroll (`visibleHeight` above 0). Nil until then: a placed task
    /// reaches the timeline with the next fetch, and a block that widens
    /// the range with the next drawing. Revealing the clipped part would
    /// show half a block and use up the request.
    static func readySpan(start: Int?, minutes: Int, drawn: TimelineHours, visibleHeight: CGFloat) -> Range<Int>? {
        guard let start, visibleHeight > 0 else { return nil }
        // Past the latest minute is never drawn, so it can't hold the reveal back.
        let span = start..<min(BlockLength.end(start: start, minutes: minutes), TimelineHours.latestMinute)
        guard !span.isEmpty else { return nil }
        guard span.lowerBound >= drawn.startMinute, span.upperBound <= drawn.endMinute else { return nil }
        return span
    }

    /// The scroll offset (content y at the top of the visible area) that
    /// brings `span` (content y) into view, with `margin` points around it
    /// where they fit, or nil when it's already in view
    /// or the view can't scroll that way. A span taller than the view shows
    /// its top. The result is clamped to `0...maxOffset`.
    static func scrollOffset(
        revealing span: ClosedRange<CGFloat>, from offset: CGFloat, visibleHeight: CGFloat,
        maxOffset: CGFloat, margin: CGFloat
    ) -> CGFloat? {
        guard visibleHeight > 0 else { return nil }
        let margin = max(0, min(margin, (visibleHeight - (span.upperBound - span.lowerBound)) / 2))
        let target: CGFloat
        if span.lowerBound - margin < offset {
            target = span.lowerBound - margin
        } else if span.upperBound + margin > offset + visibleHeight {
            target = min(span.upperBound + margin - visibleHeight, span.lowerBound - margin)
        } else {
            return nil
        }
        let clamped = min(max(target, 0), max(maxOffset, 0))
        return abs(clamped - offset) < 0.5 ? nil : clamped
    }
}
