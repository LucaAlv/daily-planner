import SwiftUI

/// The Summary section at the end of a day's review: Done and Time; Accuracy
/// once a time is confirmed; the recent figure once earlier days have
/// confirmed times, even before this day has any. Every string comes from
/// `SummaryText`; this view only lays them out. No colour judgement: a ratio
/// above 1 isn't a failure.
struct ReviewSummarySection: View {
    let summary: DaySummary
    /// Nil, or without earlier days, hides the recent-figure row.
    let window: EstimateAccuracy.Window?
    /// Not-done rows still to come today.
    let laterToday: Int

    var body: some View {
        let hasAccuracy = summary.accuracySample.basisMinutes > 0
        let shownWindow = window.flatMap { $0.includesEarlierDays ? $0 : nil }
        Section {
            SummaryRow(line: SummaryText.done(summary, laterToday: laterToday))
            SummaryRow(line: SummaryText.time(summary))
            if hasAccuracy {
                SummaryRow(line: SummaryText.accuracy(summary.accuracySample), isEmphasised: true)
            }
            if let shownWindow {
                SummaryRow(line: SummaryText.window(shownWindow), isSentence: true)
            }
        } header: {
            Text("Summary")
        } footer: {
            // Explains whichever figure built from confirmed times is shown.
            if hasAccuracy || shownWindow != nil {
                Text(SummaryText.footer)
                    .font(ReviewStyle.summaryDetailFont)
            }
        }
    }
}

/// Label leading, value trailing, with an optional detail line under the
/// value. At accessibility sizes, and for a sentence, the value sits under
/// the label. One
/// VoiceOver element, read as the line's spoken form.
private struct SummaryRow: View {
    let line: SummaryText.Line
    var isEmphasised = false
    /// The value is a sentence, which reads under its label rather than
    /// squeezed to its right.
    var isSentence = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize || isSentence {
                VStack(alignment: .leading, spacing: ReviewStyle.lineSpacing) {
                    label
                    value(alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: ReviewStyle.rowSpacing) {
                    label
                    Spacer(minLength: 0)
                    value(alignment: .trailing)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
    }

    private var label: some View {
        Text(line.label)
            .font(ReviewStyle.summaryLabelFont)
    }

    private func value(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: ReviewStyle.summaryLineSpacing) {
            Text(line.visible)
                .font(isEmphasised ? ReviewStyle.summaryEmphasisFont : ReviewStyle.summaryValueFont)
                .foregroundStyle(isEmphasised ? .primary : .secondary)
                .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
                .contentTransition(reduceMotion ? .identity : .numericText())
            if let detail = line.detail {
                Text(detail)
                    .font(ReviewStyle.summaryDetailFont)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
