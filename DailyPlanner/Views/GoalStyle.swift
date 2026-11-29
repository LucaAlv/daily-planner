import SwiftUI

/// The Goals tab's component values, built from the tokens.
enum GoalStyle {
    // MARK: Rows

    static let rowSpacing = Spacing.s
    static let captionSpacing = Spacing.half
    static let titleFont = TypeScale.body
    static let captionFont = TypeScale.footnote
    static let countFont = TypeScale.durationCallout
    static let rowVerticalPadding = Spacing.xs
    /// At accessibility sizes, where the count goes under the caption.
    static let stackedTitleLines = 4

    // MARK: Progress bar

    /// The capacity bar's capsule, so both bars read as one family.
    static let barHeight = PlanStyle.capacityBarHeight
    static let barTrack = PlanStyle.capacityTrack
    static let barFill = Palette.accent
    /// A closed goal's bar: a record, no longer something to act on.
    static let barFillClosed = Color.secondary.opacity(0.5)

    // MARK: Detail

    static let headingFont = TypeScale.heading
    static let summaryFont = TypeScale.durationCallout
    static let standingFont = TypeScale.durationCallout
    static let notesMinLines = 4

    // MARK: Sheets

    static let sheetMinWidth: CGFloat = 380
    static let sheetMinHeight: CGFloat = 420

    static func animation(reduceMotion: Bool) -> Animation {
        Motion.standard(reduceMotion: reduceMotion)
    }
}

extension Goal.Outcome {
    /// How a closed goal reads in a row.
    var title: String {
        switch self {
        case .achieved: "Achieved"
        case .continued: "Continued"
        case .returned: "Sent back"
        case .dropped: "Dropped"
        }
    }

    var symbol: String {
        switch self {
        case .achieved: "checkmark.circle.fill"
        case .continued: "arrow.right.circle"
        case .returned: "arrow.uturn.backward.circle"
        case .dropped: "xmark.circle"
        }
    }
}

/// How a closed goal ended: the outcome's glyph and word. Not a `Label`,
/// whose icon column in a list row leaves a wide gap before the word.
struct GoalOutcomeLabel: View {
    let outcome: Goal.Outcome

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Image(systemName: outcome.symbol)
                .accessibilityHidden(true)
            Text(outcome.title)
        }
    }
}

/// A goal's progress as a thin capsule, filled to the finished share.
struct GoalProgressBar: View {
    let progress: GoalProgress
    var isClosed = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule()
            .fill(GoalStyle.barTrack)
            .frame(height: GoalStyle.barHeight)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(isClosed ? GoalStyle.barFillClosed : GoalStyle.barFill)
                        .frame(width: proxy.size.width * min(max(progress.fraction, 0), 1))
                }
            }
            .animation(GoalStyle.animation(reduceMotion: reduceMotion), value: progress)
            // The count beside it is the readable form.
            .accessibilityHidden(true)
    }
}
