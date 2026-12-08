import Foundation
import os
import SwiftData

/// A task as the actions hand it out: a value, never the live model, so
/// Siri, Shortcuts and the MCP server map it to their own shapes.
nonisolated struct TaskInfo: Sendable, Equatable {
    var id: UUID
    var title: String
    var notes: String
    /// nil means "not estimated yet".
    var estimateMinutes: Int?
    var status: TaskStatus
    /// The day the evening review's Tomorrow marked it for, while that still
    /// counts (`Todo.activePreferredDay`).
    var markedFor: CalendarDay?
}

/// The first tasks of the backlog, and how many it holds in all.
nonisolated struct BacklogPage: Sendable, Equatable {
    var tasks: [TaskInfo]
    /// Every task in the backlog, however many `tasks` keeps.
    var total: Int

    /// What Siri says: the whole backlog's count, and five names at most.
    var spokenSummary: LocalizedStringResource {
        let named = tasks.prefix(5).map(\.title)
        let list = ListFormatter.localizedString(byJoining: named)
        return switch (total, named.count) {
        case (0, _): "Your backlog is empty."
        case (1, 0): "1 task in your backlog."
        case (_, 0): "\(total) tasks in your backlog."
        case (1, _): "1 task in your backlog: \(list)."
        case (named.count, _): "\(total) tasks in your backlog: \(list)."
        default: "\(total) tasks in your backlog, starting with \(list)."
        }
    }
}

/// Where a task stands on the actions' `today`.
nonisolated enum TaskStatus: String, CaseIterable, Sendable {
    /// Open, with no open block today or later.
    case backlog
    /// Open, with an open block today or later.
    case planned
    case done
    case cancelled
}

/// What an action refuses with, worded for Siri to say.
nonisolated enum PlannerError: Error, Equatable, CustomLocalizedStringResourceConvertible {
    case blankTitle
    case notSaved

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .blankTitle: "A task needs a title."
        case .notSaved: "Daily Planner couldn't save the task. Try again."
        }
    }
}

/// The reads and writes Siri, Shortcuts and (later) the Mac's MCP server make,
/// through the app's own model calls, so they keep the app's rules.
///
/// Works on the main context, whose saves run `SyncRepair`. Save policy:
/// save what the model call doesn't (`Todo.capture` saves itself); never
/// `rollback()`, which would discard every other pending edit in the shared
/// context; on a failed save, log the operation and the error's domain and
/// code, never a title, and throw `.notSaved`.
///
/// Every model call gets `clock.today`, the calendar date, never
/// `timelineToday`, after `clock.refresh()`: a background intent gets no
/// `scenePhase` change.
@MainActor
final class PlannerActions {
    private let context: ModelContext
    private let clock: DayClock
    private let isImportHolding: () -> Bool
    private let sleep: (Duration) async throws -> Void
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "PlannerActions")

    /// `isImportHolding` is `LaunchImportWatch.shared.isHolding` in the app;
    /// `sleep` is for tests.
    init(
        context: ModelContext, clock: DayClock, isImportHolding: @escaping () -> Bool,
        sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.context = context
        self.clock = clock
        self.isImportHolding = isImportHolding
        self.sleep = sleep
    }

    // MARK: Writes

    /// Adds a task to the end of the backlog, with its notes in the same save.
    /// A blank title is refused before the write gate, so Siri asks again at
    /// once rather than after a held import.
    func addTask(title: String, estimateMinutes: Int?, notes: String?) async throws -> TaskInfo {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PlannerError.blankTitle }
        try await prepareWrite()
        let todo: Todo?
        do {
            todo = try Todo.capture(
                title: title, estimateMinutes: estimateMinutes, notes: notes ?? "", in: context
            )
        } catch {
            logFailure("add task", error)
            throw PlannerError.notSaved
        }
        guard let todo else { throw PlannerError.blankTitle }
        return info(todo)
    }

    // MARK: Reads

    /// The backlog as planning lists it: the tasks marked for a day first, by
    /// that day, then the rest in backlog order. `limit` keeps the first ones
    /// (nil: all).
    func backlog(limit: Int?) throws -> BacklogPage {
        let ordered = suggested(from: try openTodos())
        let tasks = ordered.prefix(max(0, limit ?? ordered.count)).map(info)
        return BacklogPage(tasks: tasks, total: ordered.count)
    }

    /// The tasks with these ids, in the order of `ids`; unknown and deleted
    /// ones left out. A duplicated id gives one task: the copy
    /// `canonical(_:)` keeps.
    func tasks(ids: [UUID]) throws -> [TaskInfo] {
        clock.refresh()
        let fetched = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { ids.contains($0.id) }))
        let byID = Dictionary(
            canonical(fetched.filter { !$0.isGone }).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
        )
        return ids.compactMap { byID[$0] }.map(info)
    }

    /// Open tasks whose title contains `text`, case and diacritics aside:
    /// the suggested ones first, in their order, then the planned ones in
    /// backlog order.
    func tasks(matching text: String) throws -> [TaskInfo] {
        let open = try openTodos()
        let first = suggested(from: open)
        let firstIDs = Set(first.map(\.id))
        let others = open.filter { !firstIDs.contains($0.id) }.sorted(by: Todo.isInBacklogOrder)
        return (first + others).filter { $0.title.localizedStandardContains(text) }.map(info)
    }

    /// What Shortcuts offers to pick from: the backlog, in Get Backlog's order.
    func suggestedTasks() throws -> [TaskInfo] {
        suggested(from: try openTodos()).map(info)
    }

    /// The backlog among `open`, marked tasks first (`Todo.preferredSplit`).
    /// Read the date first: `openTodos()` does.
    private func suggested(from open: [Todo]) -> [Todo] {
        let today = clock.today
        let split = Todo.preferredSplit(Todo.backlog(from: open, today: today), today: today)
        return split.marked + split.rest
    }

    /// Every open task, one per id, read on a fresh date. The copy that is
    /// the task is picked among all copies of its id, closed ones too, and
    /// kept only if it is open: lookup by id picks the same copy, so a task
    /// never shows open here and closed there. Closed copies of open ids
    /// are rare (an undo restoring a task another device closed), so the
    /// second fetch is mostly empty.
    private func openTodos() throws -> [Todo] {
        clock.refresh()
        let open = try context.fetch(Todo.openDescriptor)
        let ids = open.map(\.id)
        let closedCopies = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate {
            ids.contains($0.id) && ($0.completedAt != nil || $0.cancelledAt != nil)
        }))
        return canonical(open + closedCopies).filter { $0.completedAt == nil && $0.cancelledAt == nil }
    }

    /// The step every query's fetch goes through before anything else: drops
    /// models deleted in this context and keeps one copy per id, the earliest
    /// created, ties broken by `persistentModelID`. Duplicates come from
    /// `BacklogUndo` restoring a deleted task under its old id while another
    /// device still has the original.
    ///
    /// While the context has unsaved changes, a fetch can return a fresh,
    /// undeleted instance of a model deleted in it: probed, the first fetch
    /// after a failed `capture` returns its insert so, even once pending
    /// changes are processed (which empties `deletedModelsArray`). Only
    /// `isGone`, a fetch of its own per model, tells; it runs only then.
    private func canonical(_ todos: [Todo]) -> [Todo] {
        let unsaved = context.hasChanges
        var kept: [UUID: Todo] = [:]
        var order: [UUID] = []
        for todo in todos where !todo.isDeleted && !(unsaved && todo.isGone) {
            if let current = kept[todo.id] {
                if (todo.createdAt, todo.persistentModelID) < (current.createdAt, current.persistentModelID) {
                    kept[todo.id] = todo
                }
            } else {
                kept[todo.id] = todo
                order.append(todo.id)
            }
        }
        return order.compactMap { kept[$0] }
    }

    // MARK: Write gate

    /// How often a write checks whether the import watch still holds.
    static let pollInterval: Duration = .milliseconds(250)
    /// How long a write waits at most: the hold's own cap lets go first; this
    /// bounds a hold that somehow doesn't.
    static let longestWait: Duration = LaunchImport.cap + .seconds(1)

    /// Runs before every write, which writes nothing until it returns: waits
    /// while the store is still hearing from iCloud after launch, so a write
    /// doesn't land on data an import is about to change, then reads the date
    /// afresh. Polls rather than observes: `isHolding` compares the time with
    /// the cap itself. A cancelled request (Siri or a shortcut giving up)
    /// throws out of the wait, and is checked once more before the write.
    private func prepareWrite() async throws {
        var waited: Duration = .zero
        while isImportHolding(), waited < Self.longestWait {
            try await sleep(Self.pollInterval)
            waited += Self.pollInterval
        }
        clock.refresh()
        try Task.checkCancellation()
    }

    // MARK: Helpers

    private func info(_ todo: Todo) -> TaskInfo {
        let today = clock.today
        let status: TaskStatus = if todo.cancelledAt != nil {
            .cancelled
        } else if todo.completedAt != nil {
            .done
        } else if todo.isPlannable(today: today) {
            .backlog
        } else {
            .planned
        }
        return TaskInfo(
            id: todo.id, title: todo.title, notes: todo.notes, estimateMinutes: todo.estimateMinutes,
            status: status, markedFor: todo.activePreferredDay(today: today)
        )
    }

    /// The operation and the error's domain and code, public so a
    /// sysdiagnose can say what failed; never a title.
    private func logFailure(_ operation: String, _ error: any Error) {
        let error = error as NSError
        Self.logger.error("""
            Saving \(operation, privacy: .public) failed: \(error.domain, privacy: .public) \
            \(error.code, privacy: .public)
            """)
    }
}
