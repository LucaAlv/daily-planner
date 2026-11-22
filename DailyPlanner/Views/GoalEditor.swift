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
    /// Set by the weekly session: the goal is for this goal week or month,
    /// so the horizon and the period aren't asked.
    var fixed: (period: Range<CalendarDay>, horizon: Horizon)?

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var goals: [Goal]
    @AppStorage(PlanningDay.key) private var planningWeekday = PlanningDay.default.weekday

    @State private var title = ""
    @State private var horizon = Horizon.week
    /// The period after the current one, rather than the current one.
    @State private var startsNext = false
    @State private var parentID: UUID?
    @State private var failed = false
    @FocusState private var titleFocused: Bool

    init(under: Goal? = nil, period: Range<CalendarDay>? = nil, horizon fixedHorizon: Horizon = .week) {
        self.under = under
        fixed = period.map { ($0, fixedHorizon) }
        _parentID = State(initialValue: under?.id)
        // A project's first sub-goal is more often the week's than the month's.
        _horizon = State(initialValue: period == nil ? .week : fixedHorizon)
    }

    private var planningDay: PlanningDay { PlanningDay(weekday: planningWeekday) }
    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Under a goal, only the horizons it outranks.
    private var horizons: [Horizon] {
        if let fixed { return [fixed.horizon] }
        guard let under else { return Horizon.allCases }
        return Horizon.allCases.filter { under.horizon.outranks($0) }
    }

    private var parents: [Goal] { Goal.parentCandidates(for: horizon, from: goals) }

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
                    if let fixed {
                        LabeledContent("For", value: GoalPeriod.label(for: fixed.period, horizon: fixed.horizon))
                    } else if horizon != .project {
                        Picker("For", selection: $startsNext) {
                            Text(periodTitle(next: false)).tag(false)
                            Text(periodTitle(next: true)).tag(true)
                        }
                    }
                } footer: {
                    if horizon == .project {
                        Text("A project has no end date. Weekly and monthly goals can be part of it.")
                    }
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
        // A parent of the old horizon may not fit the new one.
        .onChange(of: horizon) {
            if let parentID, !parents.contains(where: { $0.id == parentID }) { self.parentID = nil }
        }
    }

    /// "This Week · 16 – 22 Nov", "Next Month · December 2026".
    private func periodTitle(next: Bool) -> String {
        let name = "\(next ? "Next" : "This") \(horizon.title)"
        guard let period = period(next: next) else { return name }
        return "\(name) · \(GoalPeriod.label(for: period, horizon: horizon))"
    }

    private func period(next: Bool) -> Range<CalendarDay>? {
        if let fixed { return fixed.period }
        guard let current = GoalPeriod.period(of: horizon, containing: clock.today, planningDay: planningDay)
        else { return nil }
        return next ? GoalPeriod.next(after: current, horizon: horizon, planningDay: planningDay) : current
    }

    private func add() {
        guard !trimmedTitle.isEmpty else { return }
        let parent = parents.first { $0.id == parentID }
        do {
            try Goal.create(
                title: trimmedTitle, horizon: horizon, periodStart: period(next: startsNext)?.lowerBound,
                parent: parent, in: modelContext
            )
            dismiss()
        } catch {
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
#endif
