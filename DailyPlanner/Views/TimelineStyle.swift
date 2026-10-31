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
    /// barely visible and done and missed blend together.
    static func fill(_ state: BlockState, in colorScheme: ColorScheme) -> Color {
        let dark = colorScheme == .dark
        return switch state {
        case .upcoming: .accentColor.opacity(dark ? 0.28 : 0.14)
        case .current: .accentColor.opacity(dark ? 0.42 : 0.24)
        case .missed: .secondary.opacity(dark ? 0.26 : 0.12)
        case .done: .secondary.opacity(dark ? 0.14 : 0.08)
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
}
