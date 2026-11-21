import os
import SwiftData
import SwiftUI

/// The Plan tab: the evening session as a short questionnaire of four pages,
/// with Back and Next.
///
/// 1. **Intro**: "Let's review today and plan tomorrow", or after a missed
///    evening "Let's review yesterday and plan today" (timeline-redesign D3).
/// 2. **Review**: the unreviewed days' todos, oldest first (D2). Next applies
///    the choices; Skip sends every todo without one to the backlog.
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
    let planDay: Date
    /// The evening start `RootView` has applied, which decides whether today
    /// can be reviewed.
    let evening: EveningTime
    /// When the evening reminder was last tapped: a tap after a finished
    /// session shows its start again.
    let sessionOpenedAt: Date?

    enum Page: Int, Comparable {
        case intro, review, plan, result
        static func < (lhs: Page, rhs: Page) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nil in previews without one. Only `arrivals` is read.
    @Environment(EveningReminder.self) private var reminder: EveningReminder?
    // Every review, one small row per reviewed day: the unreviewed days are
    // found against all of them.
    @Query private var reviews: [DayReview]

    @State private var page = Page.intro
    /// Each unreviewed day's choices, until Next or Skip applies them.
    @State private var choices = EveningChoices()
    /// Rows left to decide, as the review page counts them; nil until it has.
    @State private var reviewLeft: Int?
    /// The days this session reviewed, for the review page after Back.
    @State private var reviewedDays: [Date] = []
    /// The P whose session ended with Done, kept across launches so a
    /// planned day doesn't offer its review again. 0 for none.
    @AppStorage(PlanView.endedOnKey) private var endedOnTime: Double = 0
    static let endedOnKey = "planSessionEndedOn"

    private var endedOn: Date? {
        get { endedOnTime == 0 ? nil : Date(timeIntervalSinceReferenceDate: endedOnTime) }
        nonmutating set { endedOnTime = newValue?.timeIntervalSinceReferenceDate ?? 0 }
    }
    @State private var saveFailed = false
    @State private var finishedCount = 0
    /// The block whose task is open, pushed on the tab's stack.
    @State private var openedBlock: Block?
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Plan")

    var body: some View {
        // Only the blocks that can make a day up to today unreviewed
        // (`Block.reviewCandidates`), so the fetch grows with what waits for
        // review, not with history.
        BlockQueries(Block.reviewCandidates(before: clock.tomorrow, reviews: reviews)) { candidates in
            content(candidates)
        }
    }

    @ViewBuilder
    private func content(_ candidates: [Block]) -> some View {
        // A reminder that arrives while Plan is up marks the evening start:
        // reading `arrivals` redraws Plan, which recomputes the days at once.
        let _ = reminder?.arrivals
        let step = PlanStep(
            planDay: planDay, now: clock.currentDate, today: clock.today, blocks: candidates, reviews: reviews,
            evening: evening, skippedAt: nil, sessionOpenedAt: nil
        )
        let plannedDay = step.plannedDay
        let words = EveningWords(reviewDays: step.unreviewed, planDay: plannedDay, today: clock.today)
        VStack(spacing: 0) {
            if pinsTitle { pinnedTitle(words: words, plannedDay: plannedDay) }
            // A real container, so the cross-fade applies to the switch
            // between pages rather than to each branch.
            ZStack {
                Group {
                    switch page {
                    case .intro:
                        intro(words: words, plannedDay: plannedDay)
                    case .review:
                        if step.unreviewed.isEmpty {
                            reviewed(words: words)
                        } else {
                            EveningReviewPage(
                                days: step.unreviewed, choices: choices, words: words,
                                onLeftChange: { reviewLeft = $0 }
                            )
                        }
                    case .plan:
                        PlanningPage(
                            day: plannedDay, markedTitle: "For \(words.carryTitle)", dayName: words.carryTitle,
                            onOpen: open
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
        .navigationSubtitle(subtitle(words: words, plannedDay: plannedDay))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { toolbar(step: step, words: words) }
        .navigationDestination(item: $openedBlock) { block in
            if let todo = block.todo {
                // Keyed by the todo, so a second open never reuses the first's drafts.
                TodoDetailView(todo: todo, blockActions: detailActions(for: block)).id(todo.persistentModelID)
            }
        }
        .alert("Couldn't Save the Review", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your choices are kept. Try Next again.")
        }
        // A new planned day starts the session over: the evening flip, or
        // the morning after.
        .onChange(of: plannedDay) { restart() }
        .onChange(of: sessionOpenedAt) {
            if endedOn != nil {
                endedOn = nil
                page = .intro
            }
        }
        .animation(ReviewStyle.dayAnimation(reduceMotion: reduceMotion), value: page)
        #if os(iOS)
        .sensoryFeedback(.success, trigger: finishedCount)
        #endif
    }

    // MARK: Pages

    private func intro(words: EveningWords, plannedDay: Date) -> some View {
        let isEnded = endedOn == plannedDay
        return VStack(spacing: Spacing.l) {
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
                    Button("Plan Again") { go(to: .plan) }
                        .buttonStyle(.bordered)
                } else {
                    Button("Start") { start(words: words) }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.accentFill)
                }
            }
            .controlSize(.large)
            .padding(.top, Spacing.s)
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
                Text("\(waiting) \(waiting == 1 ? "task" : "tasks") to review, then \(words.planName)'s plan.")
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
    private func toolbar(step: PlanStep, words: EveningWords) -> some ToolbarContent {
        if page != .intro {
            ToolbarItem(placement: .navigation) {
                Button("Back", systemImage: "chevron.left") { back(step: step) }
            }
        }
        if page == .review {
            if !step.unreviewed.isEmpty {
                ToolbarItem {
                    Button("Skip") { finishReview(step: step, filling: .backlog) }
                        .accessibilityHint("Sends every task without a choice to the backlog")
                }
            }
            ToolbarItem {
                // Not ready until the page has counted.
                let left = step.unreviewed.isEmpty ? 0 : reviewLeft ?? 1
                Button("Next") {
                    if step.unreviewed.isEmpty { go(to: .plan) } else { finishReview(step: step, filling: nil) }
                }
                .buttonStyle(.borderedProminent)
                .tint(Palette.accentFill)
                .disabled(left > 0)
                .accessibilityHint(left > 0 ? "\(left) left to decide" : "")
            }
        } else if page == .plan {
            ToolbarItem {
                Button("Next") { go(to: .result) }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.accentFill)
            }
        } else if page == .result {
            ToolbarItem {
                Button("Done") { done(plannedDay: step.plannedDay) }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.accentFill)
            }
        }
    }

    // MARK: Moving between pages

    private func go(to newPage: Page) {
        page = newPage
    }

    private func start(words: EveningWords) {
        go(to: words.reviewDays.isEmpty ? .plan : .review)
    }

    private func back(step: PlanStep) {
        switch page {
        case .intro: break
        case .review: go(to: .intro)
        case .plan: go(to: step.unreviewed.isEmpty && reviewedDays.isEmpty ? .intro : .review)
        case .result: go(to: .plan)
        }
    }

    /// Next (every row decided) or Skip (`fill` for the rest): applies each
    /// day's choices, oldest first, then plans.
    private func finishReview(step: PlanStep, filling fill: QuickReview.Choice?) {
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
            go(to: .plan)
        } catch {
            Self.logger.error("Finishing the evening review failed: \(error, privacy: .public)")
            saveFailed = true
        }
    }

    private func done(plannedDay: Date) {
        finishedCount += 1
        endedOn = plannedDay
        go(to: .intro)
    }

    private func restart() {
        page = .intro
        choices.removeAll()
        reviewedDays = []
        endedOn = nil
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
        let editing = BlockEditing(context: modelContext, reduceMotion: reduceMotion, logger: Self.logger)
        let name = block.todo?.title ?? ""
        var actions: [TodoDetailView.BlockAction] = []
        if block.isReschedulable {
            actions.append(TodoDetailView.BlockAction(title: "Move to Anytime") {
                guard !TimelineGeometry.clockIsBehind(day: block.day, today: clock.today, now: clock.currentDate)
                else { return }
                if let message = editing.makeAnytime(block).announcement("\(name) moved to anytime") {
                    announceEdit(message)
                }
            })
        }
        if block.isRemovableFromPlan(today: clock.today, now: clock.currentDate) {
            let dayName = DayTitle(day: block.day, today: clock.today).title
            actions.append(TodoDetailView.BlockAction(title: "Remove from \(dayName)", role: .destructive) {
                guard block.isRemovableFromPlan(today: clock.today, now: clock.currentDate) else {
                    return announceEdit("\(name) can't be removed any more")
                }
                openedBlock = nil
                let result = editing.remove(block, today: clock.today, now: clock.currentDate)
                if let message = result.announcement("\(name) removed") { announceEdit(message) }
            })
        }
        return actions
    }

    // MARK: Titles

    private func title(words: EveningWords) -> String {
        switch page {
        case .intro: "Plan"
        case .review: words.reviewDays.isEmpty ? "Review" : words.reviewTitle
        case .plan: words.planTitle
        case .result: "Your Plan for \(words.carryTitle)"
        }
    }

    private func subtitle(words: EveningWords, plannedDay: Date) -> String {
        switch page {
        case .intro, .review: ""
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
    private func pinnedTitle(words: EveningWords, plannedDay: Date) -> some View {
        let subtitle = subtitle(words: words, plannedDay: plannedDay)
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

// MARK: - Previews

#if DEBUG
/// Plan over an in-memory store at a fixed time, Friday 30 October 2026.
private struct PlanPreview: View {
    let container: ModelContainer
    let clock: DayClock
    let planDay: Date

    init(hour: Int = 20, daysAgo: Int = 0) {
        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: hour))!
        container = try! ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: now)!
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
        NavigationStack { PlanView(planDay: planDay, evening: .default, sessionOpenedAt: nil) }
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
