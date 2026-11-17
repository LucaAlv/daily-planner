import Foundation

/// What a key press does to the focused block on a day timeline, with a
/// hardware keyboard on Mac and iPad: ⌥↑/⌥↓ move it one grid step earlier or
/// later, ⌥⇧↑/⌥⇧↓ make it one step shorter or longer, and return opens its
/// task, like a tap.
///
/// A step is `BlockDrag.steppedStart`/`steppedMinutes`, the same as
/// VoiceOver's actions: the next 15-minute line, clamped to the drawn hour
/// range and midnight like a drag. ⌘ or ⌃ with any of these leaves the key
/// to the system (⌘↑ scrolls to the top, ⌃↑ is Mission Control), and so does
/// ⌥ or ⇧ with return.
///
/// A single press saves its step at once. A held key steps the block's drag
/// preview instead (`BlockLift.step`) and saves once on key up, so a hold
/// doesn't write and announce at the key-repeat rate.
nonisolated enum BlockKeyCommand: Equatable {
    /// -1 is earlier, 1 later.
    case move(by: Int)
    /// -1 is shorter, 1 longer.
    case resize(by: Int)
    case open

    enum Key {
        case up
        case down
        case `return`
    }

    struct Modifiers: OptionSet {
        let rawValue: Int
        static let option = Modifiers(rawValue: 1 << 0)
        static let shift = Modifiers(rawValue: 1 << 1)
        static let command = Modifiers(rawValue: 1 << 2)
        static let control = Modifiers(rawValue: 1 << 3)
    }

    /// A block's new start or length.
    enum Change: Equatable {
        case move(to: Int)
        case resize(to: Int)

        /// What VoiceOver says once the change is saved, for a block at
        /// `start` of `minutes`: only the value the change keeps is read, so
        /// the times before or after the save both work.
        func announcement(start: Int, minutes: Int) -> String {
            switch self {
            case .move(let newStart):
                let end = BlockLength.end(start: newStart, minutes: minutes)
                return "Moved to \(TimelineHours.label(forMinute: newStart)) to \(TimelineHours.label(forMinute: end))"
            case .resize(let newMinutes):
                return "Ends at \(TimelineHours.label(forMinute: BlockLength.end(start: start, minutes: newMinutes)))"
            }
        }
    }

    /// Nil for any other combination: a plain arrow still moves focus or
    /// scrolls, and ⇧↑ without ⌥ is left alone.
    init?(key: Key, modifiers: Modifiers) {
        switch key {
        case .return:
            guard modifiers.isEmpty else { return nil }
            self = .open
        case .up, .down:
            let direction = key == .up ? -1 : 1
            switch modifiers {
            case [.option]: self = .move(by: direction)
            case [.option, .shift]: self = .resize(by: direction)
            default: return nil
            }
        }
    }

    /// The move or resize a press makes, as a step's direction; nil for open.
    var step: (isResize: Bool, direction: Int)? {
        switch self {
        case .move(let direction): (false, direction)
        case .resize(let direction): (true, direction)
        case .open: nil
        }
    }

    /// The change a move or resize makes to a block at `start` of `minutes`
    /// on a timeline drawing `bounds`, or nil when it changes nothing (at a
    /// bound, or at the shortest length) and for `open`.
    func change(start: Int, minutes: Int, bounds: Range<Int>) -> Change? {
        switch self {
        case .move(let direction):
            let new = BlockDrag.steppedStart(start: start, minutes: minutes, by: direction, bounds: bounds)
            return new == start ? nil : .move(to: new)
        case .resize(let direction):
            let new = BlockDrag.steppedMinutes(start: start, minutes: minutes, by: direction, bounds: bounds)
            return new == minutes ? nil : .resize(to: new)
        case .open:
            return nil
        }
    }

    /// The scroll offset (content y at the top of the visible area) that
    /// brings `span` (content y) into view after a key step, with `margin`
    /// points around it where they fit, or nil when it's already in view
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
