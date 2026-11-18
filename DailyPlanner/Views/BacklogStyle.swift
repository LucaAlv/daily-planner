import SwiftUI

/// The visual values of the backlog rows and the quick-entry estimate chips,
/// kept in one place until DESIGN.md exists (see docs/TODOS.md).
enum BacklogStyle {
    // MARK: Rows

    /// Between the title and the trailing estimate.
    static let rowSpacing: CGFloat = 12
    /// A minimum, so short estimates and markers line up; longer estimates
    /// widen their own row. `BacklogRow` scales it with Dynamic Type.
    static let trailingMinWidth: CGFloat = 52
    /// Subtle by size rather than contrast; `.tertiary` is too faint to see.
    static let markerFont = Font.caption

    // MARK: Recently Completed

    /// The Mac's sheet, which otherwise opens at its content's minimum.
    static let completedSheetMinWidth: CGFloat = 380
    static let completedSheetMinHeight: CGFloat = 420

    // MARK: Quick entry

    /// Between the chip row and the field.
    static let entrySpacing: CGFloat = 4
    static let chipSpacing: CGFloat = 4
    static let chipFont = Font.subheadline
    static let chipHorizontalPadding: CGFloat = 8
    static let chipVerticalPadding: CGFloat = 6
    static let pressedOpacity: Double = 0.6
    /// iOS tap target; the visible capsule stays about 30 pt tall.
    static let chipHitHeight: CGFloat = 44
    /// Fits "10h 45m" at the default text size, so the Stepper's buttons don't
    /// move as the value grows; `EstimatePicker` scales it with Dynamic Type.
    static let stepperValueWidth: CGFloat = 64
    /// The save-failure message under the field.
    static let saveErrorFont = Font.footnote

    // MARK: Motion

    /// Chip fills, the Stepper appearing and the clear after a capture move
    /// like the timeline's tick.
    static func choiceAnimation(reduceMotion: Bool) -> Animation {
        reduceMotion ? TimelineStyle.reducedTickAnimation : TimelineStyle.tickAnimation
    }
}

/// A quiet estimate chip: plain secondary text, or an accent capsule when
/// selected. The caller adds the `.isSelected` trait; a style can't.
struct EstimateChipStyle: ButtonStyle {
    var isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(BacklogStyle.chipFont)
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
            .padding(.horizontal, BacklogStyle.chipHorizontalPadding)
            .padding(.vertical, BacklogStyle.chipVerticalPadding)
            .background {
                if isSelected { Capsule().fill(Color.accentColor) }
            }
            .opacity(configuration.isPressed ? BacklogStyle.pressedOpacity : 1)
            #if os(iOS)
            .frame(minHeight: BacklogStyle.chipHitHeight)
            #endif
            // The padding counts too, not just the label's glyphs.
            .contentShape(Rectangle())
    }
}
