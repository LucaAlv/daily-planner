import os
import SwiftData
import SwiftUI

/// The backlog on the Plan tab's planning page and in the Timeline's bubble:
/// rows to drag onto the day's timeline or its Anytime strip, in the Backlog
/// tab's order, with the tasks marked for the day first. Reordering stays in that
/// tab, and rows don't open the task, since that would push over the planning
/// view. On iPad and the Mac, `BacklogPane` adds capture below it.
struct PlanBacklogList: View {
    let backlog: [Todo]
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

    /// Tasks the evening review marked for this day, listed first under
    /// `markedTitle`; `backlog` is then the rest.
    var marked: [Todo] = []
    var markedTitle = ""

    var body: some View {
        if backlog.isEmpty, marked.isEmpty {
            PlanBacklogEmptyState(capturesHere: capturesHere)
        } else {
            List {
                if marked.isEmpty {
                    ForEach(backlog, content: row)
                } else {
                    Section(markedTitle) { ForEach(marked, content: row) }
                    if !backlog.isEmpty {
                        Section("Everything Else") { ForEach(backlog, content: row) }
                    }
                }
            }
            .drawerListStyle(inDrawer)
        }
    }

    private func row(_ todo: Todo) -> some View {
        BacklogRow(todo: todo)
            .contentShape(Rectangle())
            .onDrag {
                onDragStart(todo)
                let provider = NSItemProvider()
                provider.register(PlanDragItem(todoID: todo.id))
                return provider
            } preview: {
                BacklogRow(todo: todo)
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
            onReturn: { QuickCapture.submit(&entry, in: modelContext, reduceMotion: reduceMotion, logger: Self.logger).keepsFocus }
        )
    }
}
