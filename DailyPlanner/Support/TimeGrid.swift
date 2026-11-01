import Foundation

/// The 15-minute grid that estimates step along and block drags snap to.
nonisolated enum TimeGrid {
    static let step = 15

    /// `minutes` rounded to the nearest grid step, halves away from zero.
    static func snapped(_ minutes: Double) -> Int {
        Int((minutes / Double(step)).rounded()) * step
    }
}
