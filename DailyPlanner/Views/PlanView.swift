import os
import SwiftData
import SwiftUI

/// The Plan tab: the evening session as a short questionnaire with Back and
/// Next: four pages, and two or three more while the weekly session is due
/// (`WeeklySession`), between Review and Plan (`SessionPages`).
///
/// 1. **Intro**: "Let's review today and plan tomorrow", or after a missed
///    evening "Let's review yesterday and plan today" (timeline-redesign D3).
/// 2. **Review**: the unreviewed days' todos, oldest first (D2). Next applies
///    the choices; Skip sends every todo without one to the backlog.
/// - **Close the Week**, **Goals for the Month** and **Goals for the Week**,
///   when due: how each goal of an earlier week or month ended
///   (`CloseWeekPage`), then the goals of the planned week's month, at its
///   first planned week, and of the week itself (`PeriodGoalsPage`). Each
///   goals page's Next marks its period as planned.
/// 3. **Plan**: the planned day with the backlog, the tasks marked for it
///    first (`PlanningPage`).
/// 4. **Your plan**: the planned day as a timeline or a list
///    (`PlanResultPage`). Done ends the session.
///
/// The planned day P is `RootView`'s: the standard day, today before the
/// evening start and tomorrow from it, applied on activation, a reminder tap
/// and Settings closing (`PlanActivation`). A new P starts the session over.
struct PlanView: View {
    /// P as last applied; read through `PlanDay.clamped`, so a day left
    /// behind by midnight shows as today.
    let planDay: CalendarDay
    /// The evening start `RootView` has applied, which decides whether today
    /// can be reviewed.
    let evening: EveningTime
    /// The Weekly Goals setting `RootView` has applied: the planning day, and
    /// whether the session sets the week's goals.
    let weekly: WeeklyPlanning
    /// When the evening reminder was last tapped: a tap after a finished
    /// session shows its start again.
    let sessionOpenedAt: Date?

    typealias Page = SessionPage

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.undoManager) private var undoManager
    /// The window's alert, for a block edit or an undo that fails to save.
    @Environment(\.saveFailures) private var failures
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nil in previews without one. Only `arrivals` is read.
    @Environment(EveningReminder.self) private var reminder: EveningReminder?
    // Every review, one small row per reviewed day: the unreviewed days are
    // found against all of them.
    @Query private var reviews: [DayReview]
    // One small row per planned week, and every goal (a few dozen at most):
    // whether the weekly session is due, and what it closes and suggests.
    @Query private var periodPlans: [PeriodPlan]
    @Query private var goals: [Goal]
    /// Holds the weekly session until the store has heard from iCloud.
    private let imports = LaunchImportWatch.shared
    /// The plans as fetched after the last import, for those the query above
    /// misses.
    @State private var fetchedPlans = FetchedPlans()

    /// The page shown, and the weekly periods the session keeps past the
    /// intro. Every page change goes through `go(to:due:)`.
    @State private var progress = SessionProgress()
    /// Each unreviewed day's choices, until Next or Skip applies them.
    @State private var choices = EveningChoices()
    /// Rows left to decide, as the review page counts them; nil until it has.
    @State private var reviewLeft: Int?
    /// The days this session reviewed, for the review page after Back.
    @State private var reviewedDays: [CalendarDay] = []
    /// Close the Week's choices, until Next or Skip applies them.
    @State private var closing = WeekClosing()
    /// The goals this session closed, for the page after Back.
    @State private var closedGoalIDs: [UUID] = []
    /// The goal week this session marked as planned, so its page stays in
    /// the session once the week is no longer due.
    @State private var finishedWeek: Range<CalendarDay>?
    /// The month this session marked as planned, likewise.
    @State private var finishedMonth: Range<CalendarDay>?
    @State private var goalsSaveFailed = false
    /// The P whose session ended with Done, kept across launches so a
    /// planned day doesn't offer its review again. A `CalendarDay` number,
    /// `StoredDay.none` for none.
    @AppStorage(StoredDay.planSessionEndedKey) private var endedOnNumber = StoredDay.none

    private var endedOn: CalendarDay? {
        get { StoredDay.day(endedOnNumber) }
        nonmutating set { endedOnNumber = StoredDay.number(newValue) }
    }
    @State private var saveFailed = false
    @State private var finishedCount = 0
    /// The block whose task is open, pushed on the tab's stack.
    @State private var openedBlock: Block?
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Plan")

    private var page: Page { progress.page }

    /// No periods: what entering the intro passes, which clears the pins.
    private static let nothingDue = WeeklySession.SessionPeriods()

    var body: some View {
        // Only the blocks that can make a day up to today unreviewed
        // (`Block.reviewCandidates`), so the fetch grows with what waits for
        // review, not with history.
        BlockQueries(Block.reviewCandidates(before: clock.tomorrow, reviews: reviews)) { candidates in
            content(candidates)
        }
        .onChange(of: imports.importsEnded, initial: true) { _, through in
            if let error = fetchedPlans.refresh(through: through, fetch: { try modelContext.fetch(FetchDescriptor()) }) {
                Self.logger.error("Fetching the period plans failed: \(error, privacy: .public)")
            }
        }
    }

    /// The query's plans with those fetched after the last import.
    /// Duplicates don't matter: a period is planned if any plan holds it.
    private var plans: [PlannedPeriod] { periodPlans.map(\.planned) + fetchedPlans.plans }

    @ViewBuilder
    private func content(_ candidates: [Block]) -> some View {
        // A reminder that arrives while Plan is up marks the evening start:
        // reading `arrivals` redraws Plan, which recomputes the days at once.
        let _ = reminder?.arrivals
        let step = PlanStep(
            planDay: planDay, now: clock.currentDate, today: clock.today, blocks: candidates, reviews: reviews,
            evening: evening
        )
        let plannedDay = step.plannedDay
        let week = weekState(plannedDay: plannedDay)
        let pages = SessionPages(
            reviews: !step.unreviewed.isEmpty || !reviewedDays.isEmpty,
            closesGoals: !week.toClose.isEmpty || !week.closed.isEmpty, setsMonthGoals: week.month != nil,
            setsWeekGoals: week.week != nil
        )
        let words = EveningWords(
            reviewDays: step.unreviewed, planDay: plannedDay, today: clock.today, setsWeekGoals: week.isDue,
            setsMonthGoals: week.monthIsDue
        )
        VStack(spacing: 0) {
            if pinsTitle { pinnedTitle(words: words, plannedDay: plannedDay, week: week) }
            // A real container, so the cross-fade applies to the switch
            // between pages rather than to each branch.
            ZStack {
                Group {
                    switch page {
                    case .intro:
                        intro(words: words, plannedDay: plannedDay, pages: pages, due: week.due)
                    case .review:
                        if step.unreviewed.isEmpty {
                            reviewed(words: words)
                        } else {
                            EveningReviewPage(
                                days: step.unreviewed, choices: choices, words: words,
                                onLeftChange: { reviewLeft = $0 }
                            )
                        }
                    case .closeGoals:
                        CloseWeekPage(
                            goals: week.toClose, closed: week.closed, reviewed: week.reviewed,
                            continuedIDs: week.continuedIDs, closing: closing, planningDay: weekly.planningDay
                        ) { outcome, goal in closing.choose(outcome, for: goal) }
                    case .monthGoals:
                        if let range = week.month {
                            PeriodGoalsPage(
                                horizon: .month, period: range, goals: week.monthGoals,
                                suggestions: week.monthSuggestions,
                                continuedIDs: week.continuedIDs, ahead: week.ahead
                            )
                        }
                    case .weekGoals:
                        if let range = week.week {
                            PeriodGoalsPage(
                                horizon: .week, period: range, goals: week.goals, suggestions: week.suggestions,
                                continuedIDs: week.continuedIDs
                            )
                        }
                    case .plan:
                        PlanningPage(
                            day: plannedDay, markedTitle: "For \(words.carryTitle)", dayName: words.carryTitle,
                            planningDay: weekly.planningDay, onOpen: open
                        )
                    case .result:
                        PlanResultPage(day: plannedDay, onOpen: open)
                    }
                }
                .transition(ReviewStyle.dayTransition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(title(words: words))
        .navigationSubtitle(subtitle(words: words, plannedDay: plannedDay, week: week))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { toolbar(step: step, week: week, pages: pages) }
        .navigationDestination(item: $openedBlock) { block in
            OpenedBlockDetail(
                block: block, actions: detailActions(for:), footnote: detailFootnote(for:), close: { openedBlock = nil }
            )
        }
        // The goals pages open a goal, and a goal its tasks, as the Goals
        // tab does.
        .goalDestinations()
        .alert("Couldn't Save the Review", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your choices are kept. Try Next again.")
        }
        .alert("Couldn't Save the Goals", isPresented: $goalsSaveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your choices are kept. Try Next again.")
        }
        // A new planned day starts the session over: the evening flip, or
        // the morning after. A launch's first activation, which moves P to
        // the day just finished, keeps it ended (`PlanSessionEnd`). A new
        // planning day from Settings, which moves the goal week, starts over
        // too.
        .onChange(of: plannedDay) { _, newDay in
            restart()
            endedOn = PlanSessionEnd.after(newPlannedDay: newDay, endedOn: endedOn)
        }
        .onChange(of: weekly) {
            restart()
            endedOn = nil
        }
        .onChange(of: sessionOpenedAt) {
            if endedOn != nil {
                endedOn = nil
                go(to: .intro, due: Self.nothingDue)
            }
        }
        .animation(ReviewStyle.dayAnimation(reduceMotion: reduceMotion), value: progress.page)
        #if os(iOS)
        .sensoryFeedback(.success, trigger: finishedCount)
        #endif
    }

    // MARK: Pages

    private func intro(
        words: EveningWords, plannedDay: CalendarDay, pages: SessionPages, due: WeeklySession.SessionPeriods
    ) -> some View {
        let isEnded = endedOn == plannedDay
        return CenteredScroll {
            introStack(words: words, plannedDay: plannedDay, pages: pages, due: due, isEnded: isEnded)
        }
    }

    private func introStack(
        words: EveningWords, plannedDay: CalendarDay, pages: SessionPages, due: WeeklySession.SessionPeriods,
        isEnded: Bool
    ) -> some View {
        VStack(spacing: Spacing.l) {
            Spacer(minLength: Spacing.xl)
            Image(systemName: isEnded ? "checkmark.circle" : "moon.stars")
                .font(TypeScale.glyphLarge)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(isEnded ? "\(words.carryTitle) is planned." : words.headline)
                .font(TypeScale.largeTitle)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            introDetail(isEnded: isEnded, words: words)
                .font(TypeScale.subhead)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Group {
                if isEnded {
                    Button("Plan Again") { go(to: .plan, due: due) }
                        .buttonStyle(.bordered)
                } else {
                    // Waits while an import could still take the weekly
                    // pages away, so the session's pages hold what's due
                    // (`weekState`).
                    let waits = WeeklySession.startWaits(
                        plannedDay: plannedDay, plans: plans, weekly: weekly,
                        importReady: imports.isReady(fetchedThrough: fetchedPlans.through)
                    )
                    Button(waits && imports.isHolding ? "Checking iCloud…" : "Start") { advance(pages, due: due) }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.accentFill)
                        .disabled(waits)
                }
            }
            .controlSize(.large)
            .padding(.top, Spacing.s)
            if isEnded {
                // 24 pt under Plan Again, like the gap above it: an optional
                // offer, apart from the screen's own control.
                EveningReminderOfferRow()
                    .padding(.top, Spacing.s)
            }
            Spacer(minLength: Spacing.xl)
        }
        .padding(.horizontal, Spacing.xl)
        .frame(maxWidth: PlanViewStyle.introMaxWidth)
    }

    @ViewBuilder
    private func introDetail(isEnded: Bool, words: EveningWords) -> some View {
        if isEnded {
            Text("It's on the Timeline. Change it there any time.")
        } else if let first = words.reviewDays.first, let last = words.reviewDays.last {
            // The review page's own rows, from a query of the whole days:
            // Plan's candidate fetch can leave out a done block with a
            // confirmed time on a day that needs review again.
            BlockQuery(Block.onDays(from: first, through: last)) { blocks in
                let waiting = words.reviewDays.reduce(0) { $0 + Block.review(on: $1, from: blocks).count }
                Text(words.introDetail(waiting: waiting))
            }
        } else {
            Text("Nothing is waiting for review.")
        }
    }

    /// The review page after Back, once this session reviewed every day.
    private func reviewed(words: EveningWords) -> some View {
        ContentUnavailableView {
            Label("All Reviewed", systemImage: "checkmark.circle")
        } description: {
            Text(reviewedDays.isEmpty
                 ? "Nothing is waiting for review."
                 : "Done tasks are recorded, and the rest went where you sent them.")
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private func toolbar(step: PlanStep, week: WeekState, pages: SessionPages) -> some ToolbarContent {
        if page != .intro {
            ToolbarItem(placement: .navigation) {
                Button("Back", systemImage: "chevron.left") {
                    go(to: pages.previous(before: page) ?? .intro, due: week.due)
                }
            }
        }
        // One builder per page: a single chain of them is more than the type
        // checker gets through.
        if page == .review { reviewItems(step: step, pages: pages, due: week.due) }
        if page == .closeGoals { closeGoalsItems(week: week, pages: pages) }
        if page == .monthGoals { prominentItem("Next") { finishMonth(week, pages: pages) } }
        if page == .weekGoals { prominentItem("Next") { finishWeek(week, pages: pages) } }
        if page == .plan { prominentItem("Next") { go(to: .result, due: week.due) } }
        if page == .result { prominentItem("Done") { done(plannedDay: step.plannedDay) } }
    }

    private func prominentItem(_ title: String, action: @escaping () -> Void) -> some ToolbarContent {
        ToolbarItem {
            Button(title, action: action)
                .buttonStyle(.borderedProminent)
                .tint(Palette.accentFill)
        }
    }

    @ToolbarContentBuilder
    private func reviewItems(
        step: PlanStep, pages: SessionPages, due: WeeklySession.SessionPeriods
    ) -> some ToolbarContent {
        if !step.unreviewed.isEmpty {
            ToolbarItem {
                Button("Skip") { finishReview(step: step, filling: .backlog, pages: pages, due: due) }
                    .accessibilityHint("Sends every task without a choice to the backlog")
            }
        }
        ToolbarItem {
            // Not ready until the page has counted.
            let left = step.unreviewed.isEmpty ? 0 : reviewLeft ?? 1
            Button("Next") {
                if step.unreviewed.isEmpty {
                    advance(pages, due: due)
                } else {
                    finishReview(step: step, filling: nil, pages: pages, due: due)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(Palette.accentFill)
            .disabled(left > 0)
            .accessibilityHint(left > 0 ? "\(left) left to decide" : "")
        }
    }

    @ToolbarContentBuilder
    private func closeGoalsItems(week: WeekState, pages: SessionPages) -> some ToolbarContent {
        if !week.toClose.isEmpty {
            ToolbarItem {
                Button("Skip") { closeWeek(week, filling: .continued, pages: pages) }
                    .accessibilityHint("Continues every goal without a choice")
            }
        }
        ToolbarItem {
            let left = closing.left(in: week.toClose)
            Button("Next") { closeWeek(week, filling: nil, pages: pages) }
                .buttonStyle(.borderedProminent)
                .tint(Palette.accentFill)
                .disabled(left > 0)
                .accessibilityHint(left > 0 ? "\(left) left to decide" : "")
        }
    }

    // MARK: Moving between pages

    /// Shows `newPage`. `due` is what the render the action came from found
    /// due: leaving the intro, the session keeps it (`SessionProgress`).
    private func go(to newPage: Page, due: WeeklySession.SessionPeriods) {
        progress.go(to: newPage, due: due)
    }

    /// On to the session's next page (`SessionPages`).
    private func advance(_ pages: SessionPages, due: WeeklySession.SessionPeriods) {
        if let next = pages.next(after: page) { go(to: next, due: due) }
    }

    /// What the weekly pages show for the planned day.
    private struct WeekState {
        /// What's due in this render, for the page change an action makes.
        var due = WeeklySession.SessionPeriods()
        /// The goal week the pages are for: the one due on the intro, the
        /// one the session left the intro with past it (`SessionProgress`),
        /// or the one this session already marked as planned. Nil without
        /// weekly pages.
        var week: Range<CalendarDay>?
        /// Still to be marked as planned, or past the intro, a week the
        /// session kept.
        var isDue = false
        /// The month Goals for the Month is for, likewise: the week's month
        /// while it's due or kept, or the one this session marked as planned.
        /// Nil without the page.
        var month: Range<CalendarDay>?
        var monthIsDue = false
        /// Open goals of earlier weeks, oldest week first.
        var toClose: [Goal] = []
        /// The goals this session closed.
        var closed: [Goal] = []
        /// Every goal of those goals' weeks, for the result line.
        var reviewed: [Goal] = []
        /// The week's own goals, and what could become one.
        var goals: [Goal] = []
        var suggestions: [Goal] = []
        /// The month's own goals, and the projects that could become one.
        var monthGoals: [Goal] = []
        var monthSuggestions: [Goal] = []
        /// Open goals of the later months the month page offers, for its
        /// Coming Up.
        var ahead: [Goal] = []
        /// `Goal.continuedIDs(among:)` of every goal, for the pages' rows and
        /// result lines. Built here, past the early return, so the pages
        /// without goals don't scan them.
        var continuedIDs: Set<UUID> = []
    }

    private func weekState(plannedDay: CalendarDay) -> WeekState {
        let due = WeeklySession.duePeriods(
            plannedDay: plannedDay, plans: plans, weekly: weekly,
            importReady: imports.isReady(fetchedThrough: fetchedPlans.through)
        )
        // Past the intro, the periods the session left it with: a return's
        // hold or a plan imported mid-session would blank the page shown.
        let shown = progress.periods(due: due)
        guard let week = shown.week ?? finishedWeek else { return WeekState(due: due) }
        let planningDay = weekly.planningDay
        let toClose = WeeklySession.goalsToClose(from: goals, before: week, planningDay: planningDay)
        let closed = closedGoalIDs.compactMap { id in goals.first { $0.id == id } }
        // A month this session planned stays only while its week is the one
        // shown.
        let month = shown.month ?? finishedMonth.flatMap {
            $0 == GoalPeriod.month(ofWeek: week) ? $0 : nil
        }
        return WeekState(
            due: due, week: week, isDue: shown.week != nil, month: month, monthIsDue: shown.month != nil,
            toClose: toClose, closed: closed,
            reviewed: WeeklySession.goalsInResult(
                from: goals, periodsOf: toClose + closed, planningDay: planningDay
            ),
            goals: WeeklySession.goals(of: week, from: goals, planningDay: planningDay),
            suggestions: WeeklySession.suggestions(from: goals, for: week, planningDay: planningDay),
            monthGoals: month.map { WeeklySession.goals(of: $0, .month, from: goals, planningDay: planningDay) } ?? [],
            monthSuggestions: month.map {
                WeeklySession.suggestions(from: goals, for: $0, .month, planningDay: planningDay)
            } ?? [],
            ahead: month.map { WeeklySession.aheadGoals(after: $0, from: goals, planningDay: planningDay) } ?? [],
            continuedIDs: Goal.continuedIDs(among: goals)
        )
    }

    /// Close the Week's Next (every goal decided) or Skip (`fill` for the
    /// rest): closes the goals in one save, then goes on.
    private func closeWeek(_ week: WeekState, filling fill: Goal.Outcome?, pages: SessionPages) {
        guard let range = week.week else { return advance(pages, due: week.due) }
        do {
            let closed = try withAnimation(Motion.standard(reduceMotion: reduceMotion)) {
                try WeeklySession.close(
                    week.toClose, closing: closing, filling: fill, into: range, now: clock.currentDate,
                    in: modelContext
                )
            }
            closedGoalIDs += closed.map(\.id)
            closing = WeekClosing()
            // By order, so it holds although closing the goals may have
            // taken this page out of `pages`, which was built before.
            advance(pages, due: week.due)
        } catch {
            Self.logger.error("Closing the week's goals failed: \(error, privacy: .public)")
            goalsSaveFailed = true
        }
    }

    /// Goals for the Week's Next: marks the week as planned, with or without
    /// goals, so the weekly pages don't return tomorrow.
    private func finishWeek(_ week: WeekState, pages: SessionPages) {
        guard let range = week.week else { return go(to: .plan, due: week.due) }
        do {
            try WeeklySession.finish(week: range, now: clock.currentDate, in: modelContext)
            finishedWeek = range
            go(to: .plan, due: week.due)
        } catch {
            Self.logger.error("Marking the week as planned failed: \(error, privacy: .public)")
            goalsSaveFailed = true
        }
    }

    /// Goals for the Month's Next: marks the month as planned, with or
    /// without goals, so the page doesn't return with the month's next week.
    private func finishMonth(_ week: WeekState, pages: SessionPages) {
        guard let range = week.month else { return advance(pages, due: week.due) }
        do {
            try WeeklySession.finish(month: range, now: clock.currentDate, in: modelContext)
            finishedMonth = range
            advance(pages, due: week.due)
        } catch {
            Self.logger.error("Marking the month as planned failed: \(error, privacy: .public)")
            goalsSaveFailed = true
        }
    }

    /// Next (every row decided) or Skip (`fill` for the rest): applies each
    /// day's choices, oldest first, then goes on.
    private func finishReview(
        step: PlanStep, filling fill: QuickReview.Choice?, pages: SessionPages, due: WeeklySession.SessionPeriods
    ) {
        do {
            try choices.finishing {
                try withAnimation(Motion.standard(reduceMotion: reduceMotion)) {
                    // Day by day, so a day saved before a later one fails
                    // still counts as reviewed here.
                    try DayReview.finishQuick(
                        days: step.unreviewed, reviews: choices.reviews, filling: fill, targetDay: step.plannedDay,
                        now: clock.currentDate, in: modelContext
                    ) { day in
                        reviewedDays.append(day)
                        choices.clear(day)
                    }
                }
            }
            // `pages` was built with the review in it, which is all the next
            // page depends on.
            advance(pages, due: due)
        } catch {
            Self.logger.error("Finishing the evening review failed: \(error, privacy: .public)")
            saveFailed = true
        }
    }

    private func done(plannedDay: CalendarDay) {
        finishedCount += 1
        endedOn = plannedDay
        go(to: .intro, due: Self.nothingDue)
    }

    private func restart() {
        go(to: .intro, due: Self.nothingDue)
        choices.removeAll()
        reviewedDays = []
        closing = WeekClosing()
        closedGoalIDs = []
        finishedWeek = nil
        finishedMonth = nil
        openedBlock = nil
    }

    // MARK: Opened task

    private func open(_ block: Block) {
        openedBlock = block
    }

    /// What touch can't reach from the block itself (a long press lifts a
    /// timeline block): Move to Anytime for an open timed block, and Remove
    /// from … for one that hasn't started.
    private func detailActions(for block: Block) -> [TodoDetailView.BlockAction] {
        guard block.isOpen else { return [] }
        let editing = BlockEditing(
            context: modelContext, undoManager: undoManager, failures: failures, reduceMotion: reduceMotion,
            logger: Self.logger
        )
        let name = block.todo?.title ?? ""
        var actions: [TodoDetailView.BlockAction] = []
        if block.isReschedulable {
            actions.append(TodoDetailView.BlockAction(title: "Move to Anytime") {
                // Read again: another window or device may have deleted it since.
                guard !block.isGone,
                      !TimelineGeometry.clockIsBehind(day: block.day, today: clock.today, now: clock.currentDate)
                else { return }
                if let message = editing.makeAnytime(block).announcement("\(name) moved to anytime") {
                    announceEdit(message)
                }
            })
        }
        if block.isRemovableFromPlan(today: clock.today, now: clock.currentDate) {
            let dayName = DayTitle(day: block.day, today: clock.today).title
            actions.append(TodoDetailView.BlockAction(title: "Remove from \(dayName)", role: .destructive) {
                guard !block.isGone, block.isRemovableFromPlan(today: clock.today, now: clock.currentDate) else {
                    return announceEdit("\(name) can't be removed any more")
                }
                openedBlock = nil
                let message = BlockRemoval.removed(block) {
                    editing.remove($0, today: clock.today, now: clock.currentDate)
                }
                if let message { announceEdit(message) }
            })
        }
        return actions
    }

    /// "The task stays done." under a leftover's Remove, while it's offered.
    private func detailFootnote(for block: Block) -> String? {
        let removable = block.isRemovableFromPlan(today: clock.today, now: clock.currentDate)
        return BlockRemoval.footnote(for: block, removable: removable)
    }

    // MARK: Titles

    private func title(words: EveningWords) -> String {
        switch page {
        case .intro: "Plan"
        case .review: words.reviewDays.isEmpty ? "Review" : words.reviewTitle
        case .closeGoals: "Close the Week"
        case .monthGoals: "Goals for the Month"
        case .weekGoals: "Goals for the Week"
        case .plan: words.planTitle
        case .result: "Your Plan for \(words.carryTitle)"
        }
    }

    private func subtitle(words: EveningWords, plannedDay: CalendarDay, week: WeekState) -> String {
        switch page {
        case .intro, .review, .closeGoals: ""
        case .monthGoals: week.month.map { GoalPeriod.label(for: $0, horizon: .month) } ?? ""
        case .weekGoals: week.week.map { GoalPeriod.label(for: $0, horizon: .week) } ?? ""
        case .plan, .result: plannedDay.formatted(.dateTime.weekday(.wide).day().month(.wide))
        }
    }

    /// iPad: the floating tab bar covers the bar's title, so it's a row of
    /// its own above the page, as on the Timeline.
    private var pinsTitle: Bool {
        #if os(iOS)
        sizeClass == .regular
        #else
        false
        #endif
    }

    @ViewBuilder
    private func pinnedTitle(words: EveningWords, plannedDay: CalendarDay, week: WeekState) -> some View {
        let subtitle = subtitle(words: words, plannedDay: plannedDay, week: week)
        VStack(alignment: .leading, spacing: Spacing.half) {
            Text(title(words: words))
                .font(TypeScale.largeTitle)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(TypeScale.subhead)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.s)
    }
}

enum PlanViewStyle {
    /// The intro's text column on wide layouts.
    static let introMaxWidth: CGFloat = 520
}

/// Content centred in the available height that scrolls only once it's
/// taller, as the intro is at the largest text sizes, in a short window, or
/// with the reminder offer under Plan Again.
struct CenteredScroll<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, minHeight: height)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
    }
}

// MARK: - Previews

#if DEBUG
/// Plan over an in-memory store at a fixed time, Friday 30 October 2026.
private struct PlanPreview: View {
    let container: ModelContainer
    let clock: DayClock
    let planDay: CalendarDay

    init(hour: Int = 20, daysAgo: Int = 0) {
        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: hour))!
        container = try! AppSchema.inMemoryContainer()
        let context = container.mainContext
        let day = CalendarDay(now).adding(days: -daysAgo)
        for (index, sample) in [("Morning run", 7 * 60, true), ("Call the bank", 11 * 60, false),
                                ("Write the proposal", 14 * 60, false)].enumerated() {
            let todo = Todo(title: sample.0, estimateMinutes: 30, backlogSortIndex: Double(index))
            context.insert(todo)
            let block = Block(todo: todo, day: day, startMinute: sample.1, plannedMinutes: 30)
            context.insert(block)
            if sample.2 { block.markDone(at: now) }
        }
        context.insert(Todo(title: "Renew passport", estimateMinutes: 60, backlogSortIndex: 10))
        clock = DayClock(now: { now })
        planDay = PlanDay.standard(now: now, evening: .default)
    }

    var body: some View {
        NavigationStack { PlanView(planDay: planDay, evening: .default, weekly: .default, sessionOpenedAt: nil) }
            .environment(clock)
            .modelContainer(container)
    }
}

#Preview("Evening") {
    PlanPreview()
}

#Preview("Morning after a missed evening") {
    PlanPreview(hour: 8, daysAgo: 1)
}
#endif
