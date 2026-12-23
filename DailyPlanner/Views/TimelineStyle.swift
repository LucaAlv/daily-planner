import os
import SwiftData
import SwiftUI

/// The day timeline's component values: blocks, events, the Anytime strip,
/// the now-line and dragging. Built from the tokens in `Tokens.swift`.
enum TimelineStyle {
    /// The backlog bubble on Timeline: about a third of the area under the
    /// bar, never shorter than a few rows, and no wider than a phone on iPad.
    static let bubbleHeightFraction: CGFloat = 0.38
    static let bubbleMinHeight: CGFloat = 240
    static let bubbleMaxWidth: CGFloat = 420

    // MARK: Block shape

    static let cornerRadius = Radius.block
    /// Width of the coloured bar on a block's leading edge.
    static let barWidth: CGFloat = 3
    /// A leftover's bar (`Block.isLeftover`): 4 pt on, 2 pt off from the
    /// block's top, in fixed points so the rhythm holds at every text size.
    static let leftoverBarDash: [CGFloat] = [Spacing.xs, Spacing.half]
    /// The least room a goal keeps after a leftover's "· Task done" before
    /// the words drop, so no lone ellipsis follows them ("Task done…").
    /// At the default size; views scale it with the time's text style.
    static let leftoverGoalMinWidth: CGFloat = 40
    static let horizontalPadding = Spacing.s
    static let verticalPadding = Spacing.xs
    static let shortVerticalPadding = Spacing.half
    /// Between side-by-side columns.
    static let columnGap = Spacing.half
    /// The hour labels' column at the default text size; fits the widest
    /// en_US label ("10:00 AM"). Views scale it with `.caption`.
    static let gutterWidth: CGFloat = 58
    /// Before the gutter.
    static let leadingInset = Spacing.s
    /// Between the hour labels and the block area (the hour grid's spacing).
    static let gutterSpacing = Spacing.s
    static let trailingInset = Spacing.s
    static let contentSpacing = Spacing.xs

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
    static let narrowTitleTrailingPadding = Spacing.half
    /// The checkbox's hit area: the block's leading 44 pt, full height.
    static let checkboxHitWidth: CGFloat = 44

    static let titleFont = TypeScale.blockTitle
    static let shortTitleFont = TypeScale.blockTitleCompact
    static let timeFont = TypeScale.blockTime
    static let checkboxFont = TypeScale.checkbox
    static let shortCheckboxFont = TypeScale.checkboxCompact
    /// The hour labels in the gutter.
    static let hourLabelFont = TypeScale.time

    // MARK: States

    /// See `BlockLook`, shared with Review.
    static func fill(
        _ state: BlockState, in colorScheme: ColorScheme, contrast: ColorSchemeContrast = .standard,
        isLifted: Bool = false
    ) -> Color {
        BlockLook.fill(state, in: colorScheme, contrast: contrast, isLifted: isLifted)
    }

    static func bar(_ state: BlockState) -> Color {
        BlockLook.bar(state)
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
    static let eventLaneGap = Spacing.s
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
    static let allDayRowSpacing = Spacing.half
    static let allDayVerticalPadding = Spacing.xs
    static let allDayTitleFont = TypeScale.label.weight(.medium)
    /// The narrowest an all-day event gets beside others on its line, at the
    /// default text size; scaled with `.caption`. Fits a short title such as
    /// "Founders' Day", so two share an iPhone's line.
    static let allDayEventMinWidth: CGFloat = 112
    /// The "+2" (or collapse) control at the end of the line; scaled with
    /// `.caption`.
    static let allDayMoreWidth: CGFloat = 36
    static let allDayToggleFont = TypeScale.label.weight(.semibold)
    /// Lines shown once the row is expanded before it scrolls, and how many
    /// fit when it does: the part line shows there's more. Accessibility
    /// sizes get fewer, so the row leaves room for the grid.
    static let allDayVisibleLines = (full: 3, capped: 3.5)
    static let allDayVisibleLinesAccessibility = (full: 2, capped: 2.5)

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
    static let anytimeVerticalPadding = Spacing.xs
    /// Rows shown before the strip scrolls, and how many fit when it does: the
    /// half row shows there's more. Accessibility sizes get fewer, so the
    /// strip leaves room for the grid.
    static let anytimeVisibleRows = (full: 3, capped: 3.5)
    static let anytimeVisibleRowsAccessibility = (full: 2, capped: 2.5)
    /// The same on a compact width (iPhone), where the grid has the least
    /// height to give.
    static let anytimeVisibleRowsCompact = (full: 2, capped: 2.5)
    static let anytimeVisibleRowsCompactAccessibility = (full: 1, capped: 1.5)
    /// How much of the page the rows may take once the strip's arrow shows
    /// them all; past it they scroll.
    static let anytimeExpandedFraction: CGFloat = 0.6
    /// The arrow's capsule under "Anytime".
    static let anytimeToggleSize = CGSize(width: 32, height: 22)

    // MARK: Now-line

    static let nowColor = Palette.now
    static let nowLineHeight: CGFloat = 1
    static let nowLabelFont = TypeScale.nowTime
    /// Hour labels this close to now fade out so the time pill can sit there.
    static let nowLabelClearance = 10

    // MARK: Motion

    static let tickAnimation = Motion.standard
    /// Reduce Motion: a plain cross-fade.
    static let reducedTickAnimation = Motion.fade

    // MARK: Dragging blocks

    /// How long a touch holds a block before it lifts.
    static let holdDuration: TimeInterval = 0.3
    /// How far the Mac's pointer moves before a drag starts; the same as the
    /// lift's movement threshold, so a Mac drag starts moving at once.
    static let macDragThreshold: CGFloat = BlockLift<Int>.moveThreshold
    /// Room kept above and below a block a key steps near the visible
    /// area's edge, so the scroll follows it before it touches the edge,
    /// and around a block a menu action placed out of sight.
    static let revealMargin = Spacing.xl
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
    static let dropAnimation = Motion.standard
    /// A cancelled or in-place drag fading back.
    static let cancelAnimation = Motion.fade
    /// The ghost's shadow fading out over the dropped block.
    static let ghostFadeAnimation = Motion.fadeOut
    /// The lift shadow fading in once the hold is recognised.
    static let liftAnimation = Motion.lift
    /// Each 15-minute step of the ghost.
    static let stepAnimation = Motion.step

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
    /// How far above the timeline's top edge a lifted block's pointer must
    /// be to enter the Anytime strip: past a finger's overshoot while it
    /// holds the top edge to scroll earlier. It leaves only
    /// `EdgeAutoScroll.leaveInset` back inside the timeline.
    static let anytimeDropReach: CGFloat = 16
    /// How long after a lift the grid stays held in place on screen, past
    /// the update that hides the strip the lift showed.
    static let gridHoldRelease: Duration = .milliseconds(250)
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

extension BlockEditing {
    /// With the timeline's animations, a plain cross-fade under Reduce Motion.
    /// A move or resize retires the move-and-resize tip.
    init(
        context: ModelContext, undoManager: UndoManager?, failures: SaveFailureHost, reduceMotion: Bool, logger: Logger
    ) {
        self.init(
            context: context, undoManager: undoManager, failures: failures, logger: logger,
            tickAnimation: reduceMotion ? TimelineStyle.reducedTickAnimation : TimelineStyle.tickAnimation,
            dropAnimation: reduceMotion ? TimelineStyle.reducedTickAnimation : TimelineStyle.dropAnimation,
            onReschedule: BlockMoveTip.blockRescheduled
        )
    }
}
