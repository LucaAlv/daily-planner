import Foundation

/// The 15-minute grid that estimates step along and block drags snap to.
nonisolated enum TimeGrid {
    static let step = 15

    /// `minutes` rounded to the nearest grid step, halves away from zero.
    /// NaN gives 0 and huge or infinite values saturate, so a corrupt input
    /// (say, a zero scale in drag or drop math) can't trap `Int(_:)`.
    static func snapped(_ minutes: Double) -> Int {
        guard !minutes.isNaN else { return 0 }
        let saturated = min(max(minutes, -saturationMinutes), saturationMinutes)
        return Int((saturated / Double(step)).rounded()) * step
    }

    /// Far past any day, and far inside `Int`'s range.
    private static let saturationMinutes = 1_000_000.0
}
