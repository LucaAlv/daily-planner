import Foundation
import os
import SwiftData
import SwiftUI
import Testing

/// A goal edit whose save fails, on the goal's page and on Plan's goals page:
/// it stays, and the window's alert says it isn't saved (#219). Failures use
/// `FaultyStore`.
@Suite("Goal editing")
struct GoalEditingTests {
    let host = SaveFailureHost()
    let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "GoalEditingTests")
    let now = Date.now

    /// As a screen makes one, reporting to the window's alert.
    func editing(_ context: ModelContext) -> GoalEditing {
        GoalEditing(context: context, failures: host, logger: logger)
    }

    /// A store with a project, a goal for this week and a task of that goal.
    func store(closed: Bool = false) throws -> FaultyStore {
        let now = now
        return try FaultyStore {
            $0.insert(Goal(title: "Ship v1", horizon: .project, periodStart: nil, sortIndex: 0))
            let goal = Goal(title: "Write the docs", horizon: .week, periodStart: CalendarDay(now), sortIndex: 1)
            $0.insert(goal)
            let todo = Todo(title: "Outline", backlogSortIndex: 0)
            $0.insert(todo)
            todo.goal = goal
            if closed { _ = goal.markClosed(.dropped, now: now, in: $0) }
        }
    }

    func goal(_ horizon: Horizon = .week, in store: FaultyStore) throws -> Goal {
        try #require(try store.fetch(FetchDescriptor<Goal>()).first { $0.horizon == horizon })
    }

    enum Edit: CaseIterable {
        case title, notes, parent, close, reopen, delete, removeTask

        func make(_ goal: Goal, project: Goal, with editing: GoalEditing, now: Date) throws {
            switch self {
            case .title: editing.rename(goal, to: "Write the guide")
            case .notes: editing.setNotes("Start with setup", of: goal)
            case .parent: editing.setParent(project, of: goal)
            case .close: editing.close(goal, .achieved, continuingAt: nil, now: now)
            case .reopen: editing.reopen(goal)
            case .delete: editing.delete(goal, now: now)
            case .removeTask: editing.remove(try #require(goal.todos?.first))
            }
        }

        func isMade(on goal: Goal, project: Goal) -> Bool {
            switch self {
            case .title: goal.title == "Write the guide"
            case .notes: goal.notes == "Start with setup"
            case .parent: goal.parent === project
            case .close: goal.outcome == .achieved
            case .reopen: goal.isOpen
            case .delete: goal.isDeleted
            case .removeTask: goal.todos?.isEmpty == true
            }
        }
    }

    @Test(arguments: Edit.allCases)
    func anEditThatFailsToSaveStaysAndShowsTheWindowsAlert(_ edit: Edit) throws {
        let store = try store(closed: edit == .reopen)
        defer { store.remove() }
        let project = try goal(.project, in: store)
        let goal = try goal(in: store)
        try store.refuseSaves()

        try edit.make(goal, project: project, with: editing(store.context), now: now)

        #expect(host.isPresented)
        #expect(edit.isMade(on: goal, project: project))
        #expect(store.context.hasChanges)
    }

    /// Leaving the title for the ⋯ menu saves the draft, then Delete: two
    /// failed saves, one alert.
    @Test func aDraftAndThenADeleteShowOneAlert() throws {
        let store = try store()
        defer { store.remove() }
        let goal = try goal(in: store)
        let editing = editing(store.context)
        try store.refuseSaves()
        editing.rename(goal, to: "Write the guide")
        #expect(host.isPresented)
        host.isPresented = false

        editing.delete(goal, now: now)

        #expect(goal.isDeleted)
        #expect(!host.isPresented)
    }

    /// The next good save takes the failed edit along, and says nothing.
    @Test(arguments: [Edit.notes, .close])
    func aGoodEditSavesTheFailedOneAndLetsTheNextFailureShow(_ edit: Edit) throws {
        let store = try store()
        defer { store.remove() }
        let project = try goal(.project, in: store)
        let goal = try goal(in: store)
        let editing = editing(store.context)
        try store.refuseSaves()
        editing.rename(goal, to: "Write the guide")
        host.isPresented = false
        try store.acceptSaves()

        try edit.make(goal, project: project, with: editing, now: now)

        #expect(!host.isPresented)
        let saved = try ModelContext(store.container).fetch(FetchDescriptor<Goal>())
        #expect(saved.contains { $0.title == "Write the guide" })
        host.report()
        #expect(host.isPresented)
    }

    /// Refused, so nothing was saved: that says nothing, neither that it
    /// failed nor that the store works again.
    @Test func aRefusedEditSaysNothing() throws {
        let store = try store(closed: true)
        defer { store.remove() }
        let goal = try goal(in: store)
        let editing = editing(store.context)
        host.report()
        host.isPresented = false

        editing.close(goal, .achieved, continuingAt: nil, now: now)
        editing.rename(goal, to: "Write the docs")
        host.report()

        #expect(!host.isPresented)
        #expect(goal.outcome == .dropped)
    }

    /// Its page saves the drafts as it closes, also because the goal is gone.
    @Test func aDraftIsNotWrittenToAGoalThatIsGone() throws {
        let store = try store()
        defer { store.remove() }
        let goal = try goal(in: store)
        let editing = editing(store.context)
        editing.delete(goal, now: now)
        try store.refuseSaves()

        editing.rename(goal, to: "Write the guide")
        editing.setNotes("Start with setup", of: goal)

        #expect(!host.isPresented)
        #expect(!store.context.hasChanges)
    }

    /// Leaving the goal's page commits its notes, edited or not. Another
    /// screen's change that can't be saved isn't this page's to report.
    @Test func leavingWithUntouchedNotesDoesntReportAnotherChange() throws {
        let store = try store()
        defer { store.remove() }
        let project = try goal(.project, in: store)
        let goal = try goal(in: store)
        try store.refuseSaves()
        project.rename(to: "Ship v2")

        editing(store.context).setNotes(goal.notes, of: goal)

        #expect(!host.isPresented)
        #expect(project.title == "Ship v2")
    }

    /// Back after a failed Add Task: the task was taken back, so there is
    /// nothing the app keeps trying to save.
    @Test func leavingAfterAFailedAddTaskReportsNothing() throws {
        let store = try store()
        defer { store.remove() }
        let goal = try goal(in: store)
        var entry = QuickEntryState(title: "Screenshots")
        try store.refuseSaves()
        _ = QuickCapture.submit(&entry, goal: goal, in: store.context, animation: nil, logger: logger)

        editing(store.context).setNotes(goal.notes, of: goal)

        #expect(entry.saveFailed)
        #expect(!host.isPresented)
    }

    // MARK: Add from Backlog

    /// A store with a goal for this week and two tasks in the backlog.
    func backlogStore() throws -> FaultyStore {
        let day = CalendarDay(now)
        return try FaultyStore {
            $0.insert(Goal(title: "Write the docs", horizon: .week, periodStart: day))
            for (index, title) in ["Outline", "Screenshots"].enumerated() {
                $0.insert(Todo(title: title, backlogSortIndex: Double(index)))
            }
        }
    }

    /// The sheet closes as it saves, so its failure waits for it to be gone
    /// and then shows on the window. The tasks are in the goal all the same.
    @Test func aFailedAddFromBacklogShowsOnTheWindowOnceTheSheetHasClosed() throws {
        let store = try backlogStore()
        defer { store.remove() }
        let goal = try goal(in: store)
        let sheet = SaveFailureHost()
        try store.refuseSaves()

        GoalEditing(context: store.context, failures: sheet, logger: logger)
            .add(try store.fetch(FetchDescriptor<Todo>()), to: goal)
        #expect(!host.isPresented)
        sheet.close(handingOverTo: host)

        #expect(host.isPresented)
        #expect(goal.sortedTodos.open.count == 2)
        #expect(store.context.hasChanges)
    }

    @Test func aGoodAddFromBacklogSaysNothing() throws {
        let store = try backlogStore()
        defer { store.remove() }
        let goal = try goal(in: store)
        let sheet = SaveFailureHost()

        GoalEditing(context: store.context, failures: sheet, logger: logger)
            .add(try store.fetch(FetchDescriptor<Todo>()), to: goal)
        sheet.close(handingOverTo: host)

        #expect(!host.isPresented)
        #expect(goal.sortedTodos.open.count == 2)
        #expect(!store.context.hasChanges)
    }

    // MARK: Add Task, as its field leaves the screen

    /// Back takes Plan's goals page and its field away, with the line that
    /// would say so: the typed task is kept and the window says it.
    @Test func aTypedTaskThatFailsToSaveAsItsPageClosesStaysAndShowsTheAlert() throws {
        let store = try backlogStore()
        defer { store.remove() }
        let goal = try goal(in: store)
        try store.refuseSaves()

        editing(store.context).addTask(titled: " Glossary ", to: goal)

        #expect(host.isPresented)
        #expect(goal.sortedTodos.open.map(\.title) == ["Glossary"])
        try store.acceptSaves()
        try store.context.save()
        // Every one, not only the goal's: an extra copy can lack its goal.
        let saved = try ModelContext(store.container).fetch(FetchDescriptor<Todo>())
        #expect(saved.filter { $0.title == "Glossary" }.map(\.goal?.id) == [goal.id])
    }

    @Test func aTypedTaskIsAddedAsItsPageCloses() throws {
        let store = try backlogStore()
        defer { store.remove() }
        let goal = try goal(in: store)

        editing(store.context).addTask(titled: "Glossary", to: goal)

        #expect(!host.isPresented)
        #expect(goal.sortedTodos.open.map(\.title) == ["Glossary"])
        #expect(!store.context.hasChanges)
    }

    /// Nothing typed: nothing added or saved, so nothing said.
    @Test func aBlankFieldAddsNothingAsItsPageCloses() throws {
        let store = try backlogStore()
        defer { store.remove() }
        let goal = try goal(in: store)
        try store.refuseSaves()
        host.report()
        host.isPresented = false

        editing(store.context).addTask(titled: "  ", to: goal)
        host.report()

        #expect(!host.isPresented)
        #expect(goal.sortedTodos.open.isEmpty)
        #expect(!store.context.hasChanges)
    }
}

/// A new goal under a parent, whose save fails, as `QuickCaptureTests` has it
/// for a task.
@Suite("Creating a goal that isn't saved")
struct FailedGoalCreationTests {
    /// The sheet keeps what's typed, and nothing half-made shows under the
    /// parent beside it; once saves work there's one goal, not two.
    @Test func aGoalThatWasntSavedDoesntStayUnderItsParent() throws {
        let store = try FaultyStore { $0.insert(Goal(title: "Ship v1", horizon: .project, periodStart: nil)) }
        defer { store.remove() }
        let parent = try #require(try store.fetch(FetchDescriptor<Goal>()).first)
        let week = CalendarDay(.now)
        try store.refuseSaves()

        #expect(throws: (any Error).self) {
            try Goal.create(title: "Outline", horizon: .week, periodStart: week, parent: parent, in: store.context)
        }

        #expect(parent.sortedChildren.isEmpty)
        try store.acceptSaves()
        try Goal.create(title: "Outline", horizon: .week, periodStart: week, parent: parent, in: store.context)
        #expect(parent.sortedChildren.map(\.title) == ["Outline"])
        let saved = try ModelContext(store.container).fetch(FetchDescriptor<Goal>())
        #expect(saved.filter { $0.parent != nil }.map(\.title) == ["Outline"])
    }
}
