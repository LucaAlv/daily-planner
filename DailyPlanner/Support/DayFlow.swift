import CoreGraphics

/// The dynamic timeline flow: pulling the timeline past either end and
/// letting go flows into the day before or after, so a day that runs on
/// past midnight reads on into the next one. Only the Timeline tab flows;
/// the chevrons and swipes turn pages as before.
///
/// `y` is the content's y at the top of the visible area, as
/// `TimelineScroller` keeps it: 0 at the top, `maxY` at the bottom, and
/// beyond them while the view is pulled past an end.
nonisolated enum DayFlow {
    enum Turn: Equatable, Sendable {
        case previous, next
    }

    /// How far past an end a pull must reach before letting go turns.
    static let distance: CGFloat = 64

    /// A pull past one end: which way it reaches, and whether letting go now
    /// turns the page.
    struct Pull: Equatable, Sendable {
        var turn: Turn
        var isArmed: Bool
    }

    /// The pull at `y`, or nil inside the day (or for an offset that isn't
    /// finite). A day shorter than the view (`maxY` 0) reaches both ways.
    static func pull(y: CGFloat, maxY: CGFloat) -> Pull? {
        guard y.isFinite, maxY.isFinite else { return nil }
        let bottom = max(maxY, 0)
        if y < 0 { return Pull(turn: .previous, isArmed: -y >= distance) }
        if y > bottom { return Pull(turn: .next, isArmed: y - bottom >= distance) }
        return nil
    }

    /// The turn letting go at `y` makes: only one that's armed.
    static func turn(lettingGoAt y: CGFloat, maxY: CGFloat) -> Turn? {
        guard let pull = pull(y: y, maxY: maxY), pull.isArmed else { return nil }
        return pull.turn
    }
}
