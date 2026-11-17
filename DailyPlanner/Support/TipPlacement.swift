import CoreGraphics

/// Where a hint drawn across the timeline's width goes beside the block it
/// points at: in the free space right under it, or else right above it,
/// never over another block or event, whose taps and drags it would take.
nonisolated enum TipPlacement: Equatable {
    /// The tip's top edge, under its block.
    case below(top: CGFloat)
    /// The tip's bottom edge, above its block.
    case above(bottom: CGFloat)

    /// The first side where a tip of `height` fits `gap` away from `anchor`
    /// (its block's top...bottom), inside `0...contentHeight` and at least
    /// `gap` away from each of `obstacles` (the other items' top...bottom).
    /// Below first, the way a reader goes on. Nil when neither side has room.
    static func free(
        anchor: ClosedRange<CGFloat>, height: CGFloat, gap: CGFloat,
        obstacles: [ClosedRange<CGFloat>], contentHeight: CGFloat
    ) -> TipPlacement? {
        func isFree(_ top: CGFloat, _ bottom: CGFloat) -> Bool {
            top >= 0 && bottom <= contentHeight
                && !obstacles.contains { $0.lowerBound < bottom + gap && $0.upperBound > top - gap }
        }
        let belowTop = anchor.upperBound + gap
        if isFree(belowTop, belowTop + height) { return .below(top: belowTop) }
        let aboveBottom = anchor.lowerBound - gap
        if isFree(aboveBottom - height, aboveBottom) { return .above(bottom: aboveBottom) }
        return nil
    }
}
