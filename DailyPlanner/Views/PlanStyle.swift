import SwiftUI

/// The Plan tab's component values: capacity bar, empty day, backlog pane,
/// drawer, drop ghost and estimate prompt. Built from the tokens in
/// `Tokens.swift`.
enum PlanStyle {
    // MARK: Capacity bar

    /// Between the label and the bar.
    static let capacitySpacing = Spacing.s
    static let capacityHorizontalPadding = Spacing.l
    static let capacityVerticalPadding = Spacing.s
    static let capacityBarHeight: CGFloat = 6
    /// Monospaced digits, so the label doesn't jiggle as minutes change.
    static let capacityFont = TypeScale.durationCallout
    static let capacityTrack = Color.secondary.opacity(0.2)
    static let capacityFill = Palette.accent
    /// Past the free time, for the fill and the label. Amber like a missed
    /// block: over capacity is a warning, not an error.
    static let overColor = Palette.warning
    /// "Calendar events not counted": quieter than the label, and never amber.
    static let capacityNoteFont = TypeScale.footnote
    static let capacityNoteColor = Color.secondary
    /// Show Calendar or Open Settings beside the note: the note's size, in
    /// the accent like any button.
    static let capacityActionFont = TypeScale.footnote.weight(.medium)
    /// How far its hit area reaches above and below the text: about a 44 pt
    /// target on iOS at the default size.
    static let capacityActionOutset = Spacing.m

    // MARK: Empty day

    static let emptyTitleFont = TypeScale.subhead
    static let emptyHintFont = TypeScale.footnote
    /// The empty strip's hint scales down this far before it truncates, so
    /// "anytime" isn't the word cut off.
    static let hintMinimumScale: CGFloat = 0.85

    // MARK: Backlog pane

    /// Scaled with the text.
    static let backlogWidth: CGFloat = 280
    /// The backlog pane's header and the switch bar over the timeline beside
    /// it, which line up across the divider; scaled with `.headline`.
    static let paneHeaderHeight: CGFloat = 48
    static let dragPreviewWidth: CGFloat = 240
    static let dragPreviewPadding = Spacing.m

    // MARK: Drawer (iPhone)

    /// The header alone; scaled with the text. With the margins, also the
    /// room kept below the timeline's last hour, so it scrolls clear of the
    /// peeking drawer.
    static let drawerPeekHeight: CGFloat = 60
    static let drawerMediumFraction: CGFloat = 0.45
    static let drawerLargeFraction: CGFloat = 0.9
    /// Quick entry's card radius and margins: the two float alike.
    static let drawerCornerRadius = Radius.card
    static let drawerSideMargin = Spacing.l
    static let drawerBottomMargin = Spacing.s
    static let drawerHeaderSpacing = Spacing.s
    static let drawerShadow = Color.black.opacity(0.15)
    static let drawerShadowRadius: CGFloat = 8
    static let drawerShadowY: CGFloat = 2

    // MARK: Estimate prompt

    /// The estimate prompt's height on iOS until its content is measured,
    /// which then sets the sheet's detent and the iPad popover's height.
    static let promptHeight: CGFloat = 210
    /// The Mac's sheet, which has no detents, and the popover on the Mac and
    /// a regular-width iPad.
    static let promptWidth: CGFloat = 400
    /// The popover sits above the grid's drop slot, pointing down at it: a
    /// full-width slot leaves no room beside it. The system flips it when
    /// there's no room above. The platforms read the edge oppositely
    /// (checked in the running apps): on the Mac it names the side of the
    /// slot the popover goes on, on iPad the popover's edge with the arrow.
    #if os(macOS)
    static let gridPromptArrowEdge = Edge.top
    #else
    static let gridPromptArrowEdge = Edge.bottom
    #endif
    /// Below the Anytime strip, pointing up at its block column.
    #if os(macOS)
    static let stripPromptArrowEdge = Edge.bottom
    #else
    static let stripPromptArrowEdge = Edge.top
    #endif
    static let promptSpacing = Spacing.l
    static let promptTitleSpacing = Spacing.xs

    // MARK: Drop ghost

    /// A task with no estimate draws this long until its prompt is answered.
    static let unknownEstimateGhostMinutes = 30
    static let ghostFill = Palette.accent.opacity(0.15)
    static let ghostStroke = Palette.accent
    /// A new task that logs work already done: the done block's grey bar.
    static let logGhostStroke = BlockLook.bar(.done)
    static let ghostStrokeWidth: CGFloat = 1.5
    static let ghostDash: [CGFloat] = [5, 3]
    static let ghostFont = TypeScale.label.weight(.medium)
    static let ghostPadding = Spacing.s

    // MARK: Landing

    /// How long a row that just landed in the Anytime strip stays tinted.
    static let landingTintDuration: Duration = .seconds(1)
    /// The tint's fade; Reduce Motion drops it.
    static let landingFade = Motion.linger

    // MARK: Motion

    static func drawerAnimation(reduceMotion: Bool) -> Animation {
        Motion.settle(reduceMotion: reduceMotion)
    }

    /// The bar filling as blocks are added, moved or resized; Reduce Motion
    /// cross-fades like the timeline's tick.
    static func capacityAnimation(reduceMotion: Bool) -> Animation {
        Motion.standard(reduceMotion: reduceMotion)
    }
}
