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
    /// The goal's name under a task's title.
    static let goalFont = TypeScale.footnote
    static let goalSpacing = Spacing.half
    /// A step under the title, so the card reads title first.
    static let estimateFont = TypeScale.durationCallout
    /// Between a row's cards on iOS.
    static let cardSpacing = Spacing.s
    /// Inside a card on iOS: the system list's own row insets, measured,
    /// moved into the row so its content spans the card. The reorder's
    /// lifted preview is the content's shape, and with the list's insets
    /// around it the card shrank to its middle while it moved.
    static let cardPadding = EdgeInsets(top: 15, leading: Spacing.l + Spacing.xs, bottom: 15, trailing: Spacing.l + Spacing.xs)
    /// "9 tasks · 5h 15m estimated" under the title.
    static let summaryFont = TypeScale.durationCallout

    // MARK: Checkbox

    static let checkboxFont = TypeScale.checkboxLarge
    static let checkboxSpacing = Spacing.m
    /// The tap target, and how much of it is taken back out of the layout so
    /// the row keeps its height and the circle its place.
    static let checkboxHit: CGFloat = 44
    static let checkboxOutset = Spacing.s + Spacing.half
    /// How long a tick shows before the row leaves; a second tap undoes it.
    static let tickHold: Duration = .milliseconds(450)

    // MARK: Landing

    /// How long a captured row keeps its tint.
    static let landingTintDuration: Duration = .seconds(1)
    /// The tint's fade; Reduce Motion drops it.
    static let landingFade = Motion.linger

    // MARK: Recently Completed

    /// The Mac's sheet, which otherwise opens at its content's minimum.
    static let completedSheetMinWidth: CGFloat = 380
    static let completedSheetMinHeight: CGFloat = 420

    // MARK: Quick entry

    /// Between the chip row and the field. On iOS both are 44 pt targets
    /// already, so they sit flush inside the card.
    #if os(iOS)
    static let entrySpacing: CGFloat = 0
    #else
    static let entrySpacing = Spacing.s
    #endif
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
    /// Inside the glass card on iOS: around the chips and the field.
    static let entryCardPadding = Spacing.m
    static let entryCardVerticalPadding = Spacing.xs
    /// The field's line: a full tap target.
    static let entryFieldHeight: CGFloat = 44
    static let entryGlyphFont = TypeScale.body.weight(.medium)
    static let sendFont = TypeScale.glyphLarge
    /// The send button's target reaches into the card's padding.
    static let sendOutset = Spacing.s
    /// The save-failure message under the field.
    static let saveErrorFont = TypeScale.footnote
    static let saveErrorSpacing = Spacing.s

    // MARK: Motion

    /// Chip fills, the Stepper appearing, the clear after a capture and the
    /// new row landing move like the timeline's tick.
    static func choiceAnimation(reduceMotion: Bool) -> Animation {
        Motion.standard(reduceMotion: reduceMotion)
    }
}

/// An estimate chip, also Review's and Close the Week's outcome chips: an
/// accent-tinted capsule with accent text (lightened in dark), so it reads
/// as a button, or a solid accent capsule with white text when selected. The
/// caller adds the `.isSelected` trait; a style can't.
struct EstimateChipStyle: ButtonStyle {
    var isSelected: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(BacklogStyle.chipFont)
            .foregroundStyle(isSelected ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(Palette.chipText(in: colorScheme)))
            .padding(.horizontal, BacklogStyle.chipHorizontalPadding)
            .padding(.vertical, BacklogStyle.chipVerticalPadding)
            .background {
                Capsule().fill(isSelected ? Palette.accentFill : Palette.chipWash(in: colorScheme))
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
