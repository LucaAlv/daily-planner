import SwiftUI

/// The visual values of the evening review's rows, controls and transitions,
/// kept in one place until DESIGN.md exists (see docs/TODOS.md). Colours come
/// from `TimelineStyle`, so a block looks the same on Today and in review.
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
    static let rowSpacing: CGFloat = 10
    /// Between the title line, the hint and the outcome picker.
    static let lineSpacing: CGFloat = 4
    /// Width of the leading bar on not-done rows, like a timeline block's.
    static let barWidth = TimelineStyle.barWidth
    static let timeFont = Font.caption.monospacedDigit()
    static let hintFont = Font.caption

    /// Not-done rows: amber like a missed block, or the accent for a block
    /// still to come today.
    static func bar(isLaterToday: Bool) -> Color {
        TimelineStyle.bar(isLaterToday ? .upcoming : .missed)
    }

    // MARK: Controls

    static let timeButtonFont = Font.subheadline.weight(.medium).monospacedDigit()
    static let timeButtonHorizontalPadding: CGFloat = 12
    static let timeButtonVerticalPadding: CGFloat = 6
    /// Between the tick and the time on a confirmed button.
    static let timeButtonIconSpacing: CGFloat = 4
    static let pressedOpacity: Double = 0.6
    /// The ⋯ and ± menus' tap target, and the time button's height on iOS.
    static let menuSize: CGFloat = 44
    static let menuFont = Font.title3
    /// Adjust menu entries, in minutes.
    static let adjustments = [-15, 15, 30, 60, 120]
    /// Custom… steps finer than an estimate: an actual time is a measurement.
    static let customStep = 5
    static let customValueFont = Font.title2.monospacedDigit()
    static let customPadding: CGFloat = 20
    /// The popover's width on iPad and Mac.
    static let customMinWidth: CGFloat = 260
    /// Fits "23h 55m" at the default text size, so the Stepper's buttons
    /// don't move as the value grows; `CustomTimeEditor` scales it.
    static let customValueWidth: CGFloat = 96

    // MARK: Summary

    static let summaryLabelFont = Font.body
    static let summaryValueFont = Font.body.monospacedDigit()
    /// The Accuracy value: the one emphasised figure.
    static let summaryEmphasisFont = Font.body.monospacedDigit().weight(.medium)
    /// "1 still to confirm", "2 later today" and the footer.
    static let summaryDetailFont = Font.caption
    /// Between a value and its detail line.
    static let summaryLineSpacing: CGFloat = 2
    /// "N left" and the digest in the Finish bar.
    static let digestFont = Font.footnote.monospacedDigit()

    // MARK: Motion

    /// The next day sliding in after Finish; Reduce Motion cross-fades.
    static let dayAnimation = Animation.snappy(duration: 0.3)

    static func dayTransition(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .push(from: .trailing)
    }

    /// Rows changing section and buttons changing style move like a tick.
    static func choiceAnimation(reduceMotion: Bool) -> Animation {
        reduceMotion ? TimelineStyle.reducedTickAnimation : TimelineStyle.tickAnimation
    }
}

/// A done row's actual time: a tinted capsule like `.bordered` until
/// confirmed, then filled like `.borderedProminent`. One style for both
/// states, because swapping between the two system styles replaces the button
/// mid-tap, and on iOS 26 the new one stays stuck in its pressed glass shape.
struct ActualTimeButtonStyle: ButtonStyle {
    var isConfirmed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ReviewStyle.timeButtonFont)
            .foregroundStyle(isConfirmed ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
            .padding(.horizontal, ReviewStyle.timeButtonHorizontalPadding)
            .padding(.vertical, ReviewStyle.timeButtonVerticalPadding)
            .background {
                if isConfirmed {
                    Capsule().fill(.tint)
                } else {
                    Capsule().fill(.fill.tertiary)
                }
            }
            .opacity(configuration.isPressed ? ReviewStyle.pressedOpacity : 1)
            #if os(iOS)
            .frame(minHeight: ReviewStyle.menuSize)
            #endif
            .contentShape(Rectangle())
    }
}
