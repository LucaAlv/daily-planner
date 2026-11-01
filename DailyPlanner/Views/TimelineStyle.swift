import SwiftUI

/// The visual values of the day timeline's blocks and now-line, kept in one
/// place until DESIGN.md exists (see docs/TODOS.md).
enum TimelineStyle {
    // MARK: Block shape

    static let cornerRadius: CGFloat = 5
    /// Width of the coloured bar on a block's leading edge.
    static let barWidth: CGFloat = 3
    static let horizontalPadding: CGFloat = 6
    static let verticalPadding: CGFloat = 3
    static let shortVerticalPadding: CGFloat = 1
    /// Between side-by-side columns.
    static let columnGap: CGFloat = 2
    /// Between the hour labels and the block area (the hour grid's spacing).
    static let gutterSpacing: CGFloat = 8
    static let trailingInset: CGFloat = 8
    static let contentSpacing: CGFloat = 4

    static var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    // MARK: Content by size

    /// Blocks shorter than this get the compact fonts and padding.
    static let shortMinutes = 30
    /// Title plus the time range needs this much room at the default text
    /// size; `BlockContent` scales it with Dynamic Type.
    static let fullContentMinHeight: CGFloat = 44
    /// Like the height, `BlockContent` scales both widths with Dynamic Type.
    static let fullContentMinWidth: CGFloat = 120
    /// Narrower columns show only the checkbox.
    static let titleMinWidth: CGFloat = 64
    /// The checkbox's hit area: the block's leading 44 pt, full height.
    static let checkboxHitWidth: CGFloat = 44

    static let titleFont = Font.subheadline.weight(.medium)
    static let shortTitleFont = Font.caption2.weight(.medium)
    static let timeFont = Font.caption2.monospacedDigit()
    static let checkboxFont = Font.body
    static let shortCheckboxFont = Font.footnote

    // MARK: States

    /// Dark mode needs about twice the opacity: the same tint on black is
    /// barely visible and done and missed blend together. A lifted block
    /// adds a little on top.
    static func fill(_ state: BlockState, in colorScheme: ColorScheme, isLifted: Bool = false) -> Color {
        let dark = colorScheme == .dark
        let lift = isLifted ? (dark ? 0.08 : 0.06) : 0
        return switch state {
        case .upcoming: .accentColor.opacity((dark ? 0.28 : 0.14) + lift)
        case .current: .accentColor.opacity((dark ? 0.42 : 0.24) + lift)
        case .missed: .secondary.opacity((dark ? 0.26 : 0.12) + lift)
        case .done: .secondary.opacity((dark ? 0.14 : 0.08) + lift)
        }
    }

    static func bar(_ state: BlockState) -> Color {
        switch state {
        case .upcoming, .current: .accentColor
        case .missed: .orange.opacity(0.8)
        case .done: .secondary.opacity(0.4)
        }
    }

    // MARK: Now-line

    static let nowColor = Color.red
    static let nowLineHeight: CGFloat = 1
    static let nowLabelFont = Font.caption2.weight(.semibold).monospacedDigit()
    /// Hour labels this close to now fade out so the time pill can sit there.
    static let nowLabelClearance = 10

    // MARK: Motion

    static let tickAnimation = Animation.snappy(duration: 0.2)
    /// Reduce Motion: a plain cross-fade.
    static let reducedTickAnimation = Animation.easeInOut(duration: 0.2)

    // MARK: Dragging blocks

    /// How long a touch holds a block before it lifts.
    static let holdDuration: TimeInterval = 0.3
    /// How far the Mac's pointer moves before a drag starts; the same as the
    /// lift's movement threshold, so a Mac drag starts moving at once.
    static let macDragThreshold: CGFloat = BlockLift<Int>.moveThreshold
    /// Touch: the bottom 12 pt resize a block, on blocks at least 30 pt
    /// tall; shorter ones only move. Mac: the bottom 6 pt, at most a third
    /// of the block. Fixed points, not scaled with Dynamic Type.
    static func resizeZoneHeight(blockHeight: CGFloat) -> CGFloat {
        #if os(iOS)
        blockHeight >= 30 ? 12 : 0
        #else
        min(6, blockHeight / 3)
        #endif
    }

    /// The other blocks' columns settling after a drop.
    static let dropAnimation = Animation.snappy(duration: 0.2)
    /// A cancelled or in-place drag fading back.
    static let cancelAnimation = Animation.easeInOut(duration: 0.2)
    /// The ghost's shadow fading out over the dropped block.
    static let ghostFadeAnimation = Animation.easeOut(duration: 0.15)
    /// The lift shadow fading in once the hold is recognised.
    static let liftAnimation = Animation.snappy(duration: 0.15)
    /// Each 15-minute step of the ghost.
    static let stepAnimation = Animation.snappy(duration: 0.12)

    /// The block left behind during a move.
    static let originOpacity = 0.35
    static let liftShadowRadius: CGFloat = 6
    static let liftShadowY: CGFloat = 2
    static func liftShadow(in colorScheme: ColorScheme) -> Color {
        .black.opacity(colorScheme == .dark ? 0.45 : 0.16)
    }
    /// Dark mode only: the shadow alone barely shows on black.
    static let liftStroke = Color.white.opacity(0.12)
    static let liftStrokeWidth: CGFloat = 0.5
    /// The resize cue, centred just above the ghost's bottom edge.
    static let grabberSize = CGSize(width: 24, height: 3)
    static let grabberInset: CGFloat = 3
}
