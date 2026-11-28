import Foundation
import os

// The review day summary: what a day's review adds up to, how long done
// blocks took against their planned time (with the effort on a task's
// unfinished blocks, once it's finished), and the recent figure to compare
// it with. Everything here is computed from blocks and the live draft, so it
// updates on every tap; nothing is stored.

// MARK: - The day

/// One day's figures, with the review's choices applied as if it were
/// finished now. Planned covers every block on the day; actual time covers
/// confirmed done blocks only, so it is final once Finish is enabled (it
/// needs every done row confirmed). Accuracy also counts the effort on a
/// task's unfinished blocks (Worked on It) once a done row here finishes it.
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
    /// Planned and actual minutes of the confirmed done blocks, with the
    /// effort of the tasks they finish added to actual.
    var accuracySample = EstimateAccuracy.Sample()

    /// Any superset of the day's blocks is safe: it keeps the blocks
    /// `Block.review(on:from:)` would (a todo, the same day).
    init(day: CalendarDay, from blocks: [Block], draft: ReviewDraft, markedDone: Set<UUID>) {
        let reviewing = EstimateAccuracy.Reviewing(day: day, draft: draft)
        for block in blocks where block.todo != nil && block.day == day {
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
            // The row that finishes its task (R3) carries the task's effort;
            // a done block on a later day leaves it none.
            if let todo = block.todo, EstimateAccuracy.finishesTask(block, reviewing: reviewing) {
                accuracySample.addEffort(EstimateAccuracy.effort(of: todo, reviewing: reviewing))
            }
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

        /// Effort spent on the task before the block that finished it, each
        /// entry clamped to `ReviewChoice.actualMinutesRange`. Actual only:
        /// the task's plan is the finishing block's planned length.
        mutating func addEffort(_ minutes: [Int]) {
            for stored in minutes {
                let actual = ReviewChoice.clamped(stored)
                actualMinutes += actual
                if actual != stored { clampedCount += 1 }
            }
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

    /// The day under review and its draft. On that day the draft, not the
    /// store, says which blocks are done, so `earlierSample` and
    /// `DaySummary` agree on which block finishes a task and its effort
    /// counts once in the pooled window.
    struct Reviewing: Sendable {
        var day: CalendarDay
        var draft: ReviewDraft
    }

    /// Done for effort: by the stored outcome, except on the day under
    /// review, where only a done choice counts, as in `DaySummary`'s
    /// accuracy sample.
    private static func isDone(_ block: Block, reviewing: Reviewing?) -> Bool {
        guard let reviewing, block.day == reviewing.day else { return block.outcome == .done }
        if case .done? = reviewing.draft.choice(for: block) { return true }
        return false
    }

    /// Whether `block` finished its task: its latest done block, by day,
    /// then tick, then id. That block carries the task's effort.
    static func finishesTask(_ block: Block, reviewing: Reviewing? = nil) -> Bool {
        guard isDone(block, reviewing: reviewing), let todo = block.todo else { return false }
        let latest = (todo.blocks ?? []).filter { isDone($0, reviewing: reviewing) }.max {
            ($0.day, $0.completedAt ?? .distantPast, $0.id.uuidString)
                < ($1.day, $1.completedAt ?? .distantPast, $1.id.uuidString)
        }
        return latest === block
    }

    /// The stored effort on `todo`'s blocks that weren't finished: the
    /// actual times of its moved and backlog blocks (Worked on It), from
    /// the relationship, so days before any window count too.
    static func storedEffort(of todo: Todo) -> [Int] {
        (todo.blocks ?? []).compactMap { block in
            guard block.outcome == .moved || block.outcome == .backlog else { return nil }
            return block.actualMinutes
        }
    }

    /// The effort a task's finishing block carries: the stored effort on
    /// its moved and backlog blocks, plus, with `reviewing`, the draft's
    /// Worked on It rows on that day (locked rows are stored already).
    static func effort(of todo: Todo, reviewing: Reviewing?) -> [Int] {
        let stored = storedEffort(of: todo)
        guard let reviewing else { return stored }
        let chosen = (todo.blocks ?? [])
            .filter { $0.day == reviewing.day && !$0.isReviewLocked }
            .compactMap(reviewing.draft.workedMinutes(for:))
        return stored + chosen
    }

    /// Stored done blocks with an actual time on the `days − 1` calendar days
    /// before `day`, each finishing block (`finishesTask`) with its task's
    /// effort added to actual, wherever that effort was spent. The reviewed
    /// day itself comes from the draft (see `window`), so its stored blocks
    /// are left out even when they carry an actual time. Pass the same
    /// `draft` as `DaySummary` when pooling with it: the draft's ticks and
    /// unticks on `day` decide which block finishes a task, so its effort
    /// counts once. Without one the store decides. Precondition: `days > 0`.
    static func earlierSample(endingOn day: CalendarDay, days: Int, history: [Block], reviewing draft: ReviewDraft? = nil) -> Sample {
        precondition(days > 0, "A window covers at least the reviewed day")
        let reviewing = draft.map { Reviewing(day: day, draft: $0) }
        let end = day
        let start = day.adding(days: -(days - 1))
        var sample = Sample()
        for block in history where block.outcome == .done {
            guard let stored = block.actualMinutes else { continue }
            let blockDay = block.day
            guard blockDay >= start, blockDay < end, block.todo != nil else { continue }
            let planned = block.clampedPlannedMinutes
            let actual = ReviewChoice.clamped(stored)
            sample.add(planned: planned, actual: actual, wasClamped: planned != block.plannedMinutes || actual != stored)
            if let todo = block.todo, finishesTask(block, reviewing: reviewing) {
                sample.addEffort(effort(of: todo, reviewing: reviewing))
            }
            let daysBack = blockDay.distance(to: end)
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
