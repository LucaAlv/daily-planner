import SwiftUI

/// The evening review's component values: rows, controls, summary and
/// transitions. Built from the tokens in `Tokens.swift`; block colours come
/// from `BlockLook`, so a block looks the same on Today and in review.
enum ReviewStyle {
    // MARK: Rows

    static let doneGlyph = "checkmark.circle.fill"
    static let notDoneGlyph = "circle"
    static let movedGlyph = "arrow.turn.up.right"
    static let backlogGlyph = "tray"
    static let droppedGlyph = "xmark.circle"
    /// An outcome this build doesn't know, e.g. synced from a newer version.
    static let unknownGlyph = "questionmark.circle"

    /// Glyphs differ in width (the tray is wider than a circle), so they sit
    /// in a fixed column and the titles line up; `ReviewRow` scales it.
    static let glyphWidth: CGFloat = 24
    /// Between the glyph, the text and the trailing controls.
    static let rowSpacing = Spacing.m
    /// Between the title line, the hint and the outcome picker.
    static let lineSpacing = Spacing.xs
    /// Width of the leading bar on not-done rows, like a timeline block's.
    static let barWidth = TimelineStyle.barWidth
    static let timeFont = TypeScale.time
    static let hintFont = TypeScale.label

    /// Not-done rows: amber like a missed block, or the accent for a block
    /// still to come today.
    static func bar(isLaterToday: Bool) -> Color {
        BlockLook.bar(isLaterToday ? .upcoming : .missed)
    }

    // MARK: Controls

    static let timeButtonFont = TypeScale.control
    static let timeButtonHorizontalPadding = Spacing.m
    static let timeButtonVerticalPadding = Spacing.xs
    /// Between the tick and the time on a confirmed button.
    static let timeButtonIconSpacing = Spacing.xs
    static let pressedOpacity: Double = 0.6
    /// The ⋯ and ± menus' tap target, and the time button's height on iOS.
    static let menuSize: CGFloat = 44
    static let menuFont = Font.title3
    /// Adjust menu entries, in minutes.
    static let adjustments = [-15, 15, 30, 60, 120]
    /// Custom… steps finer than an estimate: an actual time is a measurement.
    static let customStep = 5
    static let customValueFont = TypeScale.durationLarge
    static let customPadding = Spacing.xl
    /// The popover's width on iPad and Mac.
    static let customMinWidth: CGFloat = 260
    /// Fits "23h 55m" at the default text size, so the Stepper's buttons
    /// don't move as the value grows; `CustomTimeEditor` scales it.
    static let customValueWidth: CGFloat = 96

    // MARK: Summary

    static let summaryLabelFont = TypeScale.body
    static let summaryValueFont = TypeScale.duration
    /// The Accuracy value: the one emphasised figure.
    static let summaryEmphasisFont = TypeScale.durationEmphasis
    /// "1 still to confirm", "2 later today" and the footer.
    static let summaryDetailFont = TypeScale.label
    /// Between a value and its detail line.
    static let summaryLineSpacing = Spacing.half
    /// "N left" and the digest in the Finish bar.
    static let digestFont = TypeScale.durationFootnote

    // MARK: Motion

    /// The next day sliding in after Finish; Reduce Motion cross-fades.
    static let dayAnimation = Motion.settle

    static func dayTransition(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .push(from: .trailing)
    }

    /// Rows changing section and buttons changing style move like a tick.
    static func choiceAnimation(reduceMotion: Bool) -> Animation {
        Motion.standard(reduceMotion: reduceMotion)
    }
}

/// A done row's actual time: a tinted capsule like `.bordered` until
/// confirmed, then filled like `.borderedProminent`. One style for both
/// states, because swapping between the two system styles replaces the button
/// mid-tap, and on iOS 26 the new one stays stuck in its pressed glass shape.
struct ActualTimeButtonStyle: ButtonStyle {
    var isConfirmed: Bool

    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ReviewStyle.timeButtonFont)
            .foregroundStyle(isConfirmed ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(Palette.accent))
            .padding(.horizontal, ReviewStyle.timeButtonHorizontalPadding)
            .padding(.vertical, ReviewStyle.timeButtonVerticalPadding)
            .background {
                if isConfirmed {
                    Capsule().fill(Palette.accentFill)
                } else {
                    Capsule().fill(Palette.accentWash(in: colorScheme))
                }
            }
            .opacity(configuration.isPressed ? ReviewStyle.pressedOpacity : 1)
            #if os(iOS)
            .frame(minHeight: ReviewStyle.menuSize)
            #endif
            .contentShape(Rectangle())
    }
}
