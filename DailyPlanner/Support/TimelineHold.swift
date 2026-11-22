import CoreGraphics
import Foundation

/// Which hour range a timeline draws when the range it's given changes (R9).
///
/// The range widens around blocks outside the Settings range, so a drop, a
/// removal or a move that takes the last early block away shrinks it at the
/// start. `TimelineScroller.keepTopTime` then scrolls up by the hours lost, so
/// the time at the top stays put, but it can't scroll above the top: while
/// those hours are on screen, the grid would still jump. So the timeline
/// keeps drawing the hours it can't scroll by, and lets them go once they've
/// scrolled out of sight (`settled`, asked again when scrolling stops) or the
/// view has gone (`TimelineScroller` draws the request then).
///
/// Only a block change that moves the start later is held. A wider range, a
/// new end, a Settings change (so ⌘, still shows live on the Mac) and a new
/// day are drawn as they come.
nonisolated enum TimelineHold {
    /// What the drawn range follows.
    struct Request: Equatable {
        var day: CalendarDay
        /// The range the caller asks for: Settings widened around its blocks.
        var hours: TimelineHours
        /// The Settings start, which tells a Settings change from a block
        /// change. Nil (no Settings range given) never holds.
        var settingsStart: Int?
    }

    /// The range on screen, and the request it was settled for.
    struct Shown: Equatable {
        var request: Request
        var hours: TimelineHours

        /// `request` drawn as asked.
        init(_ request: Request) {
            self.init(request: request, hours: request.hours)
        }

        init(request: Request, hours: TimelineHours) {
            self.request = request
            self.hours = hours
        }
    }

    /// What to draw for `request`, given what's on screen. Read while
    /// drawing, so it doesn't depend on the scroll offset: a block change
    /// that moves the start later keeps the start on screen until `settled`
    /// decides, so the update that brings it never draws the shorter range.
    /// Anything else is drawn at once.
    static func drawn(_ request: Request, shown: Shown?) -> TimelineHours {
        guard let shown, isBlockChange(from: shown.request, to: request),
              request.hours.start > shown.hours.start
        else { return request.hours }
        return TimelineHours(start: shown.hours.start, end: request.hours.end)
    }

    /// What stays on screen for `request` with the view scrolled `offset`
    /// points down its content, whose first hour line sits `verticalInset`
    /// below the top. Of the hours `drawn` keeps, those wholly out of sight,
    /// above the top of the view, go: `keepTopTime` can scroll by them. The
    /// rest stay. Asked when the request changes and when scrolling stops.
    static func settled(
        _ request: Request, shown: Shown?, offset: CGFloat, verticalInset: CGFloat, pointsPerHour: CGFloat
    ) -> Shown {
        let held = drawn(request, shown: shown)
        guard held.start < request.hours.start, pointsPerHour > 0 else { return Shown(request) }
        // Half a point of slack, as `keepTopTime` has at the top.
        let hiddenHours = Int(max(0, (offset - verticalInset + 0.5) / pointsPerHour).rounded(.down))
        let start = min(request.hours.start, held.start + hiddenHours)
        guard start < request.hours.start else { return Shown(request) }
        return Shown(request: request, hours: TimelineHours(start: start, end: request.hours.end))
    }

    /// Whether `new` only differs from `old` by its blocks: the same day and
    /// the same Settings start.
    static func isBlockChange(from old: Request, to new: Request) -> Bool {
        old.day == new.day && old.settingsStart != nil && old.settingsStart == new.settingsStart
    }
}
