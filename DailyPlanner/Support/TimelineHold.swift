import CoreGraphics

/// Which hour range a timeline draws when the range it's given changes (R9).
///
/// The range widens around blocks outside the Settings range, so a drop, a
/// removal or a move that takes the last early block away shrinks it at the
/// start. `TimelineScroller.keepTopTime` then scrolls up by the hours lost, so
/// the time at the top stays put, but it can't scroll above the top: while
/// those hours are on screen, the grid would still jump. So the timeline
/// keeps drawing the hours it can't scroll by, and lets them go once they've
/// scrolled away (asked again when scrolling stops) or the view reappears.
///
/// Only for block changes: a Settings change applies at once, so ⌘, still
/// shows live on the Mac.
nonisolated enum TimelineHold {
    /// The range to draw once `wanted` replaces `drawn`. `offset` is how far
    /// the view is scrolled down from the top of the content, in points.
    ///
    /// Hours lost at the start are let go only as far as the view is
    /// scrolled past them, so `keepTopTime` can scroll by them; the rest are
    /// kept. A start that stays or moves earlier, a new end and a Settings
    /// change are drawn as they come.
    static func drawn(
        _ wanted: TimelineHours, from drawn: TimelineHours, isSettingsChange: Bool,
        offset: CGFloat, pointsPerHour: CGFloat
    ) -> TimelineHours {
        guard !isSettingsChange, wanted.start > drawn.start, pointsPerHour > 0 else { return wanted }
        // Half a point of slack, as `keepTopTime` has at the top.
        let hiddenHours = Int(max(0, (offset + 0.5) / pointsPerHour).rounded(.down))
        let start = min(wanted.start, drawn.start + hiddenHours)
        return start == wanted.start ? wanted : TimelineHours(start: start, end: wanted.end)
    }

    /// Whether a new Settings range moved the start: the timeline then draws
    /// the new range at once. Without a Settings range to tell, every change
    /// counts as one, so nothing is held.
    static func isSettingsChange(from old: TimelineHours?, to new: TimelineHours?) -> Bool {
        guard let old, let new else { return true }
        return old.start != new.start
    }
}
