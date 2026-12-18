import Foundation
import SwiftData
import Testing

/// Siri, Shortcuts and the MCP server while the store can't be opened: every
/// read and write says so, whatever else is wrong with the request, so none
/// reports a success that was never stored.
@Suite("Store unavailable")
struct StoreUnavailableTests {
    /// Stands in for `AppStore.container`: nothing until a retry opens it.
    final class LateStore {
        var context: ModelContext?
    }

    let late = LateStore()
    let clock = DayClock(now: { Date(timeIntervalSince1970: 1_796_900_400) }, notificationCenter: NotificationCenter())

    func actions(
        isImportHolding: @escaping () -> Bool = { false }, sleep: @escaping (Duration) async throws -> Void = { _ in }
    ) -> PlannerActions {
        PlannerActions(
            context: late.context, clock: clock, isImportHolding: isImportHolding, sleep: sleep,
            settings: { PlannerActionsTests.settings }
        )
    }

    private func closing(_ id: UUID) -> ClosePreview {
        ClosePreview(goalID: id, title: "Goal", outcome: .achieved, openTasks: 0, openSubGoals: 0, destination: .noGoal)
    }

    private typealias Call = (PlannerActions) async throws -> Void

    private var writes: [(String, Call)] {
        let id = UUID()
        return [
            ("add task", { _ = try await $0.addTask(title: "Task", estimateMinutes: 30, notes: nil) }),
            ("add task, blank title", { _ = try await $0.addTask(title: " ", estimateMinutes: nil, notes: nil) }),
            ("add task, goal", { _ = try await $0.addTask(title: "Task", estimateMinutes: nil, notes: nil, goalID: id) }),
            ("complete task", { _ = try await $0.completeTask(id: id) }),
            ("set task goal", { _ = try await $0.setTaskGoal(taskID: id, goalID: nil) }),
            ("create goal", { _ = try await $0.createGoal(title: "Goal", horizon: .week, period: nil, parentID: nil) }),
            ("create goal, blank title", { _ = try await $0.createGoal(title: "", horizon: .week, period: nil, parentID: nil) }),
            ("create goal, period not offered", {
                let longAgo = CalendarDay(year: 2020, month: 1, day: 1)
                _ = try await $0.createGoal(title: "Goal", horizon: .week, period: longAgo, parentID: nil)
            }),
            ("close goal", { [closing] in _ = try await $0.closeGoal(closing(id)) }),
            ("plan task", { _ = try await $0.planTask(id: id, on: nil, startMinute: nil, minutes: 30) }),
            ("plan task, no minutes", { _ = try await $0.planTask(id: id, on: nil, startMinute: nil, minutes: nil) }),
            ("plan task, bad minutes", { _ = try await $0.planTask(id: id, on: nil, startMinute: nil, minutes: 0) }),
        ]
    }

    private var reads: [(String, Call)] {
        let id = UUID()
        let now = clock.currentDate
        return [
            ("close preview", { _ = try $0.closePreview(goalID: id, outcome: .achieved) }),
            ("placement", { _ = try $0.placement(day: nil, start: now) }),
            ("placement, nothing given", { _ = try $0.placement(day: nil, start: nil) }),
            ("placement, mismatched", { _ = try $0.placement(day: now.addingTimeInterval(-9 * 86_400), start: now) }),
            ("day plan", { _ = try $0.dayPlan(on: nil) }),
            ("plan items", { _ = try $0.planItems(ids: [id]) }),
            ("plan items, none", { _ = try $0.planItems(ids: []) }),
            ("backlog", { _ = try $0.backlog(limit: nil) }),
            ("backlog of a goal", { _ = try $0.backlog(limit: 5, goalID: id) }),
            ("tasks by id", { _ = try $0.tasks(ids: [id]) }),
            ("tasks by id, none", { _ = try $0.tasks(ids: []) }),
            ("tasks by title", { _ = try $0.tasks(matching: "a") }),
            ("suggested tasks", { _ = try $0.suggestedTasks() }),
            ("goals", { _ = try $0.goals(horizon: nil, includeClosed: true) }),
            ("goals by title", { _ = try $0.goals(matching: "a") }),
            ("goals by id", { _ = try $0.goals(ids: [id]) }),
            ("goals by id, none", { _ = try $0.goals(ids: []) }),
            ("suggested goals", { _ = try $0.suggestedGoals() }),
            ("unreviewed days", { _ = try $0.unreviewedDays() }),
        ]
    }

    @Test func everyReadAndWriteSaysTheStoreIsUnavailable() async {
        let actions = actions()
        for (name, call) in writes + reads {
            await #expect(throws: PlannerError.storeUnavailable, "\(name)") { try await call(actions) }
        }
    }

    /// Nothing is coming from iCloud while the store is closed, so Siri
    /// answers at once.
    @Test func aWriteDoesNotWaitForTheImport() async {
        var sleeps = 0
        let actions = actions(isImportHolding: { true }, sleep: { _ in sleeps += 1 })
        for (name, call) in writes {
            await #expect(throws: PlannerError.storeUnavailable, "\(name)") { try await call(actions) }
        }
        #expect(sleeps == 0)
    }

    /// The actions are registered once, at launch: the same ones work once a
    /// retry has opened the store.
    @Test func theSameActionsStoreATaskOnceTheStoreOpens() async throws {
        let actions = actions()
        await #expect(throws: PlannerError.storeUnavailable) {
            try await actions.addTask(title: "Too early", estimateMinutes: nil, notes: nil)
        }
        let container = try AppSchema.inMemoryContainer()
        late.context = container.mainContext

        let added = try await actions.addTask(title: "Call the bank", estimateMinutes: 15, notes: nil)

        #expect(!container.mainContext.hasChanges)
        #expect(try container.mainContext.fetch(FetchDescriptor<Todo>()).map(\.title) == ["Call the bank"])
        #expect(try actions.tasks(ids: [added.id]) == [added])
    }

    @Test func itSaysToOpenTheApp() {
        #expect(
            String(localized: PlannerError.storeUnavailable.localizedStringResource)
                == "Daily Planner couldn't open your data. Open the app, then try again."
        )
    }
}
