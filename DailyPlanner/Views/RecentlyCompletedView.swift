import os
import SwiftData
import SwiftUI

/// Tasks completed in the last 14 days, newest first, each with Reopen
/// (reopen-completed E6, E7). The Backlog presents it in a sheet with its own
/// navigation stack, so a row opens the task detail there.
struct RecentlyCompletedView: View {
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "RecentlyCompleted")

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var todos: [Todo]

    /// Where the last reopened task went (`ReopenNote`), until the sheet closes.
    @State private var note: String?

    /// Built from `today` here, so the window follows midnight whenever the
    /// Backlog's body runs again (as `BlockQuery`).
    init(today: Date) {
        _todos = Query(Todo.recentlyCompletedDescriptor(today: today))
    }

    var body: some View {
        List {
            if let note {
                Section { ReopenNoteRow(note: note) }
            }
            Section {
                ForEach(todos, id: \.id) { todo in
                    NavigationLink(value: todo) { CompletedRow(todo: todo, today: clock.today) }
                        // No full swipe, as on the Backlog: VoiceOver lists it as an action.
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Button("Reopen", systemImage: "arrow.uturn.backward") { reopen(todo) }
                                .tint(.blue)
                        }
                        #if os(macOS)
                        .contextMenu {
                            Button("Reopen", systemImage: "arrow.uturn.backward") { reopen(todo) }
                        }
                        #endif
                }
            } footer: {
                if !todos.isEmpty { Text("Tasks completed in the last 14 days.") }
            }
        }
        #if os(macOS)
        .listStyle(.inset)
        #endif
        .overlay {
            if todos.isEmpty && note == nil {
                ContentUnavailableView(
                    "Nothing Completed Recently", systemImage: "checkmark.circle",
                    description: Text("Tasks completed in the last 14 days show here.")
                )
            }
        }
        .navigationTitle("Recently Completed")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationDestination(for: Todo.self) { TodoDetailView(todo: $0, showsBacklogActions: true) }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    /// See `Todo.reopen`, which saves; a failed save is logged and the change
    /// stays pending, as the Backlog's Complete does, so the row leaves
    /// either way.
    private func reopen(_ todo: Todo) {
        let title = todo.title
        do {
            let result = try withAnimation { try todo.reopen(today: clock.today, in: modelContext) }
            guard let reopening = result else { return }
            let line = ReopenNote.reopened(title: title, reopening: reopening, today: clock.today)
            withAnimation { note = line }
            ReopenNote.announce(line)
        } catch {
            Self.logger.error("Reopening a todo failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

/// A completed task: its title, and when it was completed on the trailing edge.
private struct CompletedRow: View {
    let todo: Todo
    let today: Date

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The date goes under the title at accessibility sizes, where beside it
    /// it would squeeze the title to a few letters.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: BacklogStyle.rowSpacing))
    }

    var body: some View {
        layout {
            Text(todo.title)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let completedAt = todo.completedAt {
                Text(completedText(completedAt, spoken: false))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        guard let completedAt = todo.completedAt else { return todo.title }
        return "\(todo.title), completed \(completedText(completedAt, spoken: true))"
    }

    /// The time for today, else the weekday and date.
    private func completedText(_ date: Date, spoken: Bool) -> String {
        if Calendar.current.isDate(date, inSameDayAs: today) {
            let time = date.formatted(date: .omitted, time: .shortened)
            return spoken ? "today at \(time)" : time
        }
        return date.formatted(
            .dateTime.weekday(spoken ? .wide : .abbreviated).day().month(spoken ? .wide : .abbreviated)
        )
    }
}

/// E5's line after a Reopen, in the list or the task detail.
struct ReopenNoteRow: View {
    let note: String

    var body: some View {
        Label(note, systemImage: "arrow.uturn.backward.circle")
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension ReopenNote {
    /// High priority, as Review's Moved to Done: the row that was acted on
    /// leaves, and the focus change would otherwise cut the line off.
    @MainActor static func announce(_ line: String) {
        var message = AttributedString(line)
        message.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(message).post()
    }
}

// MARK: - Previews

#Preview {
    let container = try! ModelContainer(
        for: Todo.self, ChecklistItem.self, Block.self, DayReview.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    for (index, title) in ["Call the bank", "Renew passport", "Fix the bike light"].enumerated() {
        let todo = Todo(title: title)
        todo.completedAt = Calendar.current.date(byAdding: .day, value: -index * 2, to: .now)
        container.mainContext.insert(todo)
    }
    return NavigationStack { RecentlyCompletedView(today: .now) }
        .environment(DayClock())
        .modelContainer(container)
}
