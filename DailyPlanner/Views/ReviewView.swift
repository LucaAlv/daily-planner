import os
import SwiftData
import SwiftUI

/// One day's review: every block gets an outcome, done blocks get a confirmed
/// actual time, and Finish applies it all with one save. Until then the
/// choices live in a `ReviewSession`, so every tap is reversible.
///
/// `blocks` is live (`Block.review(on: day)`), so a tick on Today mid-review
/// moves the row and asks for a fresh choice. Give the view `.id(day)` and a
/// session per day, so the choices start over for each day. The navigation
/// title is the caller's.
struct ReviewView: View {
    let day: Date
    let blocks: [Block]
    /// Where Tomorrow puts blocks: the Plan tab's planned day.
    let targetDay: Date
    /// What the not-done outcome that carries a block to `targetDay` reads:
    /// "Tomorrow", or "Today" when the planned day is today.
    let carryTitle: String
    /// The stored confirmed times of the days before `day` in the summary's
    /// window (`EstimateAccuracy.earlierSample`), computed once by the caller.
    let priorAccuracy: EstimateAccuracy.Sample
    /// Called after a successful save; the day then leaves `unreviewedDays`.
    let onFinished: () -> Void

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The choices so far. Owned by the caller, so they outlive this view
    /// while the evening session shows planning instead ("Skip to Plan").
    let session: ReviewSession
    /// The step's title at the top of the list, where the bar can't show it.
    let stepTitle: StepTitle?
    /// This day's reviews, for when an earlier Finish moved a block.
    @Query private var reviews: [DayReview]
    /// Kept while the alert dismisses, so its text doesn't change.
    @State private var finishProblem = FinishProblem.saveFailed
    @State private var showsFinishProblem = false
    /// The row VoiceOver is on after Mark as Done or Mark as Not Done moves
    /// it to the other section.
    @AccessibilityFocusState private var focusedRow: UUID?
    /// Set once "All to Tomorrow" has shown, so it stays for this day.
    @State private var showsBatch = false
    @State private var batchTaps = 0

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Review")

    /// Why Finish saved nothing.
    private enum FinishProblem {
        case saveFailed
        /// Try Again found blocks that changed since the failed save (ticked
        /// or unticked on Today, or added) and now need a choice.
        case incomplete
    }

    init(
        day: Date, blocks: [Block], targetDay: Date, carryTitle: String = "Tomorrow",
        priorAccuracy: EstimateAccuracy.Sample, session: ReviewSession, stepTitle: StepTitle? = nil,
        onFinished: @escaping () -> Void
    ) {
        self.day = day
        self.blocks = blocks
        self.targetDay = targetDay
        self.carryTitle = carryTitle
        self.priorAccuracy = priorAccuracy
        self.session = session
        self.stepTitle = stepTitle
        self.onFinished = onFinished
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        _reviews = Query(filter: #Predicate<DayReview> { $0.day >= start && $0.day < end })
    }

    var body: some View {
        let remaining = blocks.filter { !$0.isReviewLocked && session.draft.choice(for: $0) == nil }.count
        // Once per render, outside the minute timer: every tap changes it,
        // the clock doesn't.
        let summary = DaySummary(day: day, from: blocks, draft: session.draft, markedDone: session.markedDone)
        let window = EstimateAccuracy.window(earlier: priorAccuracy, current: summary.accuracySample)
        // Redraws every minute so "Later today" turns into a missed block.
        TimelineView(.everyMinute) { _ in
            list(
                nowMinute: day == clock.today
                    ? TimelineGeometry.minuteIfToday(now: clock.currentDate, today: clock.today) : nil,
                summary: summary, window: window
            )
        }
        // Pending done rows are among `remaining`, so a digest shown at zero is final.
        .safeAreaInset(edge: .bottom) {
            finishBar(remaining: remaining, digest: remaining == 0 ? SummaryText.digest(summary) : nil)
        }
        .alert(
            finishProblem == .incomplete ? "Nothing was saved" : "Couldn't save this review",
            isPresented: $showsFinishProblem
        ) {
            switch finishProblem {
            case .saveFailed:
                // In a Task, so the alert has finished dismissing before the
                // retry presents it again.
                Button("Try Again") { Task { finish() } }
                    .keyboardShortcut(.defaultAction)
                Button("Cancel", role: .cancel) {}
            case .incomplete:
                Button("OK", role: .cancel) {}
            }
        } message: {
            switch finishProblem {
            case .saveFailed:
                Text("Your choices are still here.")
            case .incomplete:
                Text("Some blocks changed since, so the ones left need a choice first. Your other choices are still here.")
            }
        }
    }

    // MARK: List

    private func list(nowMinute: Int?, summary: DaySummary, window: EstimateAccuracy.Window?) -> some View {
        let rows = blocks.map { row(for: $0, nowMinute: nowMinute) }
        let laterToday = rows.filter { if case .notDone(_, true) = $0.kind { true } else { false } }.count
        let notDone = rows.filter { if case .notDone = $0.kind { true } else { false } }
        let undecided = notDone.filter { if case .notDone(nil, _) = $0.kind { true } else { false } }
        return ScrollViewReader { proxy in
            List {
                if let stepTitle { stepTitle.section }
                section("Done", rows.filter { if case .done = $0.kind { true } else { false } }, proxy: proxy)
                section("Not done", notDone, proxy: proxy) {
                    batchButton(undecided: undecided.map(\.block), shown: notDone.count)
                }
                section(
                    "Already decided", rows.filter { if case .decided = $0.kind { true } else { false } },
                    proxy: proxy
                )
                if summary.plannedCount > 0 {
                    ReviewSummarySection(summary: summary, window: window, laterToday: laterToday)
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #else
            .listStyle(.inset)
            #endif
            // The next row waiting for an outcome stays in view, so a long
            // review never leaves one below the fold.
            .onChange(of: undecided.first?.block.id) { old, next in
                guard old != nil, let next else { return }
                withAnimation(ReviewStyle.choiceAnimation(reduceMotion: reduceMotion)) { proxy.scrollTo(next) }
            }
        }
    }

    @ViewBuilder
    private func section(
        _ title: String, _ rows: [ReviewRow.Model], proxy: ScrollViewProxy,
        @ViewBuilder trailing: () -> some View = { EmptyView() }
    ) -> some View {
        if !rows.isEmpty {
            Section {
                ForEach(rows, id: \.block.id) { model in
                    ReviewRow(model: model) { perform($0, on: model.block) }
                        .accessibilityFocused($focusedRow, equals: model.block.id)
                        .id(model.block.id)
                }
            } header: {
                // Side by side, else the button under the title.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(title)
                        Spacer(minLength: ReviewStyle.rowSpacing)
                        trailing()
                    }
                    VStack(alignment: .leading, spacing: ReviewStyle.lineSpacing) {
                        Text(title)
                        trailing()
                    }
                }
            }
        }
    }

    /// "All to Tomorrow": the carry outcome for every not-done row still
    /// without one; rows with a choice keep it. Shown once two or more rows
    /// are not done, and then kept (dimmed when nothing is left to set) so the
    /// header doesn't jump under a finger.
    @ViewBuilder
    private func batchButton(undecided: [Block], shown: Int) -> some View {
        if shown >= 2 || showsBatch {
            Button("All to \(carryTitle)") {
                withAnimation(ReviewStyle.choiceAnimation(reduceMotion: reduceMotion)) {
                    for block in undecided { session.draft.setChoice(.tomorrow, for: block) }
                }
                batchTaps += 1
            }
            .font(ReviewStyle.batchFont)
            .textCase(nil)
            .buttonStyle(.borderless)
            .disabled(undecided.isEmpty)
            .onAppear { showsBatch = true }
            #if os(iOS)
            .sensoryFeedback(.selection, trigger: batchTaps)
            #endif
        }
    }

    private func row(for block: Block, nowMinute: Int?) -> ReviewRow.Model {
        let kind: ReviewRow.Kind
        if block.isReviewLocked {
            kind = .decided(outcome: block.outcome, movedTo: block.outcome == .moved ? movedDay(of: block) : nil)
        } else if isShownDone(block) {
            let isConfirmed = if case .done = session.draft.choice(for: block) { true } else { false }
            kind = .done(minutes: session.shownMinutes(for: block), isConfirmed: isConfirmed)
        } else {
            // From the start time alone, so a block ticked early but planned
            // later today and then marked not done isn't drawn as missed.
            var isLaterToday = false
            if let nowMinute, let startMinute = block.startMinute { isLaterToday = startMinute > nowMinute }
            kind = .notDone(ReviewRow.Outcome(session.draft.choice(for: block)), isLaterToday: isLaterToday)
        }
        return ReviewRow.Model(
            block: block, day: day, today: clock.today, kind: kind,
            hint: block.isReviewLocked ? nil : hint(for: block), carryTitle: carryTitle
        )
    }

    /// The same rule as the summary's Done count, so the two can't disagree.
    private func isShownDone(_ block: Block) -> Bool {
        session.draft.countsAsDone(block, markedDone: session.markedDone)
    }

    /// With the carry outcome selected, what it will do when that isn't
    /// simply carrying (`ReviewDraft.carryOutcome`, as Finish decides it).
    /// Else, on a row marked not done, "Still done Mon" when another block
    /// keeps the task completed. Else "Also planned Thu" when the task has an
    /// open block after this day, or "Done Mon" when another of its blocks
    /// completed it.
    private func hint(for block: Block) -> ReviewRow.Hint? {
        let draft = session.draft
        if draft.choice(for: block) == .tomorrow {
            switch draft.carryOutcome(
                for: block, from: blocks, markedDone: session.markedDone, target: targetDay, today: clock.today
            ) {
            case .stays(let day): return .staysPlanned(day)
            case .moves(let day): return .movesFrom(day)
            case .wontCarry: return .wontCarry
            case .carry: break
            }
        }
        if draft.isMarkedNotDone(block),
           let day = draft.stillDoneDay(for: block, from: blocks, markedDone: session.markedDone) {
            return .stillDone(day)
        }
        let calendar = Calendar.current
        let others = (block.todo?.blocks ?? []).filter { $0 !== block }
        if let later = others.filter({ $0.isOpen && calendar.startOfDay(for: $0.day) > day }).map(\.day).min() {
            return .alsoPlanned(later)
        }
        if block.todo?.completedAt != nil, let done = others.filter({ $0.outcome == .done }).map(\.day).min() {
            return .done(done)
        }
        return nil
    }

    /// Where Tomorrow sent a moved block, from this day's last Finish. Until
    /// a first Finish's review reaches the query (this view drawing on while
    /// it slides out), the Finish is now.
    private func movedDay(of block: Block) -> Date? {
        block.movedDay(finishedAt: reviews.map(\.reviewedAt).max() ?? clock.currentDate)
    }

    // MARK: Actions

    private func perform(_ action: ReviewRow.Action, on block: Block) {
        withAnimation(ReviewStyle.choiceAnimation(reduceMotion: reduceMotion)) {
            switch action {
            case .outcome(let outcome):
                session.draft.setChoice(outcome?.choice, for: block)
            case .toggleMark:
                // Into the other section: Mark as Done or Mark as Not Done.
                session.toggleMark(block)
            case .confirm(let minutes):
                session.draft.setChoice(.done(actualMinutes: minutes), for: block)
            case .unconfirm(let minutes):
                session.draft.setChoice(nil, for: block)
                session.unconfirmedMinutes[block.id] = minutes
            }
        }
        if case .toggleMark = action { announceMove(of: block) }
    }

    /// The row has changed section, which would lose VoiceOver's focus: say
    /// where it went, and put focus back on it once it has moved, on the next
    /// run loop.
    private func announceMove(of block: Block) {
        var message = AttributedString(isShownDone(block) ? "Moved to Done" : "Moved to Not done")
        message.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(message).post()
        DispatchQueue.main.async { focusedRow = block.id }
    }

    private func finish() {
        // Try Again bypasses the disabled button, and blocks may have changed
        // since the failed save. Say so, or the alert just closes.
        guard session.draft.isComplete(for: blocks) else {
            finishProblem = .incomplete
            showsFinishProblem = true
            return
        }
        do {
            try session.finishing {
                try DayReview.finish(
                    day: day, blocks: blocks, draft: session.draft, targetDay: targetDay, now: clock.currentDate,
                    in: modelContext
                )
            }
            // The saved blocks no longer match the old draft (a ticked block
            // is now done, so its choice no longer applies), and this view
            // keeps drawing while it slides out. A draft rebuilt from them
            // gives the same summary and digest instead of a flash of
            // "1 left" and pending rows.
            session.draft = ReviewDraft(blocks: blocks)
            onFinished()
        } catch {
            // `finish` rolled back, and the draft is untouched for a retry.
            // A system error carries no task titles, so it can be public.
            Self.logger.error("Finishing a day's review failed: \(error.localizedDescription, privacy: .public)")
            finishProblem = .saveFailed
            showsFinishProblem = true
        }
    }

    // MARK: Finish

    /// "Finish Today", else "Finish Thursday" (also for yesterday).
    private var finishTitle: String {
        day == clock.today ? "Finish Today" : "Finish \(day.formatted(.dateTime.weekday(.wide)))"
    }

    /// On iOS, a quiet capsule while rows wait: iOS 26 draws a disabled
    /// system button as faint glass, which faded into the bar in light mode,
    /// so the evening's way out didn't read as a button. Not a mid-tap swap:
    /// it turns prominent when another control is tapped.
    @ViewBuilder private func finishButton(isEnabled: Bool) -> some View {
        let button = Button(finishTitle, action: finish)
        #if os(iOS)
        if isEnabled {
            button.buttonStyle(.borderedProminent)
        } else {
            button.buttonStyle(WaitingFinishButtonStyle())
        }
        #else
        button.buttonStyle(.borderedProminent)
        #endif
    }

    /// "N left" while rows wait, then the day's digest in the same place.
    private func finishBar(remaining: Int, digest: SummaryText.Digest?) -> some View {
        HStack {
            Group {
                if remaining > 0 {
                    // One line: at accessibility sizes the button wraps instead.
                    Text("\(remaining) left").fixedSize()
                } else if let digest {
                    // The full digest, else the short one, else nothing: the
                    // button never gives way.
                    ViewThatFits(in: .horizontal) {
                        Text(digest.full).lineLimit(1)
                        Text(digest.short).lineLimit(1)
                        Color.clear.frame(width: 0, height: 0)
                    }
                }
            }
            .font(ReviewStyle.digestFont)
            .foregroundStyle(.secondary)
            // Read as the button's value instead.
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            finishButton(isEnabled: remaining == 0)
                .tint(Palette.accentFill)
                #if os(iOS)
                .controlSize(.large)
                #endif
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(remaining > 0)
                // Never truncated: on iOS it wraps rather than running off a
                // narrow screen at accessibility sizes ("Finish Wednesday"); a
                // macOS button doesn't wrap, so it takes its full width instead.
                #if os(macOS)
                .fixedSize()
                #else
                .fixedSize(horizontal: false, vertical: true)
                #endif
                .layoutPriority(1)
                .accessibilityValue(remaining > 0 ? "\(remaining) left" : digest?.spoken ?? "")
        }
        .padding(Spacing.l)
        .background(.bar)
    }
}

/// One block in a review: glyph, title, time and hint, and the controls for
/// its section. Reports every change through `onAction` and holds no choice
/// itself, apart from the Custom… editor while it's open.
private struct ReviewRow: View {
    enum Outcome: CaseIterable, Hashable {
        case tomorrow, backlog, drop

        init?(_ choice: ReviewChoice?) {
            switch choice {
            case .tomorrow: self = .tomorrow
            case .backlog: self = .backlog
            case .drop: self = .drop
            case .done, nil: return nil
            }
        }

        var choice: ReviewChoice {
            switch self {
            case .tomorrow: .tomorrow
            case .backlog: .backlog
            case .drop: .drop
            }
        }

        var title: String {
            switch self {
            case .tomorrow: "Tomorrow"
            case .backlog: "Backlog"
            case .drop: "Drop"
            }
        }
    }

    enum Kind: Equatable {
        case done(minutes: Int, isConfirmed: Bool)
        /// A block still to come today gets "Later today" and the upcoming bar.
        case notDone(Outcome?, isLaterToday: Bool)
        /// Moved, Backlog, Dropped, or nil for an outcome this build doesn't know.
        case decided(outcome: Block.Outcome?, movedTo: Date?)
    }

    enum Hint: Equatable {
        case alsoPlanned(Date)
        case done(Date)
        /// Marked not done while another block keeps the task completed.
        case stillDone(Date)
        /// Tomorrow keeps the task on the day it's already planned.
        case staysPlanned(Date)
        /// Tomorrow brings the task's block from this later day.
        case movesFrom(Date)
        /// Tomorrow carries nothing: this review finishes the task.
        case wontCarry
    }

    enum Action {
        case outcome(Outcome?)
        /// Mark as Done / Mark as Not Done: to the other section.
        case toggleMark
        case confirm(Int)
        case unconfirm(Int)
    }

    struct Model {
        let block: Block
        /// The day under review, for the hint's wording.
        let day: Date
        /// The clock's today, for "today" and "tomorrow" in the hint.
        let today: Date
        let kind: Kind
        let hint: Hint?
        /// What `.tomorrow` reads: "Tomorrow", or "Today" for the morning gate.
        let carryTitle: String
    }

    let model: Model
    let onAction: (Action) -> Void

    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric private var glyphWidth = ReviewStyle.glyphWidth
    @State private var editsCustomTime = false

    private var block: Block { model.block }
    private var title: String { block.todo?.title ?? "" }
    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ReviewStyle.rowSpacing) {
            glyph
            VStack(alignment: .leading, spacing: ReviewStyle.lineSpacing) {
                HStack(alignment: .firstTextBaseline, spacing: ReviewStyle.rowSpacing) {
                    titleAndTime
                    if keepsTrailingInline { trailing }
                }
                if let hint = model.hint {
                    Text(hintText(hint, spoken: false))
                        .font(ReviewStyle.hintFont)
                        .foregroundStyle(.secondary)
                }
                if case .notDone(let outcome, _) = model.kind {
                    outcomePicker(outcome)
                } else if !keepsTrailingInline {
                    HStack { trailing }
                }
            }
        }
        .padding(.leading, barColor == nil ? 0 : ReviewStyle.barWidth + ReviewStyle.rowSpacing)
        .overlay(alignment: .leading) {
            if let barColor {
                Capsule()
                    .fill(barColor)
                    .frame(width: ReviewStyle.barWidth)
            }
        }
        .popover(isPresented: $editsCustomTime) {
            if case .done(let minutes, _) = model.kind {
                CustomTimeEditor(minutes: minutes) { editsCustomTime = false } onDone: {
                    editsCustomTime = false
                    onAction(.confirm($0))
                }
                .presentationDetents([.medium])
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityActions { accessibilityActions }
    }

    /// At accessibility sizes the done controls and the decided caption move
    /// under the title, which would otherwise be squeezed to a few letters.
    /// A not-done row has nothing trailing.
    private var keepsTrailingInline: Bool {
        if case .notDone = model.kind { return true }
        return !isLarge
    }

    private var barColor: Color? {
        if case .notDone(_, let isLaterToday) = model.kind { ReviewStyle.bar(isLaterToday: isLaterToday) } else { nil }
    }

    // MARK: Content

    /// Done and not-done rows: the checkbox, which moves the row to the other
    /// section, as a tick does on Today. Decided rows: their outcome's glyph.
    @ViewBuilder private var glyph: some View {
        switch model.kind {
        case .done, .notDone:
            Button {
                onAction(.toggleMark)
            } label: {
                Image(systemName: isDone ? ReviewStyle.doneGlyph : ReviewStyle.notDoneGlyph)
                    .font(TypeScale.checkbox)
                    // A Color, not the hierarchical style, which a button tints.
                    .foregroundStyle(isDone ? Color.secondary : Palette.accent)
                    .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
                    .frame(width: glyphWidth)
                    // A 44 pt target without making the row taller.
                    .padding(.vertical, ReviewStyle.checkboxSlop)
                    .padding(.horizontal, ReviewStyle.checkboxSlop / 2)
                    .contentShape(Rectangle())
                    .padding(.vertical, -ReviewStyle.checkboxSlop)
                    .padding(.horizontal, -ReviewStyle.checkboxSlop / 2)
            }
            .buttonStyle(.borderless)
            .accessibilityHidden(true)
        case .decided(let outcome, _):
            Image(systemName: decidedGlyph(outcome))
                .foregroundStyle(.secondary)
                .frame(width: glyphWidth)
                .accessibilityHidden(true)
        }
    }

    /// Decided rows show their outcome where the time would be: the time no
    /// longer matters once the task lives elsewhere.
    @ViewBuilder private var titleAndTime: some View {
        let titleText = Text(title)
            .lineLimit(2)
            .foregroundStyle(isDecided ? .secondary : .primary)
        let timeText = Text(time)
            .font(ReviewStyle.timeFont)
            .foregroundStyle(.secondary)
        if isDecided {
            titleText.frame(maxWidth: .infinity, alignment: .leading)
        } else if isLarge || isDone {
            // A done row's time and controls would leave the title a few
            // letters, so its time goes under the title.
            VStack(alignment: .leading, spacing: ReviewStyle.lineSpacing) {
                titleText
                timeText
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            titleText.frame(maxWidth: .infinity, alignment: .leading)
            timeText.fixedSize()
        }
    }

    @ViewBuilder private var trailing: some View {
        switch model.kind {
        case .done(let minutes, let isConfirmed):
            confirmButton(minutes: minutes, isConfirmed: isConfirmed)
            adjustMenu(minutes: minutes)
        case .notDone:
            EmptyView()
        case .decided(let outcome, let movedTo):
            Text(decidedText(outcome, movedTo: movedTo))
                .font(ReviewStyle.hintFont)
                .foregroundStyle(.secondary)
                .fixedSize()
        }
    }

    /// The actual time: tinted until confirmed, then filled with a tick.
    /// Tapping toggles.
    private func confirmButton(minutes: Int, isConfirmed: Bool) -> some View {
        Button {
            onAction(isConfirmed ? .unconfirm(minutes) : .confirm(minutes))
        } label: {
            HStack(spacing: ReviewStyle.timeButtonIconSpacing) {
                if isConfirmed { Image(systemName: "checkmark") }
                Text(Estimate.short(minutes: minutes))
            }
        }
        .buttonStyle(ActualTimeButtonStyle(isConfirmed: isConfirmed))
        .fixedSize()
    }

    /// −15m … +2h and Custom…, each confirming, then Mark as Not Done for a
    /// block ticked by mistake. In this menu rather than a ⋯ of its own, so a
    /// done row keeps two controls and its title some room.
    private func adjustMenu(minutes: Int) -> some View {
        Menu {
            ForEach(ReviewStyle.adjustments, id: \.self) { delta in
                Button(deltaTitle(delta)) { onAction(.confirm(ReviewChoice.adjusted(minutes, by: delta))) }
            }
            Button("Custom…") { editsCustomTime = true }
            Divider()
            Button("Mark as Not Done", systemImage: ReviewStyle.notDoneGlyph) { onAction(.toggleMark) }
        } label: {
            menuLabel("plusminus.circle", accessibilityLabel: "Adjust")
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func menuLabel(_ systemImage: String, accessibilityLabel: String) -> some View {
        Image(systemName: systemImage)
            .font(ReviewStyle.menuFont)
            .frame(width: ReviewStyle.menuSize, height: ReviewStyle.menuSize)
            .contentShape(Rectangle())
            .accessibilityLabel(accessibilityLabel)
    }

    /// Three chips, like the estimate chips: nothing selected until tapped,
    /// the choice filled, and a second tap on it clears it again. At
    /// accessibility sizes they stack.
    @ViewBuilder
    private func outcomePicker(_ outcome: Outcome?) -> some View {
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: ReviewStyle.outcomeSpacing))
        layout {
            ForEach(Outcome.allCases, id: \.self) { candidate in
                let isSelected = candidate == outcome
                Button(outcomeTitle(candidate)) { onAction(.outcome(isSelected ? nil : candidate)) }
                    .buttonStyle(EstimateChipStyle(isSelected: isSelected))
                    .fixedSize()
            }
        }
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: outcome)
        #endif
    }

    // MARK: Text

    /// The carry-over outcome is named by the day it carries to.
    private func outcomeTitle(_ outcome: Outcome) -> String {
        outcome == .tomorrow ? model.carryTitle : outcome.title
    }

    private var isDecided: Bool {
        if case .decided = model.kind { true } else { false }
    }

    private var isDone: Bool {
        if case .done = model.kind { true } else { false }
    }

    private var startLabel: String { TimelineHours.label(forMinute: block.startMinute ?? 0, locale: locale) }
    private var endLabel: String { TimelineHours.label(forMinute: block.endMinute ?? 0, locale: locale) }

    private var time: String {
        if case .notDone(_, true) = model.kind { return "Later today" }
        return block.isAnytime ? "Anytime" : "\(startLabel) – \(endLabel)"
    }

    private var spokenTime: String {
        let range = block.isAnytime ? "anytime" : "\(startLabel) to \(endLabel)"
        if case .notDone(_, true) = model.kind { return "later today, \(range)" }
        return range
    }

    private func deltaTitle(_ delta: Int) -> String {
        "\(delta < 0 ? "−" : "+")\(Estimate.short(minutes: abs(delta)))"
    }

    private func spokenDelta(_ delta: Int) -> String {
        "\(delta < 0 ? "Subtract" : "Add") \(Estimate.spoken(minutes: abs(delta)))"
    }

    private func decidedGlyph(_ outcome: Block.Outcome?) -> String {
        switch outcome {
        case .moved: ReviewStyle.movedGlyph
        case .backlog: ReviewStyle.backlogGlyph
        case .dropped: ReviewStyle.droppedGlyph
        case .done, nil: ReviewStyle.unknownGlyph
        }
    }

    private func decidedText(_ outcome: Block.Outcome?, movedTo: Date?) -> String {
        switch outcome {
        case .moved: movedTo.map { "Moved to \($0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))" }
            ?? "Moved"
        // Another block keeps the task completed, so it's in no list.
        case .backlog: block.todo?.completedAt == nil ? "In Backlog" : "Not done"
        case .dropped: "Dropped"
        case .done, nil: "Decided"
        }
    }

    private func hintText(_ hint: Hint, spoken: Bool) -> String {
        switch hint {
        case .alsoPlanned(let date): "Also planned \(dayText(date, spoken: spoken))"
        case .done(let date): "Done \(dayText(date, spoken: spoken))"
        case .stillDone(let date): "Still done \(relativeDayText(date, spoken: spoken))"
        case .staysPlanned(let date): "Stays planned \(relativeDayText(date, spoken: spoken))"
        case .movesFrom(let date): "Moves from \(relativeDayText(date, spoken: spoken))"
        case .wontCarry: "Won't carry: done in this review"
        }
    }

    /// The weekday when the date is within a week of the reviewed day, else
    /// the weekday and date.
    private func dayText(_ date: Date, spoken: Bool) -> String {
        let weekday = Date.FormatStyle.dateTime.weekday(spoken ? .wide : .abbreviated)
        let days = Calendar.current.dateComponents([.day], from: model.day, to: date).day ?? 0
        let format = abs(days) < 7 ? weekday : weekday.day().month(spoken ? .wide : .abbreviated)
        return date.formatted(format)
    }

    /// "today" or "tomorrow" by the clock, else as `dayText`.
    private func relativeDayText(_ date: Date, spoken: Bool) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: model.today) { return "today" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: model.today),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "tomorrow"
        }
        return dayText(date, spoken: spoken)
    }

    // MARK: VoiceOver

    /// "Call the bank, 11:00 to 11:30, not decided, also planned Sunday".
    private var accessibilityLabel: String {
        let state = switch model.kind {
        case .done(let minutes, let isConfirmed):
            "done \(Estimate.spoken(minutes: minutes))\(isConfirmed ? "" : ", not confirmed")"
        case .notDone(let outcome, _):
            outcome.map(outcomeTitle) ?? "not decided"
        case .decided(let outcome, let movedTo):
            decidedText(outcome, movedTo: movedTo)
        }
        let hint = model.hint.map { ", \(hintText($0, spoken: true).lowercased())" } ?? ""
        return "\(title), \(spokenTime), \(state)\(hint)"
    }

    /// Every control again, since the row is one element.
    @ViewBuilder private var accessibilityActions: some View {
        switch model.kind {
        case .done(let minutes, let isConfirmed):
            if isConfirmed {
                Button("Unconfirm") { onAction(.unconfirm(minutes)) }
            } else {
                Button("Confirm") { onAction(.confirm(minutes)) }
            }
            ForEach(ReviewStyle.adjustments, id: \.self) { delta in
                Button(spokenDelta(delta)) { onAction(.confirm(ReviewChoice.adjusted(minutes, by: delta))) }
            }
            Button("Custom time") { editsCustomTime = true }
            Button("Mark as Not Done") { onAction(.toggleMark) }
        case .notDone:
            ForEach(Outcome.allCases, id: \.self) { outcome in
                Button(outcomeTitle(outcome)) { onAction(.outcome(outcome)) }
            }
            Button("Mark as Done") { onAction(.toggleMark) }
        case .decided:
            EmptyView()
        }
    }
}

/// Custom…: a Stepper in 5-minute steps from the current time. Cancel keeps
/// the previous value; Done confirms the new one.
private struct CustomTimeEditor: View {
    @State var minutes: Int
    let onCancel: () -> Void
    let onDone: (Int) -> Void

    @ScaledMetric(relativeTo: .title2) private var valueWidth = ReviewStyle.customValueWidth

    var body: some View {
        VStack(spacing: ReviewStyle.customPadding) {
            Text("Actual time")
                .font(TypeScale.heading)
            Stepper(value: $minutes, in: ReviewChoice.actualMinutesRange, step: ReviewStyle.customStep) {
                Text(Estimate.short(minutes: minutes))
                    .font(ReviewStyle.customValueFont)
                    .frame(minWidth: valueWidth, alignment: .leading)
                    .contentTransition(.numericText())
            }
            .accessibilityLabel("Actual time")
            .accessibilityValue(Estimate.spoken(minutes: minutes))
            HStack {
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Done") { onDone(minutes) }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.accentFill)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(ReviewStyle.customPadding)
        .frame(minWidth: ReviewStyle.customMinWidth)
    }
}

// MARK: - Previews

#if DEBUG
/// One day's review over an in-memory store on Friday 30 October 2026 at
/// 20:00, carrying to tomorrow, with Mark as Not Done applied to the session
/// as a tap on the row would.
private struct ReviewPreview: View {
    struct Sample {
        var title: String
        var start: Int?
        var minutes = 30
        var isDone = false
        var actualMinutes: Int?
        /// Ticked by mistake: marked not done in the session.
        var isMarkedNotDone = false
        var choice: ReviewChoice?
        /// Another block of the task, done this many days before the
        /// reviewed day, so the task stays completed ("Still done").
        var alsoDoneDaysEarlier: Int?
    }

    let container: ModelContainer
    let clock: DayClock
    let day: Date
    let target: Date
    let session: ReviewSession

    init(daysAgo: Int, _ samples: [Sample]) {
        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 30, hour: 20))!
        container = try! ModelContainer(
            for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        day = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -daysAgo, to: now)!)
        target = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        var made: [(Block, Sample)] = []
        for sample in samples {
            let todo = Todo(title: sample.title, estimateMinutes: sample.minutes)
            context.insert(todo)
            if let earlier = sample.alsoDoneDaysEarlier {
                let other = Block(
                    todo: todo, day: calendar.date(byAdding: .day, value: -earlier, to: day)!,
                    startMinute: sample.start, plannedMinutes: sample.minutes
                )
                context.insert(other)
                other.markDone(at: other.day)
            }
            let block = Block(todo: todo, day: day, startMinute: sample.start, plannedMinutes: sample.minutes)
            context.insert(block)
            if sample.isDone { block.markDone(at: day) }
            block.actualMinutes = sample.actualMinutes
            made.append((block, sample))
        }
        let blocks = Block.review(on: day, from: made.map(\.0))
        session = ReviewSession(blocks: blocks)
        for (block, sample) in made {
            if sample.isMarkedNotDone { session.toggleMark(block) }
            if let choice = sample.choice { session.draft.setChoice(choice, for: block) }
        }
        clock = DayClock(now: { now })
    }

    var body: some View {
        NavigationStack {
            Host(day: day, target: target, session: session)
                .navigationTitle(day.formatted(.dateTime.weekday(.wide)))
        }
        .environment(clock)
        .modelContainer(container)
    }

    /// Reads the day's blocks live, as `PlanView` passes them.
    private struct Host: View {
        let day: Date
        let target: Date
        let session: ReviewSession
        @Query private var all: [Block]

        var body: some View {
            ReviewView(
                day: day, blocks: Block.review(on: day, from: all), targetDay: target,
                priorAccuracy: EstimateAccuracy.Sample(), session: session, onFinished: {}
            )
        }
    }

    /// Yesterday: a block ticked by mistake, marked not done with Backlog
    /// chosen; one marked with its task still done on an earlier day; a
    /// confirmed and an unconfirmed done row; a missed block.
    static let tickedByMistake: [Sample] = [
        Sample(title: "Morning run", start: 7 * 60, minutes: 45, isDone: true, actualMinutes: 50),
        Sample(title: "Call the bank", start: 11 * 60, isDone: true, isMarkedNotDone: true, choice: .backlog),
        Sample(title: "Write weekly review", start: 14 * 60, minutes: 60, isDone: true),
        Sample(title: "Fix the bike light", start: 16 * 60, isDone: true, isMarkedNotDone: true, alsoDoneDaysEarlier: 2),
        Sample(title: "Renew passport", start: 18 * 60),
    ]

    /// A long title next to a done row's controls and a marked row's picker.
    static let longTitles: [Sample] = [
        Sample(
            title: "Sort out the insurance paperwork for the flat before the deadline", start: 13 * 60 + 30,
            minutes: 90, isDone: true
        ),
        Sample(
            title: "Reply to the landlord about the heating and the broken window latch", start: 15 * 60,
            isDone: true, isMarkedNotDone: true, choice: .tomorrow
        ),
    ]

    /// Every done row marked: the Done section is gone.
    static let allMarked: [Sample] = [
        Sample(title: "Morning run", start: 7 * 60, minutes: 45, isDone: true, isMarkedNotDone: true),
        Sample(title: "Call the bank", start: 11 * 60, isDone: true, isMarkedNotDone: true),
        Sample(title: "Water the plants", isDone: true, isMarkedNotDone: true),
    ]
}

#Preview("Yesterday, ticked by mistake") {
    ReviewPreview(daysAgo: 1, ReviewPreview.tickedByMistake)
}

#Preview("Yesterday, ticked by mistake, accessibility3") {
    ReviewPreview(daysAgo: 1, ReviewPreview.tickedByMistake)
        .dynamicTypeSize(.accessibility3)
}

/// 12-hour times are the widest time range.
#Preview("Long titles, 12-hour times") {
    ReviewPreview(daysAgo: 1, ReviewPreview.longTitles)
        .environment(\.locale, Locale(identifier: "en_US"))
}

#Preview("Every done row marked") {
    ReviewPreview(daysAgo: 1, ReviewPreview.allMarked)
}
#endif

#if os(iOS)
/// Finish while rows still wait: secondary text on a grey capsule, the size of
/// a large prominent button, so it reads as the way out that isn't open yet.
private struct WaitingFinishButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ReviewStyle.finishWaitingFont)
            .foregroundStyle(.secondary)
            .padding(.horizontal, ReviewStyle.finishWaitingHorizontalPadding)
            .padding(.vertical, ReviewStyle.finishWaitingVerticalPadding)
            .background(Capsule().fill(Palette.waitingFill))
    }
}
#endif
