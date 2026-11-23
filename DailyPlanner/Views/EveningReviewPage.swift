import SwiftData
import SwiftUI

/// Page 2 of the evening session: the unreviewed days' todos in one list,
/// oldest day first, each day under its own heading with how it went ("5 of
/// 7 done"). A row is ticked (a forgotten tick), sent to Tomorrow (back to
/// the backlog, listed first when planning) or to the Backlog; Drop is in its
/// menu. Lightweight (timeline-redesign D2): no actual times. The choices
/// live in `PlanView` until Next or Skip applies them.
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
                            block: block, choice: review.choice(for: block), carryTitle: words.carryTitle,
                            onToggle: { choices.update(day, for: block) { $0.toggleDone(block) } },
                            onChoose: { choice in choices.update(day, for: block) { $0.setChoice(choice, for: block) } }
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
                }
            }
        }
        .onChange(of: left, initial: true) { _, left in onLeftChange(left) }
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
/// chip once chosen. A second tap on a chosen chip clears it. Rows an earlier
/// review closed (moved, sent to the backlog, dropped) show what happened and
/// take no choice.
private struct QuickReviewRow: View {
    let block: Block
    let choice: QuickReview.Choice?
    /// "Tomorrow", or "Today" in the morning after a missed evening.
    let carryTitle: String
    let onToggle: () -> Void
    let onChoose: (QuickReview.Choice?) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric private var glyphWidth = ReviewStyle.glyphWidth

    private var title: String { block.todo?.title ?? "" }
    private var isDone: Bool { choice == .done }
    private var isLocked: Bool { block.isReviewLocked }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ReviewStyle.rowSpacing) {
            glyph
            VStack(alignment: .leading, spacing: ReviewStyle.lineSpacing) {
                Text(title)
                    .lineLimit(2)
                    .foregroundStyle(isDone || isLocked ? .secondary : .primary)
                Text(isLocked ? lockedText : time)
                    .font(ReviewStyle.timeFont)
                    .foregroundStyle(.secondary)
                if !isLocked, !isDone { chips }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isLocked, !isDone { menu }
        }
        .animation(ReviewStyle.choiceAnimation(reduceMotion: reduceMotion), value: choice)
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: choice)
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityActions {
            if !isLocked {
                Button(isDone ? "Mark as Not Done" : "Mark as Done", action: onToggle)
                if !isDone {
                    Button(carryTitle) { onChoose(choice == .tomorrow ? nil : .tomorrow) }
                    Button("Backlog") { onChoose(choice == .backlog ? nil : .backlog) }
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

    /// Tomorrow · Backlog, plus Drop once it's chosen; stacked when they
    /// don't fit on one line (a long carry title, Drop, accessibility sizes).
    private var chips: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: ReviewStyle.outcomeSpacing) { chipButtons }
            VStack(alignment: .leading, spacing: 0) { chipButtons }
        }
    }

    @ViewBuilder private var chipButtons: some View {
        chip(carryTitle, .tomorrow)
        chip("Backlog", .backlog)
        if choice == .drop { chip("Drop", .drop) }
    }

    private func chip(_ title: String, _ candidate: QuickReview.Choice) -> some View {
        let isSelected = choice == candidate
        return Button(title) { onChoose(isSelected ? nil : candidate) }
            .buttonStyle(EstimateChipStyle(isSelected: isSelected))
            .fixedSize()
    }

    private var menu: some View {
        Menu {
            Button(choice == .drop ? "Don't Drop" : "Drop", systemImage: "xmark.circle", role: choice == .drop ? nil : .destructive) {
                onChoose(choice == .drop ? nil : .drop)
            }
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
        return "\(title), \(isLocked ? "" : time + ", ")\(state)"
    }
}

private extension String {
    var capitalizedFirstLetter: String { prefix(1).uppercased() + dropFirst() }
}
