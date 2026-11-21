import SwiftData
import SwiftUI

/// Holds a `ReviewSession` per unreviewed day, which `PlanView` keeps while
/// review is skipped. One per day, not one for the shown day: Reopen can make
/// an older day unreviewed in the middle of tonight's review, and that day is
/// then shown first; tonight's draft must still be there after it. Choices are
/// tied to their blocks' state (`ReviewDraft`), so a draft that outlives a
/// change is safe. A plain cache rather than state the views observe, since
/// it's read while the body runs. `reset(_:)` after a finished day, so a day
/// that needs review again (a block added afterwards) starts a new draft.
private final class ReviewSessions {
    private var sessions: [Date: ReviewSession] = [:]

    func session(for day: Date, blocks: [Block]) -> ReviewSession {
        if let session = sessions[day] { return session }
        let session = ReviewSession(blocks: blocks)
        sessions[day] = session
        return session
    }

    func reset(_ day: Date) { sessions[day] = nil }

    /// Drops the sessions of days not in `days` (finished elsewhere, say).
    func keep(only days: [Date]) {
        let kept = Set(days)
        sessions = sessions.filter { kept.contains($0.key) }
    }

    /// The planned day changed under the open reviews: their carry-over
    /// choices would now land on another day than the label said, so they're
    /// cleared.
    func clearCarryChoices() {
        for session in sessions.values { session.draft.clearCarryChoices() }
    }
}

/// The Plan tab, which plans one day, P: today or tomorrow (`planDay`, owned by
/// `RootView`, which follows the standard day and runs the morning gate). Step 1
/// reviews the oldest unreviewed day before P (today too when P is tomorrow
/// and the evening has started, the evening session), carrying not-done blocks
/// to P; once every day has an outcome, or on "Skip to Plan", Step 2 plans P,
/// with a Today · Tomorrow switch. Derives its state from `DayClock.today`, so
/// it refreshes at midnight and on foreground.
struct PlanView: View {
    /// P as last set; read through `PlanDay.clamped`, so a day left behind by
    /// midnight shows as today.
    @Binding var planDay: Date
    /// The evening start `RootView` has applied (Settings), which decides
    /// whether today can be reviewed.
    let evening: EveningTime
    /// When the evening reminder was last tapped, if it was: a skip before it
    /// doesn't hide review.
    let sessionOpenedAt: Date?

    @Environment(DayClock.self) private var clock
    /// Nil in previews without one. Only `arrivals` is read.
    @Environment(EveningReminder.self) private var reminder: EveningReminder?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Every review, one small row per reviewed day: the unreviewed days are
    // found against all of them. Blocks come through `BlockQuery`s in `body`.
    @Query private var reviews: [DayReview]

    /// Drives the success haptic. Lives here because the finished day's
    /// `ReviewView` is gone by the time the save has landed.
    @State private var finishedCount = 0
    /// When review was skipped, so the skip ends at midnight. Nothing is
    /// written: the days stay unreviewed, and a relaunch shows review again.
    /// (`@SceneStorage` would carry it over a relaunch.)
    @State private var skippedAt: Date?
    /// Each unreviewed day's review choices, kept here so they survive "Skip
    /// to Plan", "Review (n)" and an older day reviewed in between: the review
    /// view itself leaves the hierarchy while skipped (a hidden one kept the
    /// large title blank).
    @State private var sessions = ReviewSessions()
    /// Closes a task detail pushed from the planned day when Review takes over.
    @State private var detailGate = PlanDetailGate()
    /// The planned day whose shape shows after the evening's last Finish,
    /// until "Plan Tomorrow". Nil otherwise; only shown while it is still P.
    @State private var shapeDay: Date?
    #if os(iOS)
    @State private var showsSettings = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    init(planDay: Binding<Date>, evening: EveningTime, sessionOpenedAt: Date? = nil, skippedAt: Date? = nil) {
        _planDay = planDay
        self.evening = evening
        self.sessionOpenedAt = sessionOpenedAt
        _skippedAt = State(initialValue: skippedAt)
    }

    var body: some View {
        // Not every block: only those that can make a day up to today
        // unreviewed (`Block.reviewCandidates`), so the fetch grows with what
        // waits for review, not with history. Rebuilt with each new review
        // and at midnight.
        BlockQueries(Block.reviewCandidates(before: clock.tomorrow, reviews: reviews)) { candidates in
            content(candidates)
        }
    }

    @ViewBuilder
    private func content(_ candidates: [Block]) -> some View {
        // A reminder that arrives while Plan is up is suppressed, but it marks
        // the evening start: reading `arrivals` redraws Plan, which recomputes
        // its step at once (`DayClock.currentDate` isn't observed). P doesn't
        // change, so a side picked by hand stays.
        let _ = reminder?.arrivals
        let step = PlanStep(
            planDay: planDay, now: clock.currentDate, today: clock.today, blocks: candidates, reviews: reviews,
            evening: evening, skippedAt: skippedAt, sessionOpenedAt: sessionOpenedAt
        )
        let plannedDay = step.plannedDay
        let unreviewed = step.unreviewed
        let reviewDay = step.reviewDay
        let showsReview = reviewDay != nil
        let showsShape = !showsReview && shapeDay == plannedDay
        // Today's too while it isn't listed: switching P to today hides
        // tonight's review, and switching back must find its draft.
        let _ = sessions.keep(only: unreviewed + [clock.today])
        // A real container (not Group), so the transition and animation apply
        // to the switch between steps and days rather than to each branch.
        ZStack {
            if let reviewed = reviewDay {
                // The reviewed day and the earlier days its accuracy samples.
                BlockQuery(Block.reviewWindow(endingOn: reviewed)) { window in
                    ReviewView(
                        day: reviewed,
                        blocks: Block.review(on: reviewed, from: window),
                        // P, never `reviewed + 1`: a past day's carry-over goes to
                        // the day being planned, and keeps going there after midnight.
                        targetDay: step.carryTarget,
                        carryTitle: step.carryTitle,
                        // Here, once per render, rather than per tap in the review.
                        priorAccuracy: EstimateAccuracy.earlierSample(
                            endingOn: reviewed, days: EstimateAccuracy.windowDays, history: window
                        ),
                        session: sessions.session(for: reviewed, blocks: Block.review(on: reviewed, from: window)),
                        stepTitle: titleInList ? StepTitle(title: "Review", subtitle: subtitle(for: reviewed, waiting: unreviewed.count)) : nil,
                        onFinished: {
                            finishedCount += 1
                            sessions.reset(reviewed)
                            // The last day waiting: the session ends on the
                            // planned day's shape rather than straight in planning.
                            if unreviewed == [reviewed] { shapeDay = plannedDay }
                        }
                    )
                }
                // A fresh session for every day.
                .id(reviewed)
                .transition(ReviewStyle.dayTransition)
            }
            if !showsReview {
                if showsShape {
                    TomorrowShapeView(
                        day: plannedDay, dayName: step.isPlanningToday ? "Today" : "Tomorrow",
                        stepTitle: titleInList ? StepTitle(
                            title: step.isPlanningToday ? "Today" : "Tomorrow",
                            subtitle: plannedDay.formatted(.dateTime.weekday(.wide).day().month(.wide))
                        ) : nil,
                        onPlan: { shapeDay = nil }
                    )
                    .transition(ReviewStyle.dayTransition)
                } else {
                    PlanDayView(day: plannedDay, onPickDay: switchInPane ? { planDay = $0 } : nil)
                        .transition(ReviewStyle.dayTransition)
                }
            }
        }
        // Here rather than on each branch, so the title changes value instead
        // of swapping views mid-transition.
        .navigationTitle(showsReview ? "Review" : (step.isPlanningToday ? "Today" : "Tomorrow"))
        .navigationSubtitle(
            reviewDay.map { subtitle(for: $0, waiting: unreviewed.count) }
                ?? (dateInPane && !showsShape ? "" : plannedDay.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        )
        #if os(iOS)
        // The switch sits in the bar's centre, so the title stays inline; the
        // bar never goes blank as the timeline scrolls. On iPad the floating
        // tab bar covers the bar's centre, title included, so Review and
        // tomorrow's shape repeat theirs at the top of their list
        // (`stepTitle`).
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if !showsReview, !showsShape, !switchInPane {
                ToolbarItem(placement: .principal) { daySwitch(plannedDay) }
            }
            #if os(iOS)
            // The capacity bar's free time comes from the hour range; the Mac
            // has a Settings window. Leading, as on Today, so the review
            // buttons can come and go without moving it.
            ToolbarItem(placement: .topBarLeading) {
                Button("Settings", systemImage: "gearshape") { showsSettings = true }
            }
            #endif
            if showsReview {
                ToolbarItem {
                    // Words, not a symbol: forward.end read as media
                    // playback, not as leaving Review for planning.
                    Button("Skip to Plan") { skippedAt = clock.currentDate }
                }
            } else if !unreviewed.isEmpty && !showsShape {
                ToolbarItem { reviewButton(waiting: unreviewed.count) }
            }
        }
        #if os(iOS)
        .sheet(isPresented: $showsSettings) { SettingsSheet() }
        #endif
        // On the shown day rather than around Finish: `@Query` delivers the
        // saved changes later, outside any `withAnimation`.
        .onChange(of: PlanDay.clamped(planDay, today: clock.today)) {
            sessions.clearCarryChoices()
            // The shape was of the day the session ended on; another day goes
            // straight to planning.
            shapeDay = nil
        }
        // Review replaces the planned day, which a detail pushed from it
        // doesn't notice (`PlanDetailGate`).
        .onChange(of: showsReview) { _, reviewing in
            if reviewing { detailGate.closeDetails() }
        }
        .environment(detailGate)
        .animation(ReviewStyle.dayAnimation(reduceMotion: reduceMotion), value: unreviewed.first)
        .animation(ReviewStyle.dayAnimation(reduceMotion: reduceMotion), value: showsReview)
        .animation(ReviewStyle.dayAnimation(reduceMotion: reduceMotion), value: showsShape)
        #if os(iOS)
        .sensoryFeedback(.success, trigger: finishedCount)
        #endif
    }

    /// Back to review from planning, with the number of days waiting. iOS draws
    /// a toolbar button as its icon alone, so there the count is a badge, which
    /// VoiceOver reads as the value ("Review, 2 items"). The badge's value wins
    /// over `accessibilityValue`, so a count in the label would be read twice.
    /// The Mac keeps the count in the title.
    @ViewBuilder
    private func reviewButton(waiting: Int) -> some View {
        #if os(iOS)
        Button("Review", systemImage: "checklist") { skippedAt = nil }
            .badge(waiting)
        #else
        Button("Review (\(waiting))", systemImage: "checklist") { skippedAt = nil }
        #endif
    }

    /// Today | Tomorrow, for the planning step. Sets P to the clock's day, so
    /// the pick is a date.
    private func daySwitch(_ day: Date) -> some View {
        PlanDaySwitch(day: day, today: clock.today, tomorrow: clock.tomorrow) { planDay = $0 }
    }

    /// On iPad the floating tab bar holds the bar's centre, so the switch moves
    /// to the top of the timeline pane (`PlanDayView`).
    private var switchInPane: Bool {
        #if os(iOS)
        sizeClass == .regular
        #else
        false
        #endif
    }

    /// On the iPhone the switch fills the bar's centre and a subtitle is
    /// squeezed in under it, against the notch above and the all-day row
    /// below; the planned day's date is `PlanDayView`'s first row instead.
    private var dateInPane: Bool {
        #if os(iOS)
        sizeClass == .compact
        #else
        false
        #endif
    }

    /// Whether the bar's title is hidden too, for the same reason, so a step
    /// without the day switch shows it in its list.
    private var titleInList: Bool { switchInPane }

    /// "Today", "Yesterday", else the weekday. From `clock.today` rather than
    /// `isDateInToday`, so a fixed preview clock agrees.
    private func dayName(_ day: Date) -> String {
        if day == clock.today { return "Today" }
        if day == Calendar.current.date(byAdding: .day, value: -1, to: clock.today) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide))
    }

    /// The day under review, under the "Review" title: "Today, 29 October",
    /// "Yesterday, 28 October" or "Tuesday, 27 October", plus " · 1 of 3"
    /// when more days are waiting.
    private func subtitle(for day: Date, waiting: Int) -> String {
        let date = "\(dayName(day)), \(day.formatted(.dateTime.day().month(.wide)))"
        return waiting > 1 ? "\(date) · 1 of \(waiting)" : date
    }
}

// MARK: - Previews

#if DEBUG
/// Plan over an in-memory store at a fixed time, Friday 30 October 2026 at
/// 20:00: today's blocks, plus the earlier days in `history`.
private struct PlanPreview: View {
    /// A block `daysAgo` days before today. `alsoPlannedInDays` adds an open
    /// block of the same todo that many days after today.
    struct Sample {
        var title: String
        var daysAgo = 0
        var start: Int?
        var minutes = 30
        var outcome: Block.Outcome?
        var actualMinutes: Int?
        var alsoPlannedInDays: Int?
    }

    let container: ModelContainer
    let clock: DayClock

    /// Whether review starts skipped, as after "Skip to Plan".
    let skipped: Bool
    @State private var planDay: Date

    /// The evening start the preview applies.
    let evening: EveningTime

    /// `planToday` plans today, as the morning gate does; else P is the
    /// standard day for `hour` under `evening`.
    init(
        _ samples: [Sample], reviewedDaysAgo: [Int] = [], hour: Int = 20, skipped: Bool = false,
        planToday: Bool? = nil, evening: EveningTime = .default
    ) {
        self.skipped = skipped
        self.evening = evening
        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: hour))!
        container = try! ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: now)! }
        for sample in samples {
            let todo = Todo(title: sample.title, estimateMinutes: sample.minutes)
            context.insert(todo)
            let block = Block(
                todo: todo, day: day(-sample.daysAgo), startMinute: sample.start, plannedMinutes: sample.minutes
            )
            context.insert(block)
            if sample.outcome == .done { block.markDone(at: now) } else { block.outcome = sample.outcome }
            block.actualMinutes = sample.actualMinutes
            if let offset = sample.alsoPlannedInDays {
                context.insert(
                    Block(todo: todo, day: day(offset), startMinute: sample.start, plannedMinutes: sample.minutes)
                )
            }
        }
        for daysAgo in reviewedDaysAgo {
            context.insert(DayReview(day: day(-daysAgo)))
        }
        clock = DayClock(now: { now })
        let standard = PlanDay.standard(now: now, evening: evening)
        _planDay = State(initialValue: planToday.map { $0 ? day(0) : day(1) } ?? standard)
    }

    var body: some View {
        NavigationStack {
            PlanView(planDay: $planDay, evening: evening, skippedAt: skipped ? clock.currentDate : nil)
        }
            .environment(clock)
            .modelContainer(container)
    }

    /// Today at 20:00: confirmed and unconfirmed done blocks, missed blocks,
    /// one still to come, an anytime block and a hint.
    static let today: [Sample] = [
        Sample(title: "Morning run", start: 7 * 60, minutes: 45, outcome: .done, actualMinutes: 50),
        Sample(title: "Write weekly review", start: 9 * 60, minutes: 60, outcome: .done),
        Sample(title: "Call the bank", start: 11 * 60, minutes: 30, alsoPlannedInDays: 2),
        Sample(title: "Sort out the insurance paperwork for the flat before the deadline", start: 14 * 60, minutes: 90),
        Sample(title: "Read before bed", start: 22 * 60, minutes: 30),
        Sample(title: "Water the plants", minutes: 15),
    ]

    /// Blocks tomorrow, reviewed or not: 4h 45m of 18h free.
    static let planned: [Sample] = [
        Sample(title: "Dentist", daysAgo: -1, start: 9 * 60, minutes: 60),
        Sample(title: "Write the proposal", daysAgo: -1, start: 10 * 60 + 30, minutes: 120),
        Sample(title: "Groceries", daysAgo: -1, start: 16 * 60, minutes: 45),
        Sample(title: "Water the plants", daysAgo: -1, minutes: 60),
    ]

    /// `days` reviewed days before today, newest first, each with two
    /// confirmed done blocks that together took `ratio` × their planned time.
    /// Pass the same days to `reviewedDaysAgo`, so review opens on today.
    static func history(days: Int, ratio: Double = 1.3) -> [Sample] {
        guard days > 0 else { return [] }
        return (1...days).flatMap { daysAgo in
            [
                Sample(title: "Inbox zero", daysAgo: daysAgo, start: 8 * 60, minutes: 30, outcome: .done,
                       actualMinutes: Int((30 * ratio).rounded())),
                Sample(title: "Deep work", daysAgo: daysAgo, start: 10 * 60, minutes: 90, outcome: .done,
                       actualMinutes: Int((90 * ratio).rounded())),
            ]
        }
    }

    /// Today with every done block confirmed at its planned time: "Took 1.0×".
    static let allDefault: [Sample] = [
        Sample(title: "Morning run", start: 7 * 60, minutes: 45, outcome: .done, actualMinutes: 45),
        Sample(title: "Write weekly review", start: 9 * 60, minutes: 60, outcome: .done, actualMinutes: 60),
        Sample(title: "Call the bank", start: 11 * 60, minutes: 30),
    ]

    /// Today faster than planned, everything decided: "Took 0.8×" and the digest.
    static let faster: [Sample] = [
        Sample(title: "Morning run", start: 7 * 60, minutes: 60, outcome: .done, actualMinutes: 45),
        Sample(title: "Write weekly review", start: 9 * 60, minutes: 60, outcome: .done, actualMinutes: 50),
        Sample(title: "Renew passport", start: 10 * 60, outcome: .moved, alsoPlannedInDays: 1),
    ]

    /// Today with nothing done yet.
    static let nothingDone: [Sample] = [
        Sample(title: "Call the bank", start: 11 * 60, minutes: 30),
        Sample(title: "Sort out the insurance paperwork", start: 14 * 60, minutes: 90),
        Sample(title: "Water the plants", minutes: 15),
    ]

    /// Today, every block already decided elsewhere, one closed by another
    /// day's Drop: the digest reads "0 of 4 done".
    static let allDecided: [Sample] = [
        Sample(title: "Renew passport", start: 10 * 60, outcome: .moved, alsoPlannedInDays: 1),
        Sample(title: "Fix the bike light", start: 12 * 60, outcome: .backlog),
        Sample(title: "Learn Esperanto", outcome: .dropped),
        Sample(title: "Practise Esperanto", start: 18 * 60, outcome: .dropped),
    ]

    /// Yesterday, reviewed once, with a block added afterwards.
    static let reReview: [Sample] = [
        Sample(title: "Gym", daysAgo: 1, start: 8 * 60, minutes: 60, outcome: .done, actualMinutes: 75),
        Sample(title: "Renew passport", daysAgo: 1, start: 10 * 60, outcome: .moved, alsoPlannedInDays: 1),
        Sample(title: "Fix the bike light", daysAgo: 1, start: 12 * 60, outcome: .backlog),
        Sample(title: "Learn Esperanto", daysAgo: 1, outcome: .dropped),
        Sample(title: "Pay rent", daysAgo: 1, start: 16 * 60, minutes: 15),
    ]
}

#Preview("Today") {
    PlanPreview(PlanPreview.today)
}

#Preview("Today, dark") {
    PlanPreview(PlanPreview.today)
        .preferredColorScheme(.dark)
}

#Preview("Today, accessibility3") {
    PlanPreview(PlanPreview.today)
        .dynamicTypeSize(.accessibility3)
}

/// Yesterday comes first ("1 of 2"), with its decided rows.
#Preview("Re-review, 1 of 2") {
    PlanPreview(PlanPreview.reReview + PlanPreview.today, reviewedDaysAgo: [1])
}

/// The summary with 10 reviewed days behind today: "Last 11 days".
#Preview("Summary, history") {
    PlanPreview(PlanPreview.today + PlanPreview.history(days: 10), reviewedDaysAgo: Array(1...10))
}

#Preview("Summary, history, dark") {
    PlanPreview(PlanPreview.today + PlanPreview.history(days: 10), reviewedDaysAgo: Array(1...10))
        .preferredColorScheme(.dark)
}

#Preview("Summary, history, accessibility3") {
    PlanPreview(PlanPreview.today + PlanPreview.history(days: 10), reviewedDaysAgo: Array(1...10))
        .dynamicTypeSize(.accessibility3)
}

/// A full window: "Last 14 days".
#Preview("Summary, 20 days") {
    PlanPreview(PlanPreview.allDefault + PlanPreview.history(days: 20), reviewedDaysAgo: Array(1...20))
}

/// A first day: no recent-figure row.
#Preview("Summary, first day") {
    PlanPreview(PlanPreview.allDefault)
}

/// Two earlier days: "Last 3 days".
#Preview("Summary, 3 days") {
    PlanPreview(PlanPreview.allDefault + PlanPreview.history(days: 2), reviewedDaysAgo: [1, 2])
}

/// Nothing done yet, with history: no Accuracy, but "Last 6 days" (the five
/// earlier days and the reviewed day) and the footer.
#Preview("Summary, nothing done") {
    PlanPreview(PlanPreview.nothingDone + PlanPreview.history(days: 5), reviewedDaysAgo: Array(1...5))
}

/// Everything decided: the digest replaces "N left".
#Preview("Summary, digest") {
    PlanPreview(PlanPreview.faster + PlanPreview.history(days: 5, ratio: 0.9), reviewedDaysAgo: Array(1...5))
}

#Preview("Summary, digest, accessibility3") {
    PlanPreview(PlanPreview.faster + PlanPreview.history(days: 5, ratio: 0.9), reviewedDaysAgo: Array(1...5))
        .dynamicTypeSize(.accessibility3)
}

/// A past day, so the button reads "Finish <weekday>", at the largest text
/// size and iPhone SE width: the label wraps, never truncates or runs off.
#Preview("Summary, digest, past day, accessibility5") {
    PlanPreview(PlanPreview.faster.map { sample in
        var sample = sample
        sample.daysAgo = 1
        return sample
    })
    .dynamicTypeSize(.accessibility5)
    .frame(width: 375)
}

/// Only decided blocks, one closed by another day's Drop: "0 of 4 done".
#Preview("Summary, all decided") {
    PlanPreview(PlanPreview.allDecided)
}

/// Nothing to review: straight to planning, with an empty Tomorrow.
#Preview("Nothing to review") {
    PlanPreview([])
}

/// Everything reviewed, with blocks already on Tomorrow (as Review's Tomorrow
/// outcome leaves them): planning without a "Review" button.
#Preview("After review") {
    PlanPreview(PlanPreview.planned, reviewedDaysAgo: [0])
}

/// "Skip to Plan" pressed with today still to review: "Review (1)" goes back.
#Preview("Skipped") {
    PlanPreview(PlanPreview.planned + PlanPreview.today, skipped: true)
}

#Preview("Skipped, dark") {
    PlanPreview(PlanPreview.planned + PlanPreview.today, skipped: true)
        .preferredColorScheme(.dark)
}

#Preview("Skipped, accessibility3") {
    PlanPreview(PlanPreview.planned + PlanPreview.today, skipped: true)
        .dynamicTypeSize(.accessibility3)
}
/// The morning gate at 08:30: yesterday is unreviewed and P is today, so the
/// not-done outcome reads "Today" and carries there.
#Preview("Morning gate") {
    PlanPreview(PlanPreview.nothingDone.map { sample in
        var sample = sample
        sample.daysAgo = 1
        return sample
    }, hour: 8)
}

/// From 18:00 the gate runs the evening session: yesterday, then today,
/// carrying to tomorrow.
#Preview("Evening, yesterday unreviewed") {
    PlanPreview(PlanPreview.reReview + PlanPreview.today, reviewedDaysAgo: [1], hour: 19)
}

/// With the evening starting at 21:30, 20:00 is still today: only yesterday
/// is reviewed, and it carries to today.
#Preview("Before a 21:30 evening start") {
    PlanPreview(
        PlanPreview.reReview + PlanPreview.today, reviewedDaysAgo: [1], evening: EveningTime(minuteOfDay: 21 * 60 + 30)
    )
}

/// Morning, nothing to review: straight to planning today.
#Preview("Plan today") {
    PlanPreview([], hour: 10)
}
#endif
