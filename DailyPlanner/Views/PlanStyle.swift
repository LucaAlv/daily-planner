import SwiftUI

/// The visual values of the Plan tab's planning step (capacity bar, empty day,
/// backlog pane, drawer, drop ghost and estimate prompt), kept in one place
/// until DESIGN.md exists (see docs/TODOS.md).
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
    /// "Calendar events not counted": quieter than the label, and never amber.
    static let capacityNoteFont = Font.footnote
    static let capacityNoteColor = Color.secondary

    // MARK: Empty day

    static let emptyTitleFont = Font.subheadline
    static let emptyHintFont = Font.footnote
    /// The empty strip's hint scales down this far before it truncates, so
    /// "anytime" isn't the word cut off.
    static let hintMinimumScale: CGFloat = 0.85

    // MARK: Backlog pane

    /// Scaled with the text.
    static let backlogWidth: CGFloat = 280
    static let dragPreviewWidth: CGFloat = 240
    static let dragPreviewPadding: CGFloat = 12

    // MARK: Drawer (iPhone)

    /// The header alone; scaled with the text. Also the room kept below the
    /// timeline, so its last hour scrolls clear of the peeking drawer.
    static let drawerPeekHeight: CGFloat = 60
    static let drawerMediumFraction: CGFloat = 0.45
    static let drawerLargeFraction: CGFloat = 0.9
    static let drawerCornerRadius: CGFloat = 16
    static let drawerHeaderSpacing: CGFloat = 8
    static let drawerShadow = Color.black.opacity(0.15)
    static let drawerShadowRadius: CGFloat = 8
    static let drawerShadowY: CGFloat = -2

    // MARK: Estimate prompt

    /// Fits the question, the chips and the buttons at the default text size;
    /// `.medium` is the second detent for larger ones.
    static let promptHeight: CGFloat = 210
    /// The Mac's sheet, which has no detents.
    static let promptWidth: CGFloat = 400
    static let promptSpacing: CGFloat = 16
    static let promptTitleSpacing: CGFloat = 4

    // MARK: Drop ghost

    /// A task with no estimate draws this long until its prompt is answered.
    static let unknownEstimateGhostMinutes = 30
    static let ghostFill = Color.accentColor.opacity(0.15)
    static let ghostStroke = Color.accentColor
    static let ghostStrokeWidth: CGFloat = 1.5
    static let ghostDash: [CGFloat] = [5, 3]
    static let ghostFont = Font.caption.weight(.medium)
    static let ghostPadding: CGFloat = 6

    // MARK: Landing

    /// How long a row that just landed in the Anytime strip stays tinted.
    static let landingTintDuration: Duration = .seconds(1)
    /// The tint's fade; Reduce Motion drops it.
    static let landingFade = Animation.easeOut(duration: 0.4)

    // MARK: Motion

    static func drawerAnimation(reduceMotion: Bool) -> Animation {
        reduceMotion ? TimelineStyle.reducedTickAnimation : .snappy
    }

    /// The bar filling as blocks are added, moved or resized; Reduce Motion
    /// cross-fades like the timeline's tick.
    static func capacityAnimation(reduceMotion: Bool) -> Animation {
        reduceMotion ? TimelineStyle.reducedTickAnimation : TimelineStyle.dropAnimation
    }
}
