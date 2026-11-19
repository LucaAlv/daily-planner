import SwiftUI

/// The backlog's component values: rows, Recently Completed and the
/// quick-entry estimate chips. Built from the tokens in `Tokens.swift`.
enum BacklogStyle {
    // MARK: Rows

    /// Between the title and the trailing estimate.
    static let rowSpacing = Spacing.m
    /// Between the title and the estimate under it, at accessibility sizes.
    static let stackedSpacing = Spacing.xs
    /// Title lines at accessibility sizes, where a line holds a word or two.
    static let stackedTitleLines = 4
    /// A minimum, so short estimates and markers line up; longer estimates
    /// widen their own row. `BacklogRow` scales it with Dynamic Type.
    static let trailingMinWidth: CGFloat = 52
    static let titleFont = TypeScale.body
    static let estimateFont = TypeScale.duration
    /// Subtle by size rather than contrast; `.tertiary` is too faint to see.
    static let markerFont = TypeScale.label

    // MARK: Recently Completed

    /// The Mac's sheet, which otherwise opens at its content's minimum.
    static let completedSheetMinWidth: CGFloat = 380
    static let completedSheetMinHeight: CGFloat = 420

    // MARK: Quick entry

    /// Between the chip row and the field.
    static let entrySpacing = Spacing.s
    static let chipSpacing = Spacing.s
    static let chipFont = TypeScale.control
    static let chipHorizontalPadding = Spacing.m
    static let chipVerticalPadding = Spacing.xs
    static let pressedOpacity: Double = 0.6
    /// iOS tap target; the visible capsule stays about 28 pt tall.
    static let chipHitHeight: CGFloat = 44
    /// Fits "10h 45m" at the default text size, so the Stepper's buttons don't
    /// move as the value grows; `EstimatePicker` scales it with Dynamic Type.
    static let stepperValueWidth: CGFloat = 64
    /// The save-failure message under the field.
    static let saveErrorFont = TypeScale.footnote

    // MARK: Motion

    /// Chip fills, the Stepper appearing, the clear after a capture and the
    /// new row landing move like the timeline's tick.
    static func choiceAnimation(reduceMotion: Bool) -> Animation {
        Motion.standard(reduceMotion: reduceMotion)
    }
}

/// An estimate chip: an accent-tinted capsule with accent text, so it reads
/// as a button, or a solid accent capsule with white text when selected. The
/// caller adds the `.isSelected` trait; a style can't.
struct EstimateChipStyle: ButtonStyle {
    var isSelected: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(BacklogStyle.chipFont)
            .foregroundStyle(isSelected ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(Palette.accent))
            .padding(.horizontal, BacklogStyle.chipHorizontalPadding)
            .padding(.vertical, BacklogStyle.chipVerticalPadding)
            .background {
                Capsule().fill(isSelected ? Palette.accentFill : Palette.accentWash(in: colorScheme))
            }
            .opacity(configuration.isPressed ? BacklogStyle.pressedOpacity : 1)
            .saturation(isEnabled ? 1 : 0)
            #if os(iOS)
            .frame(minHeight: BacklogStyle.chipHitHeight)
            #endif
            // The padding counts too, not just the label's glyphs.
            .contentShape(Rectangle())
    }
}
