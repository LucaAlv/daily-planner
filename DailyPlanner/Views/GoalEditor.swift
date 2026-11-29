import os
import SwiftData
import SwiftUI

/// The New Goal sheet: a title, how far it looks (week, month or project),
/// which week or month it's for, and the goal it's part of.
struct GoalEditor: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Goals")

    /// Set when the sheet opens from a goal's own detail: the new goal goes
    /// under it, and only shorter horizons are offered.
    var under: Goal?
    /// Set by the weekly session: the horizon isn't asked, and For offers
    /// these periods, the page's own first (the week page's one week, or the
    /// month page's month and the next two).
    var fixed: (choices: [Range<CalendarDay>], horizon: Horizon)?
    /// Called with the goal once it's saved, before the sheet closes.
    var onAdd: ((Goal) -> Void)?

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var goals: [Goal]
    @AppStorage(PlanningDay.key) private var planningWeekday = PlanningDay.default.weekday

    @State private var title = ""
    @State private var horizon = Horizon.week
    /// The period picked under For; nil for the first one offered.
    @State private var selection: Range<CalendarDay>?
    @State private var parentID: UUID?
    @State private var failed = false
    @FocusState private var titleFocused: Bool

    /// The Goals tab, or a goal's detail with `under`: For counts from today.
    init(under: Goal? = nil) {
        self.under = under
        _parentID = State(initialValue: under?.id)
        // A project's first sub-goal is more often the week's than the month's.
        _horizon = State(initialValue: .week)
    }

    /// The weekly session's pages: a goal of `horizon` for one of `periods`,
    /// the first chosen unless `selected` says otherwise (for previews).
    init(
        periods: [Range<CalendarDay>], horizon fixedHorizon: Horizon, selected: Range<CalendarDay>? = nil,
        onAdd: ((Goal) -> Void)? = nil
    ) {
        precondition(!periods.isEmpty, "The weekly session's New Goal needs a period to offer")
        fixed = (periods, fixedHorizon)
        self.onAdd = onAdd
        _horizon = State(initialValue: fixedHorizon)
        _selection = State(initialValue: selected)
    }

    private var planningDay: PlanningDay { PlanningDay(weekday: planningWeekday) }
    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Under a goal, only the horizons it outranks.
    private var horizons: [Horizon] {
        if let fixed { return [fixed.horizon] }
        guard let under else { return Horizon.allCases }
        return Horizon.allCases.filter { under.horizon.outranks($0) }
    }

    /// What For offers: the session page's periods, or this and the next week,
    /// or this month and the next two. None for a project.
    private var choices: [Range<CalendarDay>] {
        fixed?.choices ?? GoalPeriod.choices(for: horizon, today: clock.today, planningDay: planningDay)
    }

    /// The period the goal is saved for: the pick while it's still offered,
    /// otherwise the first choice.
    private var chosen: Range<CalendarDay>? {
        if let selection, choices.contains(selection) { return selection }
        return choices.first
    }

    /// Goals that fit the chosen period, and the goal the sheet opened from
    /// whatever its period: the user chose it.
    private var parents: [Goal] {
        let fitting = Set(
            Goal.parentCandidates(for: horizon, period: chosen, from: goals, planningDay: planningDay).map(\.id)
        )
        return Goal.parentCandidates(for: horizon, from: goals)
            .filter { fitting.contains($0.id) || $0.id == under?.id }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $title)
                        .focused($titleFocused)
                        .submitLabel(.done)
                        .onSubmit(add)
                }
                Section {
                    if horizons.count > 1 {
                        Picker("Horizon", selection: $horizon) {
                            ForEach(horizons, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    periodRow
                } footer: {
                    footer
                }
                if !parents.isEmpty {
                    Section {
                        Picker("Part of", selection: $parentID) {
                            Text("None").tag(UUID?.none)
                            ForEach(parents) { Text($0.title).tag(UUID?.some($0.id)) }
                        }
                    }
                }
                if failed {
                    Section {
                        Text("Couldn't save the goal. Try again.")
                            .font(TypeScale.footnote)
                            .foregroundStyle(Palette.error)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Goal")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: add)
                        .disabled(trimmedTitle.isEmpty)
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #else
        .frame(minWidth: GoalStyle.sheetMinWidth, minHeight: 320)
        #endif
        .onAppear {
            if !horizons.contains(horizon), let first = horizons.first { horizon = first }
            titleFocused = true
        }
        // Another horizon starts For on its first choice again, and a parent
        // of the old horizon may not fit the new one.
        .onChange(of: horizon) {
            selection = nil
            dropParentThatDoesNotFit()
        }
        // A later week or month may leave the parent's period behind.
        .onChange(of: chosen) { dropParentThatDoesNotFit() }
    }

    /// A menu when there's a choice, the period as a value when there's one,
    /// nothing for a project.
    @ViewBuilder
    private var periodRow: some View {
        let relative = fixed == nil
        if choices.count > 1 {
            // Through `chosen`, so the entry shown is always the one saved: a
            // nil selection would match no tag.
            Picker("For", selection: Binding(get: { chosen }, set: { selection = $0 })) {
                ForEach(Array(choices.enumerated()), id: \.element) { index, period in
                    Text(GoalPeriod.choiceLabel(for: period, at: index, horizon: horizon, relative: relative))
                        .tag(Optional(period))
                }
            }
        } else if let period = choices.first {
            LabeledContent(
                "For", value: GoalPeriod.choiceLabel(for: period, at: 0, horizon: horizon, relative: relative)
            )
        }
    }

    @ViewBuilder
    private var footer: some View {
        if horizon == .project {
            Text("A project has no end date. Weekly and monthly goals can be part of it.")
        } else if let fixed, let chosen, chosen != fixed.choices.first {
            let month = GoalPeriod.monthName(of: chosen)
            Text("It shows under Coming Up at the end of this page, and again when you set \(month)'s goals.")
        }
    }

    private func dropParentThatDoesNotFit() {
        if let parentID, !parents.contains(where: { $0.id == parentID }) { self.parentID = nil }
    }

    private func add() {
        guard !trimmedTitle.isEmpty else { return }
        let parent = parents.first { $0.id == parentID }
        do {
            let goal = try Goal.create(
                title: trimmedTitle, horizon: horizon, periodStart: chosen?.lowerBound, parent: parent,
                in: modelContext
            )
            if let goal { onAdd?(goal) }
            dismiss()
        } catch {
            // The sheet stays, with the title and the pick.
            Self.logger.error("Saving a goal failed: \(error.localizedDescription, privacy: .public)")
            failed = true
        }
    }
}

#if DEBUG
#Preview("New goal") {
    GoalEditor()
        .environment(DayClock())
        .modelContainer(SampleGoals.container())
}

#Preview("New goal for the month") {
    let months = GoalPeriod.monthChoices(
        from: GoalPeriod.next(after: GoalPeriod.month(containing: .today()), horizon: .month, planningDay: .default)!
    )
    GoalEditor(periods: months, horizon: .month, selected: months[1])
        .environment(DayClock())
        .modelContainer(SampleGoals.container())
}
#endif
