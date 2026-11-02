import SwiftUI

/// The visual values of the Plan tab's planning step (so far the capacity bar
/// and the empty day; the backlog pane, drawer, drop ghost and estimate prompt
/// add theirs here), kept in one place until DESIGN.md exists (see
/// docs/TODOS.md).
enum PlanStyle {
    // MARK: Capacity bar

    /// Between the label and the bar.
    static let capacitySpacing: CGFloat = 6
    static let capacityHorizontalPadding: CGFloat = 16
    static let capacityVerticalPadding: CGFloat = 8
    static let capacityBarHeight: CGFloat = 6
    /// Monospaced digits, so the label doesn't jiggle as minutes change.
    static let capacityFont = Font.subheadline.monospacedDigit()
    static let capacityTrack = Color.secondary.opacity(0.2)
    static let capacityFill = Color.accentColor
    /// Past the free time, for the fill and the label. Amber like a missed
    /// block: over capacity is a warning, not an error.
    static let overColor = Color.orange

    // MARK: Empty day

    static let emptyTitleFont = Font.subheadline
    static let emptyHintFont = Font.footnote

    // MARK: Motion

    /// The bar filling as blocks are added, moved or resized; Reduce Motion
    /// cross-fades like the timeline's tick.
    static func capacityAnimation(reduceMotion: Bool) -> Animation {
        reduceMotion ? TimelineStyle.reducedTickAnimation : TimelineStyle.dropAnimation
    }
}
