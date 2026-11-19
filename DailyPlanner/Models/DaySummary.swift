import Foundation
import os

// The review day summary: what a day's review adds up to, how long done
// blocks took against their planned time, and the recent figure to compare
// it with. Everything here is computed from blocks and the live draft, so it
// updates on every tap; nothing is stored.

// MARK: - The day

/// One day's figures, with the review's choices applied as if it were
/// finished now. Planned covers every block on the day; actual time and
/// accuracy cover confirmed done blocks only, so they are final once Finish
/// is enabled (it needs every done row confirmed).
nonisolated struct DaySummary: Equatable, Sendable {
    /// Every block on the day, each clamped to `Block.plannedMinutesRange`.
    var plannedMinutes = 0
    var plannedCount = 0
    /// Confirmed and pending.
    var doneCount = 0
    /// Done rows without a confirmed actual time.
    var pendingCount = 0
    /// Confirmed done blocks only, each clamped to `ReviewChoice.actualMinutesRange`.
    var actualMinutes = 0
    /// Planned and actual minutes of the confirmed done blocks.
    var accuracySample = EstimateAccuracy.Sample()

    /// Any superset of the day's blocks is safe: it keeps the blocks
    /// `Block.review(on:from:)` would (a todo, the same start of day).
    init(day: Date, from blocks: [Block], draft: ReviewDraft, markedDone: Set<UUID>) {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        for block in blocks where block.todo != nil && calendar.startOfDay(for: block.day) == start {
            let planned = block.clampedPlannedMinutes
            plannedCount += 1
            plannedMinutes += planned
            guard draft.countsAsDone(block, markedDone: markedDone) else { continue }
            doneCount += 1
            guard case .done(let chosen)? = draft.choice(for: block) else {
                pendingCount += 1
                continue
            }
            let actual = ReviewChoice.clamped(chosen)
            actualMinutes += actual
            accuracySample.add(planned: planned, actual: actual, wasClamped: planned != block.plannedMinutes || actual != chosen)
        }
    }
}

// MARK: - Accuracy

/// Actual time against planned time (D1: `Block.plannedMinutes`, not the
/// todo's estimate), as a ratio of sums: a 5-minute task that took 15 counts
/// for less than a 2-hour task that took 6.
nonisolated enum EstimateAccuracy {
    /// The recent figure's window, in calendar days ending on the reviewed day.
    static let windowDays = 14

    /// Planned and actual minutes pooled over some confirmed done blocks.
    struct Sample: Equatable, Sendable {
        var basisMinutes = 0
        var actualMinutes = 0
        /// Blocks whose planned or actual minutes were clamped.
        var clampedCount = 0
        /// `earlierSample` only: calendar days from the earliest pooled day to
        /// the reviewed day.
        var earliestDaysBack: Int?

        mutating func add(planned: Int, actual: Int, wasClamped: Bool) {
            basisMinutes += planned
            actualMinutes += actual
            if wasClamped { clampedCount += 1 }
        }
    }

    /// The recent figure: earlier days and the reviewed day, pooled.
    struct Window: Equatable, Sendable {
        var sample: Sample
        /// False when only the reviewed day has data, so the figure would
        /// repeat the day's own.
        var includesEarlierDays: Bool
        /// Calendar days from the earliest pooled day to the reviewed day,
        /// both included.
        var daysCovered: Int

        var ratio: Double { Double(sample.actualMinutes) / Double(sample.basisMinutes) }
    }

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Review")

    /// actual / basis; nil when the basis is 0.
    static func ratio(_ sample: Sample) -> Double? {
        sample.basisMinutes > 0 ? Double(sample.actualMinutes) / Double(sample.basisMinutes) : nil
    }

    /// The ratio to one decimal, rounded half up with integers so "1.05"
    /// never turns into "1.0" through floating point; "<0.1" below 0.05.
    static func label(_ sample: Sample) -> String {
        guard let tenths = tenths(sample) else { return "–" }
        return tenths == 0 ? "<0.1" : "\(tenths / 10).\(tenths % 10)"
    }

    /// `label` for VoiceOver: "less than 0.1" below 0.05.
    static func spokenLabel(_ sample: Sample) -> String {
        guard let tenths = tenths(sample) else { return "unknown" }
        return tenths == 0 ? "less than 0.1" : "\(tenths / 10).\(tenths % 10)"
    }

    private static func tenths(_ sample: Sample) -> Int? {
        let basis = sample.basisMinutes
        guard basis > 0 else { return nil }
        return (sample.actualMinutes * 20 + basis) / (2 * basis)
    }

    /// Stored done blocks with an actual time on the `days − 1` calendar days
    /// before `day`. The reviewed day itself comes from the draft (see
    /// `window`), so its stored blocks are left out even when they carry an
    /// actual time. Precondition: `days > 0`.
    static func earlierSample(endingOn day: Date, days: Int, history: [Block]) -> Sample {
        precondition(days > 0, "A window covers at least the reviewed day")
        let calendar = Calendar.current
        let end = calendar.startOfDay(for: day)
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: end),
              let looseStart = calendar.date(byAdding: .day, value: -1, to: start),
              let looseEnd = calendar.date(byAdding: .day, value: 1, to: end)
        else {
            logger.fault(
                "No \(days, privacy: .public)-day window before \(day, privacy: .public) (\(String(describing: calendar.identifier), privacy: .public))"
            )
            return Sample()
        }
        var sample = Sample()
        for block in history where block.outcome == .done {
            guard let stored = block.actualMinutes,
                  // Stored days are already a start of day; a day's margin
                  // keeps blocks from another time zone for the exact check.
                  block.day > looseStart, block.day < looseEnd
            else { continue }
            let blockDay = calendar.startOfDay(for: block.day)
            guard blockDay >= start, blockDay < end, block.todo != nil else { continue }
            let planned = block.clampedPlannedMinutes
            let actual = ReviewChoice.clamped(stored)
            sample.add(planned: planned, actual: actual, wasClamped: planned != block.plannedMinutes || actual != stored)
            let daysBack = calendar.dateComponents([.day], from: blockDay, to: end).day ?? 0
            sample.earliestDaysBack = max(sample.earliestDaysBack ?? 0, daysBack)
        }
        return sample
    }

    /// `earlier` (from `earlierSample`) and `current` (the reviewed day)
    /// pooled; nil when neither has a basis.
    static func window(earlier: Sample, current: Sample) -> Window? {
        let basis = earlier.basisMinutes + current.basisMinutes
        guard basis > 0 else { return nil }
        let sample = Sample(
            basisMinutes: basis,
            actualMinutes: earlier.actualMinutes + current.actualMinutes,
            clampedCount: earlier.clampedCount + current.clampedCount,
            earliestDaysBack: earlier.earliestDaysBack
        )
        return Window(
            sample: sample,
            includesEarlierDays: earlier.basisMinutes > 0,
            daysCovered: (earlier.earliestDaysBack ?? 0) + 1
        )
    }
}

// MARK: - Wording

/// Every string the summary shows or speaks, here so the hostless tests can
/// check them. Durations use `Estimate`, like the rest of review.
nonisolated enum SummaryText {
    struct Line: Equatable, Sendable {
        var label: String
        var visible: String
        /// The whole row for VoiceOver, label included.
        var spoken: String
        /// A second, smaller line under the value.
        var detail: String?
    }

    /// What the Finish bar shows once every row is decided.
    struct Digest: Equatable, Sendable {
        var full: String
        /// When `full` doesn't fit.
        var short: String
        var spoken: String
    }

    /// Under Accuracy or the recent figure; the latter can rest on earlier
    /// days' times alone, so it doesn't say "above".
    static let footer = "Based on the times you confirmed."

    /// "2 of 3 blocks", "All 3 blocks", "1 of 1 block", with "2 later today"
    /// when blocks still to come today are among the not done.
    static func done(_ summary: DaySummary, laterToday: Int) -> Line {
        let total = summary.plannedCount
        let noun = total == 1 ? "block" : "blocks"
        let allDone = total > 1 && summary.doneCount == total
        let visible = allDone ? "All \(total) \(noun)" : "\(summary.doneCount) of \(total) \(noun)"
        let detail = laterToday > 0 ? "\(laterToday) later today" : nil
        let spoken = "Done, " + (allDone ? "all \(total) \(noun)" : visible) + (detail.map { ", \($0)" } ?? "")
        return Line(label: "Done", visible: visible, spoken: spoken, detail: detail)
    }

    /// "4h planned"; "50m done · 2h 15m planned" once a time is confirmed,
    /// with "1 still to confirm" while done rows wait.
    static func time(_ summary: DaySummary) -> Line {
        let planned = Estimate.short(minutes: summary.plannedMinutes)
        let spokenPlanned = Estimate.spoken(minutes: summary.plannedMinutes)
        let detail = summary.pendingCount > 0 ? "\(summary.pendingCount) still to confirm" : nil
        let confirmed = summary.doneCount - summary.pendingCount
        let visible: String
        var spoken: String
        if confirmed > 0 {
            visible = "\(Estimate.short(minutes: summary.actualMinutes)) done · \(planned) planned"
            spoken = "Time, \(Estimate.spoken(minutes: summary.actualMinutes)) done, \(spokenPlanned) planned"
        } else {
            visible = "\(planned) planned"
            spoken = "Time, \(spokenPlanned) planned"
        }
        if let detail { spoken += ", \(detail)" }
        return Line(label: "Time", visible: visible, spoken: spoken, detail: detail)
    }

    /// "Took 1.1× the planned time". Call only with a basis (the row is
    /// hidden until a done block is confirmed).
    static func accuracy(_ sample: EstimateAccuracy.Sample) -> Line {
        Line(
            label: "Accuracy",
            visible: "Took \(EstimateAccuracy.label(sample))× the planned time",
            spoken: "Accuracy, took \(EstimateAccuracy.spokenLabel(sample)) times the planned time"
        )
    }

    /// "Last 14 days" over "Tasks took 1.3× the planned time", or the real
    /// span ("Last 3 days") while the data covers fewer than 14 days. A
    /// sentence rather than "1.3× on average", which read as a statistic.
    static func window(_ window: EstimateAccuracy.Window) -> Line {
        let span = min(window.daysCovered, EstimateAccuracy.windowDays)
        let label = "Last \(span) \(span == 1 ? "day" : "days")"
        return Line(
            label: label,
            visible: "Tasks took \(EstimateAccuracy.label(window.sample))× the planned time",
            spoken: "\(label), tasks took \(EstimateAccuracy.spokenLabel(window.sample)) times the planned time"
        )
    }

    /// "3 of 4 done · 1.1× planned"; nil while any done row is pending, so a
    /// shown digest is always final.
    static func digest(_ summary: DaySummary) -> Digest? {
        guard summary.pendingCount == 0 else { return nil }
        let short = "\(summary.doneCount) of \(summary.plannedCount) done"
        guard summary.accuracySample.basisMinutes > 0 else {
            return Digest(full: short, short: short, spoken: short)
        }
        return Digest(
            full: "\(short) · \(EstimateAccuracy.label(summary.accuracySample))× planned",
            short: short,
            spoken: "\(short), took \(EstimateAccuracy.spokenLabel(summary.accuracySample)) times the planned time"
        )
    }
}
