import SwiftData
import SwiftUI

/// What the evening session's presence outside Plan needs: the days Plan
/// would review now (`PlanStep.unreviewed`, so the badge and Plan's own
/// "Review (n)" agree), and whether the evening has started.
struct EveningStatus: Equatable {
    var unreviewed: [Date] = []
    var isEvening = false
    /// The weekly session is due for the planned day's goal week.
    var setsWeekGoals = false
    /// The week's month waits for its goals too.
    var setsMonthGoals = false

    /// Plan's badge: every day waiting, yesterday's during the day too.
    var badge: Int { unreviewed.count }

    /// The cue on Today: from the evening start while a day waits for review
    /// or the week's goals wait to be set.
    var showsCue: Bool { isEvening && (!unreviewed.isEmpty || setsWeekGoals) }
}

/// Keeps `status` current from the store and the clock, every minute so the
/// cue appears at the evening start. A background view of its own, so the
/// queries redraw it rather than the `TabView`, which redraws only when the
/// status changes.
struct EveningStatusReader: View {
    let planDay: Date
    let evening: EveningTime
    let weekly: WeeklyPlanning
    @Binding var status: EveningStatus

    @Environment(DayClock.self) private var clock
    @Query private var reviews: [DayReview]
    @Query private var periodPlans: [PeriodPlan]

    var body: some View {
        BlockQueries(Block.reviewCandidates(before: clock.tomorrow, reviews: reviews)) { candidates in
            TimelineView(.everyMinute) { _ in
                let current = currentStatus(candidates)
                Color.clear
                    .onChange(of: current, initial: true) { _, new in status = new }
            }
        }
        .accessibilityHidden(true)
    }

    /// As Plan computes it, without a skip: a skipped review still waits.
    private func currentStatus(_ candidates: [Block]) -> EveningStatus {
        let now = clock.currentDate
        let step = PlanStep(
            planDay: planDay, now: now, today: clock.today, blocks: candidates, reviews: reviews,
            evening: evening, skippedAt: nil, sessionOpenedAt: nil
        )
        let dueWeek = WeeklySession.dueWeek(plannedDay: step.plannedDay, plans: periodPlans, weekly: weekly)
        let dueMonth = dueWeek.flatMap { WeeklySession.dueMonth(week: $0, plans: periodPlans) }
        return EveningStatus(
            unreviewed: step.unreviewed, isEvening: evening.isEvening(now: now), setsWeekGoals: dueWeek != nil,
            setsMonthGoals: dueMonth != nil
        )
    }
}

/// The evening session's cue on Today, from the evening start until the
/// waiting days are reviewed: what's next, and Start, which opens Plan.
struct EveningCue: View {
    let status: EveningStatus
    let onStart: () -> Void

    @Environment(DayClock.self) private var clock
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At accessibility sizes only the title and Start, so the cue doesn't
        // take the timeline's place; VoiceOver still reads the detail.
        let isLarge = dynamicTypeSize.isAccessibilitySize
        HStack(spacing: Spacing.m) {
            if !isLarge {
                Image(systemName: "moon.stars")
                    .font(TypeScale.heading)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Spacing.half) {
                Text("Evening session")
                    .font(TypeScale.heading)
                if !isLarge {
                    Text(detail)
                        .font(TypeScale.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Evening session")
            .accessibilityValue(detail)
            Button("Start", action: onStart)
                .buttonStyle(.borderedProminent)
                .tint(Palette.accentFill)
                .fixedSize()
                .accessibilityHint("Opens Plan")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    /// "Review today, then plan tomorrow", or the waiting day by name, or
    /// their number; with the week's goals to set, that too
    /// (`EveningWords.cue`). The cue shows in the evening, so the planned day
    /// is tomorrow.
    private var detail: String {
        EveningWords(
            reviewDays: status.unreviewed, planDay: clock.tomorrow, today: clock.today,
            setsWeekGoals: status.setsWeekGoals, setsMonthGoals: status.setsMonthGoals
        ).cue
    }
}

#if DEBUG
#Preview("Evening cue") {
    VStack(spacing: 0) {
        Spacer()
        EveningCue(status: EveningStatus(unreviewed: [Calendar.current.startOfDay(for: .now)], isEvening: true)) {}
    }
    .environment(DayClock())
}
#endif
