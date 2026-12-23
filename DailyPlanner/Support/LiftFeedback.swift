/// What a lifted block's iOS haptics follow, kept apart from the view so
/// which change gives which tap is testable:
///
/// - A firm tap when a block lifts, a tick per grid step of its preview, and
///   a rigid tap when it reaches a bound.
/// - No step ticks while the grid auto-scrolls, where they would run into a
///   buzz.
/// - One tick when the block enters the Anytime strip, and none when it
///   leaves. While the strip is lit nothing else taps: the preview is hidden,
///   but it still steps under a finger resting at the edge.
nonisolated struct LiftFeedback<ID: Hashable>: Equatable {
    enum Tap: Hashable {
        case lift
        case step
        case limit
        case strip
    }

    /// The lifted block and where it would land; nil when none is lifted.
    var preview: BlockLift<ID>.Preview?
    var isAutoScrolling = false
    /// The Anytime strip is lit for the lifted block (`LiftPointer.isOverStrip`).
    var isOverStrip = false

    /// The taps for the change from `old` to this.
    func taps(from old: Self) -> Set<Tap> {
        var taps: Set<Tap> = []
        if old.preview == nil, preview != nil { taps.insert(.lift) }
        if let was = old.step, let step, was != step { taps.insert(.step) }
        if old.isAtLimit == false, isAtLimit == true { taps.insert(.limit) }
        if !old.isOverStrip, isOverStrip { taps.insert(.strip) }
        return taps
    }

    /// The preview's start and length, while its steps tick.
    private var step: [Int]? {
        guard let preview, !isAutoScrolling, !isOverStrip else { return nil }
        return [preview.startMinute, preview.minutes]
    }

    /// Whether the preview has stopped at a bound. Nil while the strip has
    /// the block, so one still at a bound as it leaves doesn't tap again.
    private var isAtLimit: Bool? {
        isOverStrip ? nil : preview?.isAtLimit ?? false
    }
}
