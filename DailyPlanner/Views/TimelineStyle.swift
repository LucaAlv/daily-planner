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
    /// The hour labels' column at the default text size; fits the widest
    /// en_US label ("10:00 AM"). Views scale it with `.caption`.
    static let gutterWidth: CGFloat = 58
    /// Before the gutter.
    static let leadingInset: CGFloat = 8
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
    /// Narrower columns show only the checkbox, or a clipped title where
    /// there's none.
    static let titleMinWidth: CGFloat = 64
    /// A narrow column's title (a clipped block title, a narrow event's) runs
    /// this close to the trailing edge.
    static let narrowTitleTrailingPadding: CGFloat = 2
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

    /// The width right of the gutter that blocks and the event lane share,
    /// from `width`, the width inside the timeline's leading inset. One rule
    /// for `DayTimeline` and Plan's empty-day hint, so the hint centres in the
    /// blocks column.
    static func contentWidth(_ width: CGFloat, gutterWidth: CGFloat) -> CGFloat {
        max(0, width - gutterWidth - gutterSpacing - trailingInset)
    }

    // MARK: Calendar events

    /// Between the block area and the event lane.
    static let eventLaneGap: CGFloat = 6
    /// Narrower event columns show only the fill; scaled with `.caption2`.
    static let eventNarrowTitleMinWidth: CGFloat = 40
    static let eventNarrowTrailingPadding = narrowTitleTrailingPadding
    /// Grey like a missed or done block, told apart by the hairline, the
    /// calendar's colour on the bar and the missing checkbox.
    static func eventFill(in colorScheme: ColorScheme) -> Color {
        .secondary.opacity(colorScheme == .dark ? 0.2 : 0.1)
    }
    static let eventStrokeWidth: CGFloat = 0.5
    /// An event shown as Free (plan-calendar-events D10): half the busy fill
    /// and a dashed outline in place of the hairline, so a sighted user sees
    /// why Add to … lands on it but steps over a busy one. `.secondary` is a
    /// hierarchical style, so the outline darkens under Increased Contrast.
    static func eventFreeFill(in colorScheme: ColorScheme) -> Color {
        .secondary.opacity(colorScheme == .dark ? 0.1 : 0.05)
    }
    static let eventFreeStrokeWidth: CGFloat = 1
    static let eventFreeDash: [CGFloat] = [4, 3]
    static func eventBar(_ color: CalendarEvent.RGB?) -> Color {
        guard let color else { return .secondary.opacity(eventBarOpacity) }
        return Color(.sRGB, red: color.red, green: color.green, blue: color.blue).opacity(eventBarOpacity)
    }
    static let eventBarOpacity = 0.85

    /// One all-day row at the default text size; scaled with `.caption`.
    static let allDayRowHeight: CGFloat = 24
    static let allDayRowSpacing: CGFloat = 2
    static let allDayVerticalPadding: CGFloat = 4
    static let allDayTitleFont = Font.caption.weight(.medium)
    /// Rows shown before the row scrolls, and how many fit when it does: the
    /// half row shows there's more. Accessibility sizes get fewer, so the row
    /// leaves room for the grid.
    static let allDayVisibleRows = (full: 2, capped: 2.5)
    static let allDayVisibleRowsAccessibility = (full: 1, capped: 1.5)

    // MARK: Anytime strip

    /// One row at the default text size; scaled with `.subheadline`. On iOS a
    /// row meets the 44 pt touch target, since no time scale sets its height.
    static var anytimeRowHeight: CGFloat {
        #if os(iOS)
        44
        #else
        32
        #endif
    }
    static let anytimeVerticalPadding: CGFloat = 4
    /// Rows shown before the strip scrolls, and how many fit when it does: the
    /// half row shows there's more. Accessibility sizes get fewer, so the
    /// strip leaves room for the grid.
    static let anytimeVisibleRows = (full: 3, capped: 3.5)
    static let anytimeVisibleRowsAccessibility = (full: 2, capped: 2.5)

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
    /// Room kept above and below a block a key steps near the visible
    /// area's edge, so the scroll follows it before it touches the edge,
    /// and around a block a menu action placed out of sight.
    static let revealMargin: CGFloat = 24
    /// Touch: the bottom 12 pt resize a block, on blocks at least 30 pt
    /// tall; a hold on a shorter one moves it, and its selection grabber
    /// resizes it (`resizeHandleSide`). Mac: the bottom 6 pt, at most a
    /// third of the block. Fixed points, not scaled with Dynamic Type.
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
    /// Plan's drawer handle.
    static let grabberSize = CGSize(width: 24, height: 3)
    /// The resize cue, an accent capsule centred on the bottom edge of the
    /// ghost and of a selected block, so on a 15-minute block it doesn't
    /// cross the title. A ring of the background colour sets it off from
    /// the block and whatever lies below.
    static let resizeGrabberSize = CGSize(width: 24, height: 5)
    static let resizeGrabberRingWidth: CGFloat = 1.5
    /// The resize grabber's height with its ring.
    static var resizeGrabberOuterHeight: CGFloat { resizeGrabberSize.height + 2 * resizeGrabberRingWidth }

    // MARK: Selection (touch)

    /// The side of a selected block's grabber target, centred on its bottom
    /// edge and reaching past it (`ResizeHandle`).
    static let resizeHandleSide: CGFloat = 44
    /// The outline that marks the selected block.
    static let selectionStrokeWidth: CGFloat = 1.5
}
