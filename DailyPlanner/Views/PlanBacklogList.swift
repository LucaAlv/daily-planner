import os
import SwiftData
import SwiftUI

/// The backlog on the Plan tab's planning page and in the Timeline's bubble:
/// rows to drag onto the day's timeline or its Anytime strip, in the Backlog
/// tab's order: the tasks marked for the day first, then a section per goal
/// of the day's week, then everything else. Reordering stays in that tab, and
/// rows don't open the task, since that would push over the planning view. On iPad and the Mac, `BacklogPane` adds capture below it.
struct PlanBacklogList: View {
    let sections: PlanningSections
    /// The marked tasks' heading ("For Tomorrow"). Empty in the Timeline's
    /// bubble, where they lead the list without one.
    var markedTitle = ""
    /// "Today" or "Tomorrow", for "Add to Today" and "Add to Today (Anytime)".
    let dayName: String
    /// Quick entry sits below the list (`BacklogPane`), so the empty state
    /// points there rather than to the Backlog tab.
    var capturesHere = false
    /// In the iPhone's drawer the rows sit straight on the panel: a grouped
    /// list's card inside the drawer's own rounded panel was a box in a box.
    var inDrawer = false
    /// A row's drag began. Can run twice for one drag (iPad does).
    var onDragStart: (Todo) -> Void
    /// The ways to plan a task without dragging it: after the day's last
    /// block, or anytime on the day.
    var onAdd: (Todo) -> Void
    var onAddAnytime: (Todo) -> Void

    private var addTitle: String { "Add to \(dayName)" }
    private var addAnytimeTitle: String { "Add to \(dayName) (Anytime)" }

    /// Everything Else is only named once something named comes before it.
    private var namesOther: Bool {
        !sections.goals.isEmpty || (!sections.marked.isEmpty && !markedTitle.isEmpty)
    }

    var body: some View {
        if sections.isEmpty {
            PlanBacklogEmptyState(capturesHere: capturesHere)
        } else {
            List {
                if !sections.marked.isEmpty {
                    if markedTitle.isEmpty {
                        ForEach(sections.marked) { row($0) }
                    } else {
                        Section(markedTitle) { ForEach(sections.marked) { row($0) } }
                    }
                }
                ForEach(sections.goals) { section in
                    Section {
                        // The heading names the goal.
                        ForEach(section.todos) { row($0, showsGoal: false) }
                    } header: {
                        Text(section.title).accessibilityLabel(section.spokenTitle)
                    }
                }
                if !sections.other.isEmpty {
                    if namesOther {
                        Section("Everything Else") { ForEach(sections.other) { row($0) } }
                    } else {
                        ForEach(sections.other) { row($0) }
                    }
                }
            }
            .drawerListStyle(inDrawer)
        }
    }

    private func row(_ todo: Todo, showsGoal: Bool = true) -> some View {
        BacklogRow(todo: todo, showsGoal: showsGoal)
            .contentShape(Rectangle())
            .onDrag {
                onDragStart(todo)
                // Built here so the provider's `@Sendable` closure captures
                // the Sendable item, not the model.
                let item = PlanDragItem(todoID: todo.id)
                let provider = NSItemProvider()
                provider.register(item)
                return provider
            } preview: {
                BacklogRow(todo: todo, showsGoal: showsGoal)
                    .frame(width: PlanStyle.dragPreviewWidth)
                    .padding(PlanStyle.dragPreviewPadding)
                    .background(.background, in: TimelineStyle.shape)
            }
            .accessibilityAction(named: addTitle) { onAdd(todo) }
            .accessibilityAction(named: addAnytimeTitle) { onAddAnytime(todo) }
            #if os(macOS)
            // A long press is the drag on iOS.
            .contextMenu {
                Button(addTitle) { onAdd(todo) }
                Button(addAnytimeTitle) { onAddAnytime(todo) }
            }
            #endif
            .listRowBackground(inDrawer ? Color.clear : nil)
    }
}

private extension View {
    @ViewBuilder
    func drawerListStyle(_ inDrawer: Bool) -> some View {
        if inDrawer {
            listStyle(.plain)
        } else {
            self
        }
    }
}

/// The backlog pane beside Plan's timeline on iPad and the Mac: a header with
/// the count, the list, and quick entry pinned below it, as in the Backlog
/// tab, so a task that comes to mind while planning is captured in place.
struct BacklogPane<Content: View>: View {
    let count: Int
    @ViewBuilder var list: Content

    @ScaledMetric(relativeTo: .headline) private var headerHeight = PlanStyle.paneHeaderHeight

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Backlog")
                    .font(TypeScale.heading)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.s)
                Text("\(count) \(count == 1 ? "task" : "tasks")")
                    .font(TypeScale.durationFootnote)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .padding(.horizontal, Spacing.l)
            .frame(maxWidth: .infinity, minHeight: headerHeight)
            .background(.bar)
            .overlay(alignment: .bottom) { Divider() }
            .accessibilityElement(children: .combine)
            list
                // The header already sets the list off; the grouped list's
                // own top margin would leave a gap under it.
                .contentMargins(.top, Spacing.m, for: .scrollContent)
                .frame(maxHeight: .infinity)
                .quickEntryInset {
                    PlanQuickEntry()
                        #if os(macOS)
                        .overlay(alignment: .top) { Divider() }
                        #endif
                }
        }
    }
}

/// Quick entry in Plan's backlog pane. Captures into the backlog exactly as
/// the Backlog tab's field does; the new row lands at the end of the list.
private struct PlanQuickEntry: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Plan")

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var entry = QuickEntryState()

    var body: some View {
        QuickEntryField(
            text: $entry.title, choice: $entry.choice, saveFailed: entry.saveFailed,
            // ⌘N goes to the Backlog tab's field.
            focusRequested: .constant(false),
            onReturn: submit
        )
    }

    private func submit() -> Bool {
        QuickCapture.submit(
            &entry, in: modelContext, animation: BacklogStyle.choiceAnimation(reduceMotion: reduceMotion),
            logger: Self.logger
        ).keepsFocus
    }
}
