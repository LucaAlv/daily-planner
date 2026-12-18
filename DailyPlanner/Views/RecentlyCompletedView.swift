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
    /// The sheet's alert.
    @Environment(\.saveFailures) private var failures
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var completedTodos: [Todo]
    @Query private var doneBlocks: [Block]

    /// Where the last reopened task went (`ReopenNote`), until the sheet closes.
    @State private var note: String?
    /// Goes up on every Reopen, so the line scrolls into view even when
    /// its text is the same as the last one's.
    @State private var reopenCount = 0

    /// Built from `today` and the clock's zone here, so the window follows
    /// midnight and a zone change whenever the Backlog's body runs again (as
    /// `BlockQuery`).
    init(today: CalendarDay, timeZone: TimeZone = .current) {
        let calendar = Todo.calendar(in: timeZone)
        _completedTodos = Query(Todo.recentlyCompletedDescriptor(today: today, calendar: calendar))
        _doneBlocks = Query(Todo.recentlyDoneBlocksDescriptor(today: today, calendar: calendar))
    }

    var body: some View {
        let todos = Todo.recentlyCompleted(todos: completedTodos, doneBlocks: doneBlocks, today: clock.today)
        // At accessibility sizes the line can be taller than a bar can hold,
        // so it's the list's first section there, scrolled to when it changes.
        let noteInList = dynamicTypeSize.isAccessibilitySize
        ScrollViewReader { proxy in
            List {
                if noteInList, let note {
                    Section { ReopenNoteRow(note: note).id(Self.noteID) }
                }
                Section {
                    ForEach(todos, id: \.id) { todo in
                        NavigationLink(value: todo) { CompletedRow(todo: todo, today: clock.today) }
                            // No full swipe, as on the Backlog: VoiceOver lists it as an action.
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button("Reopen", systemImage: "arrow.uturn.backward") { reopen(todo) }
                                    .tint(Palette.accent)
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
                if todos.isEmpty && !(noteInList && note != nil) {
                    ContentUnavailableView(
                        "Nothing Completed Recently", systemImage: "checkmark.circle",
                        description: Text("Tasks completed in the last 14 days show here.")
                    )
                }
            }
            // Below the list rather than in it, so it's in view however far the
            // list is scrolled, as quick entry is on the Backlog.
            .safeAreaInset(edge: .bottom) {
                if !noteInList, let note {
                    ReopenNoteRow(note: note)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Spacing.l)
                        .background(.bar)
                }
            }
            .onChange(of: reopenCount) {
                guard noteInList, note != nil else { return }
                withAnimation { proxy.scrollTo(Self.noteID, anchor: .top) }
            }
        }
        .navigationTitle("Recently Completed")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationDestination(for: Todo.self) { todo in
            WhileStored(todo) { TodoDetailView(todo: todo, showsBacklogActions: true) }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    // Esc too: on the Mac it's the sheet's only way out.
                    .keyboardShortcut(.cancelAction)
            }
        }
    }

    private static let noteID = "reopen-note"

    /// See `Todo.reopen`, which saves. A failed save keeps the change pending,
    /// as the Backlog's Complete does, so the row leaves either way and the
    /// note shows along with the alert.
    private func reopen(_ todo: Todo) {
        let title = todo.title
        let animation = Motion.standard(reduceMotion: reduceMotion)
        let reopened = failures.attemptReopen(logger: Self.logger, "Reopening a todo") {
            try withAnimation(animation) { try todo.reopen(today: clock.today, in: modelContext) }
        }
        guard let reopening = reopened else { return }
        let line = ReopenNote.reopened(title: title, reopening: reopening, today: clock.today)
        withAnimation(animation) { note = line }
        reopenCount += 1
        ReopenNote.announce(line)
    }
}

/// The Backlog's Recently Completed button, shown while the list has a row,
/// and the sheet it opens. A modifier so it can hold the list's two windowed
/// queries, built from `today`, without a query on the Backlog itself.
struct RecentlyCompletedEntry: ViewModifier {
    @Query private var completedTodos: [Todo]
    @Query private var doneBlocks: [Block]
    @State private var isPresented = false
    /// The sheet's alert for a failed save: the window's would stay hidden
    /// behind the sheet.
    @State private var failures = SaveFailureHost()
    /// The sheet's task details, whose drafts it writes as the evening
    /// session's opening closes it.
    @State private var drafts = SheetDrafts()
    @Environment(\.saveFailures) private var windowFailures
    /// Nil in previews without one. Only `sessionOpens` is read.
    @Environment(EveningReminder.self) private var reminder: EveningReminder?
    private let today: CalendarDay
    /// The clock's zone: the window starts at a midnight in it, so a zone
    /// change on the same date rebuilds the queries.
    private let timeZone: TimeZone

    init(today: CalendarDay, timeZone: TimeZone) {
        self.today = today
        self.timeZone = timeZone
        let calendar = Todo.calendar(in: timeZone)
        _completedTodos = Query(Todo.recentlyCompletedDescriptor(today: today, calendar: calendar))
        _doneBlocks = Query(Todo.recentlyDoneBlocksDescriptor(today: today, calendar: calendar))
    }

    func body(content: Content) -> some View {
        let hasRows = !Todo.recentlyCompleted(todos: completedTodos, doneBlocks: doneBlocks, today: today).isEmpty
        content
            .toolbar {
                if hasRows {
                    ToolbarItem(placement: .primaryAction) {
                        // Words, not checkmark.circle, which read as "done"
                        // or "select" beside the large title.
                        Button("Completed") { isPresented = true }
                            .accessibilityLabel("Recently Completed")
                    }
                }
            }
            // A sheet with its own stack: the Backlog's path holds only
            // todos, and ⌘N clears it (reopen-completed E7).
            .sheet(isPresented: $isPresented, onDismiss: sheetClosed) {
                NavigationStack { RecentlyCompletedView(today: today, timeZone: timeZone) }
                    .environment(\.sheetDrafts, drafts)
                    .hostsSaveFailures(failures)
                    #if os(macOS)
                    .frame(minWidth: BacklogStyle.completedSheetMinWidth, minHeight: BacklogStyle.completedSheetMinHeight)
                    #endif
            }
            // Opening the evening session (a reminder tap or the Open Evening
            // Session intent) switches to Plan, which would open behind the
            // sheet, so it closes, as Settings does. Reopen and the list save
            // at once, and a pushed task detail's title and notes drafts are
            // written here first (the Mac gives it no `onDisappear` as the
            // sheet closes). Text not yet added in Add Item or in Save as
            // Template's name is lost, as when the sheet is swiped away.
            .onChange(of: reminder?.sessionOpens) {
                drafts.commitAll()
                isPresented = false
            }
    }

    /// The window shows what the closing sheet no longer can. The next
    /// opening gets a new host, so an alert dismissed in this one doesn't
    /// keep that one quiet, and new drafts, as a detail the Mac took down
    /// without `onDisappear` is still in these.
    private func sheetClosed() {
        failures.close(handingOverTo: windowFailures)
        failures = SaveFailureHost()
        drafts = SheetDrafts()
    }
}

/// A completed task: its title, and when it was completed on the trailing edge.
private struct CompletedRow: View {
    let todo: Todo
    let today: CalendarDay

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
            if let completedAt = todo.latestCompletion {
                Text(completedText(completedAt, spoken: false))
                    .font(TypeScale.duration)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        guard let completedAt = todo.latestCompletion else { return todo.title }
        return "\(todo.title), completed \(completedText(completedAt, spoken: true))"
    }

    /// The time for today, else the weekday and date.
    private func completedText(_ date: Date, spoken: Bool) -> String {
        if CalendarDay(date) == today {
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
    let container = try! AppSchema.inMemoryContainer()
    for (index, title) in ["Call the bank", "Renew passport", "Fix the bike light"].enumerated() {
        let todo = Todo(title: title)
        todo.completedAt = Calendar.current.date(byAdding: .day, value: -index * 2, to: .now)
        container.mainContext.insert(todo)
    }
    return NavigationStack { RecentlyCompletedView(today: .today()) }
        .environment(DayClock())
        .modelContainer(container)
}
