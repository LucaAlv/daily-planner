import Foundation

/// How long a block counts as wherever its length is used: at least a minute,
/// so a corrupt zero or negative length still draws and takes room, and at
/// most a day, so a huge synced one can't overflow a sum or an end minute.
nonisolated enum BlockLength {
    static let range = 1...(24 * 60)

    static func clamped(_ minutes: Int) -> Int {
        min(max(minutes, range.lowerBound), range.upperBound)
    }

    /// The end minute of a block starting at `start`: `start` plus the
    /// clamped length, held at `Int.max` so a corrupt synced start can't
    /// trap either.
    static func end(start: Int, minutes: Int) -> Int {
        start.addingSaturating(clamped(minutes))
    }
}

// MARK: - Saturating arithmetic

nonisolated extension Int {
    /// `self + other`, held at `Int.max` or `Int.min` instead of trapping.
    func addingSaturating(_ other: Int) -> Int {
        let (sum, overflow) = addingReportingOverflow(other)
        return overflow ? (other < 0 ? .min : .max) : sum
    }
}

nonisolated extension Sequence<Int> {
    /// The sum with each step saturating (`addingSaturating`), so it never
    /// traps. A step isn't sticky: a later value of the other sign moves the
    /// sum off the limit again.
    func saturatingSum() -> Int {
        reduce(0) { $0.addingSaturating($1) }
    }
}
