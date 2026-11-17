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
}
