import SwiftData
import SwiftUI

/// Page 2 of the evening session: the unreviewed days' todos in one list,
/// oldest day first, each day under its own heading with how it went ("5 of
/// 7 done"). A row is ticked (a forgotten tick), sent to Tomorrow (back to
/// the backlog, listed first when planning) or to the Backlog; Drop is in its
/// menu. Lightweight (timeline-redesign D2): no actual times to enter. A row
/// that isn't done can be marked Worked on It from the same menu, which keeps
/// its planned length as effort. A leftover row (an open block of a completed
/// task) reads "· Task done" and offers Tomorrow and Drop, where Drop ends
/// only that session. When several days wait, a past day with several rows to
/// decide ends with All to Backlog (#127), which chooses Backlog on those. The
/// choices live in `PlanView` until Next or Skip applies them.
struct EveningReviewPage: View {
    /// The unreviewed days, oldest first.
    let days: [CalendarDay]
    let choices: EveningChoices
    let words: EveningWords
    /// The rows left to decide across the days, from the same rows the list
    /// shows, for Next. A done block with a confirmed time can be missing
    /// from Plan's own fetch (`Block.reviewCandidates`) and still be a row.
    var onLeftChange: (Int) -> Void = { _ in }

    var body: some View {
        if let first = days.first, let last = days.last {
            BlockQuery(Block.onDays(from: first, through: last)) { blocks in
                list(blocks)
            }
        }
    }

    private func list(_ blocks: [Block]) -> some View {
        let left = days.reduce(0) { total, day in
            total + choices.review(for: day).tally(for: Block.review(on: day, from: blocks)).left
        }
        return List {
            ForEach(days, id: \.self) { day in
                let rows = Block.review(on: day, from: blocks)
                let review = choices.review(for: day)
                let tally = review.tally(for: rows)
                Section {
                    ForEach(rows) { block in
                        QuickReviewRow(
                            block: block, choice: review.choice(for: block), isWorked: review.isWorked(block),
                            showsLeftover: review.showsLeftoverMarker(for: block), carryTitle: words.carryTitle,
                            onToggle: { choices.update(day, for: block) { $0.toggleDone(block) } },
                            onChoose: { choice in choices.update(day, for: block) { $0.setChoice(choice, for: block) } },
                            onToggleWorked: { choices.update(day, for: block) { $0.toggleWorked(block) } }
                        )
                    }
                } header: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(header(for: day))
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: Spacing.s)
                        Text(tallyText(tally))
                            .font(ReviewStyle.digestFont)
                            .textCase(nil)
                    }
                } footer: {
                    if review.offersAllToBacklog(on: day, reviewing: days, today: words.today, blocks: rows) {
                        allToBacklog(day, rows: rows, undecided: review.undecidedForBacklog(in: rows).count)
                    }
                }
            }
        }
        .onChange(of: left, initial: true) { _, left in onLeftChange(left) }
    }

    /// Under the day's rows, so they've gone by before it's reached, and quiet
    /// beside Next. Disabled, not gone, with nothing left to send.
    private func allToBacklog(_ day: CalendarDay, rows: [Block], undecided: Int) -> some View {
        Button("All to Backlog") {
            choices.sendAllToBacklog(day, blocks: rows)
            AccessibilityNotification.Announcement("Backlog chosen for \(undecided) \(undecided == 1 ? "task" : "tasks")").post()
        }
        .font(ReviewStyle.allToBacklogFont)
        .buttonStyle(.borderless)
        #if os(iOS)
        // Its own 44 pt, not an outset over the last row's chips.
        .frame(minHeight: ReviewStyle.allToBacklogHeight)
        #endif
        .disabled(undecided == 0)
        .accessibilityLabel("All to Backlog, \(header(for: day))")
        .accessibilityHint("Chooses Backlog for every task of this day without a choice")
    }

    /// "Today · 21 November", "Yesterday · 20 November", "Tuesday · 17 November".
    private func header(for day: CalendarDay) -> String {
        "\(words.name(of: day).capitalizedFirstLetter) · \(day.formatted(.dateTime.day().month(.wide)))"
    }

    /// "5 of 7 done", with "· 2 left" while rows wait.
    private func tallyText(_ tally: QuickReview.Tally) -> String {
        let done = "\(tally.done) of \(tally.total) done"
        return tally.left == 0 ? done : "\(done) · \(tally.left) left"
    }
}

/// One todo in the evening review: the circle ticks it, and the chips send
/// it to Tomorrow or the Backlog; Drop is in the ⋯ menu and shows as a third
/// chip once chosen. A second tap on a chosen chip clears it. Worked on It,
/// above Drop in the menu, adds "· Worked on it" to the time while Finish
/// would keep it. Rows an earlier review closed (moved, sent to the backlog,
/// dropped) show what happened, with any effort kept, and take no choice.
///
/// A leftover row (DESIGN.md "Leftover rows") adds "· Task done" after the
/// time until it's ticked here. Its chips are Tomorrow · Drop, with no
/// Backlog, so its ⋯ menu holds only Worked on It; while that isn't offered
/// (Drop chosen) a hidden copy of the menu keeps the row from shifting. Its
/// Drop ends only the session, and the closed row reads "Dropped · Task
/// done".
private struct QuickReviewRow: View {
    let block: Block
    let choice: QuickReview.Choice?
    /// Marked Worked on It, held while the block is unchanged; it only
    /// applies at Finish to a row that isn't done.
    let isWorked: Bool
    /// An open leftover not ticked here (`QuickReview.showsLeftoverMarker`):
    /// "· Task done", and Drop in place of Backlog.
    let showsLeftover: Bool
    /// "Tomorrow", or "Today" in the morning after a missed evening.
    let carryTitle: String
    let onToggle: () -> Void
    let onChoose: (QuickReview.Choice?) -> Void
    let onToggleWorked: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric private var glyphWidth = ReviewStyle.glyphWidth

    private var title: String { block.todo?.title ?? "" }
    private var isDone: Bool { choice == .done }
    private var isLocked: Bool { block.isReviewLocked }
    /// Finish would keep the mark: shown only then (D8), so a tick hides it
    /// and an untick shows it again.
    private var showsWorked: Bool { isWorked && !isLocked && !isDone }
    /// A closed row whose effort an earlier review kept. Dropped rows never
    /// carry any.
    private var keptEffort: Bool {
        (block.outcome == .moved || block.outcome == .backlog) && block.actualMinutes != nil
    }
    /// Whether the row offers Worked on It: open to a choice, and not
    /// dropped, since Drop erases the mark.
    private var offersWorked: Bool { !isLocked && !isDone && choice != .drop }
    /// What a tap changes: the choice, Worked on It, or both at once (Drop
    /// erases the mark). One value, so one tap animates and buzzes once.
    private struct Selection: Equatable {
        let choice: QuickReview.Choice?
        let isWorked: Bool
    }
    private var selection: Selection { Selection(choice: choice, isWorked: isWorked) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ReviewStyle.rowSpacing) {
            glyph
            VStack(alignment: .leading, spacing: ReviewStyle.lineSpacing) {
                Text(title)
                    .lineLimit(2)
                    .foregroundStyle(isDone || isLocked ? .secondary : .primary)
                Text(isLocked ? lockedLine : timeLine)
                    .font(ReviewStyle.timeFont)
                    .foregroundStyle(.secondary)
                if !isLocked, !isDone { chips }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isLocked, !isDone { menu }
        }
        .animation(ReviewStyle.choiceAnimation(reduceMotion: reduceMotion), value: selection)
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: selection)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityActions {
            if !isLocked {
                Button(isDone ? "Mark as Not Done" : "Mark as Done", action: onToggle)
                if !isDone {
                    Button(carryTitle) { onChoose(choice == .tomorrow ? nil : .tomorrow) }
                    if !showsLeftover {
                        Button("Backlog") { onChoose(choice == .backlog ? nil : .backlog) }
                    }
                    if offersWorked {
                        Button(isWorked ? "Remove Worked on It" : "Worked on It", action: onToggleWorked)
                    }
                    Button(choice == .drop ? "Don't Drop" : "Drop") { onChoose(choice == .drop ? nil : .drop) }
                }
            }
        }
    }

    @ViewBuilder private var glyph: some View {
        if isLocked {
            Image(systemName: lockedGlyph)
                .foregroundStyle(.secondary)
                .frame(width: glyphWidth)
                .accessibilityHidden(true)
        } else {
            Button(action: onToggle) {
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
        }
    }

    /// Tomorrow · Backlog, plus Drop once it's chosen, or Tomorrow · Drop on
    /// a leftover; stacked when they don't fit on one line (a long carry
    /// title, Drop, accessibility sizes).
    private var chips: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: ReviewStyle.outcomeSpacing) { chipButtons }
            VStack(alignment: .leading, spacing: 0) { chipButtons }
        }
    }

    @ViewBuilder private var chipButtons: some View {
        let outcomes = QuickReview.outcomes(leftover: showsLeftover)
        ForEach(outcomes, id: \.self) { chip($0) }
        if choice == .drop, !outcomes.contains(.drop) { chip(.drop) }
    }

    private func chip(_ candidate: QuickReview.Choice) -> some View {
        let title = switch candidate {
        case .tomorrow: carryTitle
        case .backlog: "Backlog"
        case .drop: "Drop"
        case .done: "Done"
        }
        return chip(title, candidate)
    }

    private func chip(_ title: String, _ candidate: QuickReview.Choice) -> some View {
        let isSelected = choice == candidate
        return Button(title) { onChoose(isSelected ? nil : candidate) }
            .buttonStyle(EstimateChipStyle(isSelected: isSelected))
            .fixedSize()
    }

    /// Worked on It and Drop. On a leftover, Drop is a chip and red is kept
    /// for what destroys something, so the menu holds Worked on It alone;
    /// with nothing to offer, a hidden, disabled copy holds its place.
    @ViewBuilder private var menu: some View {
        if showsLeftover, !offersWorked {
            styledMenu { EmptyView() }
                .hidden()
                .disabled(true)
        } else {
            styledMenu {
                if offersWorked {
                    Toggle("Worked on It", systemImage: "clock", isOn: Binding(get: { isWorked }, set: { _ in onToggleWorked() }))
                }
                if !showsLeftover {
                    Button(
                        choice == .drop ? "Don't Drop" : "Drop", systemImage: "xmark.circle",
                        role: choice == .drop ? nil : .destructive
                    ) {
                        onChoose(choice == .drop ? nil : .drop)
                    }
                }
            }
        }
    }

    private func styledMenu(@ViewBuilder _ items: () -> some View) -> some View {
        let items = items()
        return Menu {
            items
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(ReviewStyle.menuFont)
                .frame(width: ReviewStyle.menuSize, height: ReviewStyle.menuSize)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityHidden(true)
    }

    // MARK: Text

    /// "9:00 – 9:30" or "Anytime".
    private var time: String {
        guard let start = block.startMinute, let end = block.endMinute else { return "Anytime" }
        return "\(TimelineHours.label(forMinute: start)) – \(TimelineHours.label(forMinute: end))"
    }

    /// The time, then "· Task done" on a leftover and "· Worked on it" while
    /// Finish would keep the mark. No line limit: at large sizes it wraps,
    /// and neither suffix is cut.
    private var timeLine: String {
        BlockText.reviewTimeLine(time, leftover: showsLeftover, worked: showsWorked)
    }

    /// "Moved", "Moved · Worked on it" when an earlier review kept effort, or
    /// "Dropped · Task done" for a leftover's session drop.
    private var lockedLine: String {
        BlockText.reviewLockedLine(lockedText, leftover: block.isDroppedLeftover, worked: keptEffort)
    }

    private var lockedGlyph: String {
        switch block.outcome {
        case .moved: ReviewStyle.movedGlyph
        case .backlog: ReviewStyle.backlogGlyph
        case .dropped: ReviewStyle.droppedGlyph
        case .done, nil: ReviewStyle.unknownGlyph
        }
    }

    private var lockedText: String {
        switch block.outcome {
        case .moved: "Moved"
        case .backlog: "Back in the backlog"
        case .dropped: "Dropped"
        case .done, nil: "Reviewed"
        }
    }

    private var accessibilityLabel: String {
        let state: String = if isLocked {
            lockedText
        } else {
            switch choice {
            case .done: "Done"
            case .tomorrow: carryTitle
            case .backlog: "Backlog"
            case .drop: "Drop"
            case nil: "Not done"
            }
        }
        return BlockText.reviewAccessibilityLabel(
            title: title, time: isLocked ? nil : time, state: state,
            leftover: isLocked ? block.isDroppedLeftover : showsLeftover,
            worked: showsWorked || (isLocked && keptEffort)
        )
    }
}

private extension String {
    var capitalizedFirstLetter: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: - Previews

#if DEBUG
/// A catch-up in the evening: two missed days, then tonight. Or the morning
/// after two missed evenings (`isMorning`), its first day short enough to show
/// All to Backlog at accessibility sizes.
private struct CatchUpPreview: View {
    /// All to Backlog already chosen on the oldest day.
    private let clearsOldest: Bool
    private let isMorning: Bool

    @State private var choices = EveningChoices()
    private let container: ModelContainer
    private let days: [CalendarDay]

    init(clearsOldest: Bool = false, isMorning: Bool = false) {
        self.clearsOldest = clearsOldest
        self.isMorning = isMorning
        container = try! AppSchema.inMemoryContainer()
        let today = CalendarDay.today()
        days = [today.adding(days: -2), today.previous, today]
        let context = container.mainContext
        func plan(_ title: String, on day: CalendarDay, start: Int?, done: Bool = false) -> Todo {
            let todo = Todo(title: title, estimateMinutes: 30)
            context.insert(todo)
            let block = Block(todo: todo, day: day, startMinute: start, plannedMinutes: 30)
            context.insert(block)
            if done { block.markDone(at: .now) }
            return todo
        }
        let run = isMorning ? nil : plan("Morning run", on: days[0], start: 7 * 60, done: true)
        _ = plan("Write the report", on: days[0], start: 9 * 60)
        _ = plan("Answer email", on: days[0], start: 11 * 60)
        if !isMorning { _ = plan("Buy stamps", on: days[0], start: nil) }
        _ = plan("Call the bank", on: days[1], start: 10 * 60)
        _ = plan("Draft the proposal", on: days[1], start: 14 * 60)
        // A leftover: All to Backlog leaves it to be decided.
        if let run { context.insert(Block(todo: run, day: days[1], startMinute: 18 * 60, plannedMinutes: 30)) }
        _ = plan("Groceries", on: days[2], start: 17 * 60)
        _ = plan("Read before bed", on: days[2], start: 22 * 60)
        try! context.save()
    }

    var body: some View {
        let today = days[2]
        let shown = isMorning ? Array(days.dropLast()) : days
        let words = EveningWords(reviewDays: shown, planDay: isMorning ? today : today.next, today: today)
        NavigationStack {
            EveningReviewPage(days: shown, choices: choices, words: words)
                .navigationTitle(words.reviewTitle)
        }
        .modelContainer(container)
        .onAppear {
            guard clearsOldest else { return }
            let blocks = (try? container.mainContext.fetch(FetchDescriptor(predicate: Block.onDay(days[0])))) ?? []
            choices.sendAllToBacklog(days[0], blocks: Block.review(on: days[0], from: blocks))
        }
    }
}

#Preview("Catch-up") {
    CatchUpPreview()
}

#Preview("Catch-up, dark") {
    CatchUpPreview()
        .preferredColorScheme(.dark)
}

#Preview("Catch-up in the morning, accessibility2") {
    CatchUpPreview(isMorning: true)
        .dynamicTypeSize(.accessibility2)
}

#Preview("Catch-up, oldest day to the backlog") {
    CatchUpPreview(clearsOldest: true)
}
#endif
