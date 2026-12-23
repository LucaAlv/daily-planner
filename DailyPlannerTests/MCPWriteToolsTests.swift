#if os(macOS)
import Foundation
import MCP
import SwiftData
import Testing

/// The MCP tools that write, over an in-memory store: what each passes on to
/// `PlannerActions`, and what it refuses before.
@Suite("MCP write tools")
struct MCPWriteToolsTests {
    let read: MCPReadToolsTests
    var store: Store { read.store }
    var planner: PlannerActionsTests { read.planner }

    init() throws {
        read = try MCPReadToolsTests()
    }

    func call(_ name: String, _ arguments: [String: Value]) async throws -> [String: Value] {
        try await read.call(name, arguments)
    }

    func code(_ name: String, _ arguments: [String: Value]) async throws -> String? {
        try await read.refusal(name, arguments).code
    }

    func savedTodo(_ title: String = "Write report", estimate: Int? = 45) throws -> Todo {
        let todo = store.todo(title)
        todo.estimateMinutes = estimate
        try store.context.save()
        return todo
    }

    func savedGoal(_ title: String = "Launch", _ horizon: Horizon = .project) throws -> Goal {
        try #require(try Goal.create(title: title, horizon: horizon, periodStart: nil, in: store.context))
    }

    // MARK: The list

    @Test func listsNineToolsAndNoneThatClosesAGoal() {
        #expect(MCPTools.definitions.map(\.name) == [
            "get_day_plan", "get_backlog", "get_goals", "get_unreviewed_days",
            "add_task", "plan_task", "complete_task", "set_task_goal", "create_goal",
        ])
        #expect(!MCPTools.definitions.contains { $0.name.contains("close") || $0.name.contains("delete") })
    }

    @Test func onlyTheGettersAreReadOnly() {
        for tool in MCPTools.definitions {
            #expect((tool.annotations.readOnlyHint == true) == tool.name.hasPrefix("get_"), "\(tool.name)")
            #expect(tool.annotations.openWorldHint == false, "\(tool.name)")
        }
        let additive = MCPTools.definitions.filter { $0.annotations.destructiveHint == false }.map(\.name)
        #expect(additive == ["add_task", "plan_task", "create_goal"])
    }

    @Test func schemasNameWhatIsRequired() {
        let required = Dictionary(uniqueKeysWithValues: MCPTools.definitions.map {
            ($0.name, $0.inputSchema.objectValue?["required"])
        })
        #expect(required["add_task"] == ["title"])
        #expect(required["plan_task"] == ["task_id"])
        #expect(required["complete_task"] == ["task_id"])
        #expect(required["set_task_goal"] == ["task_id", "goal_id"])
        #expect(required["create_goal"] == ["title", "horizon"])
        #expect(required["get_backlog"] == .some(nil))
    }

    // MARK: Add task

    @Test func addsATask() async throws {
        let goal = try savedGoal()
        let added = try await call("add_task", [
            "title": " Call the bank ", "estimate_minutes": 30, "notes": "About the fee", "goal_id": .string(goal.id.uuidString),
        ])
        let task = try #require(added["task"]?.objectValue)
        #expect(task["title"] == "Call the bank")
        #expect(task["estimate_minutes"] == 30)
        #expect(task["notes"] == "About the fee")
        #expect(task["status"] == "backlog")
        #expect(task["goal"]?.objectValue?["title"] == "Launch")
        #expect(try store.fetch(FetchDescriptor<Todo>()).map(\.id.uuidString) == [task["id"]?.stringValue])
    }

    @Test func aTaskNeedsNoMoreThanATitle() async throws {
        let task = try await call("add_task", ["title": "Groceries", "estimate_minutes": .null, "notes": .null])["task"]?.objectValue
        #expect(task?["estimate_minutes"] == .null)
        #expect(task?["notes"] == "")
        #expect(task?["goal"] == .null)
    }

    /// `PlannerActions` takes any estimate; only the intent's own parameter
    /// has the limit.
    @Test(arguments: [0, -5, 1441, 30.5, "30"] as [Value])
    func anEstimateIsAMinuteToADay(estimate: Value) async throws {
        #expect(try await code("add_task", ["title": "T", "estimate_minutes": estimate]) == "invalid_argument")
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
    }

    @Test(arguments: [1, 1440])
    func theLimitsOfAnEstimateAreInside(estimate: Int) async throws {
        let task = try await call("add_task", ["title": "T", "estimate_minutes": .int(estimate)])["task"]?.objectValue
        #expect(task?["estimate_minutes"] == .int(estimate))
    }

    @Test func aTaskWithoutATitleIsRefused() async throws {
        #expect(try await code("add_task", [:]) == "invalid_argument")
        #expect(try await code("add_task", ["title": .null]) == "invalid_argument")
        #expect(try await code("add_task", ["title": "  "]) == "blank_title")
        #expect(try await code("add_task", ["title": "T", "goal_id": .string(UUID().uuidString)]) == "goal_not_found")
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
    }

    // MARK: Plan task

    @Test func plansOnADayAtAnyTimeForItsEstimate() async throws {
        let todo = try savedTodo()
        let item = try await call("plan_task", ["task_id": .string(todo.id.uuidString), "day": "2026-04-02"])["plan_item"]?.objectValue
        #expect(item?["day"] == "2026-04-02")
        #expect(item?["start"] == .null)
        #expect(item?["minutes"] == 45)
        #expect(item?["outcome"] == "open")
        #expect(item?["task"]?.objectValue?["status"] == "planned")
        #expect(todo.blocks?.map(\.day) == [CalendarDay(year: 2026, month: 4, day: 2)])
    }

    @Test(arguments: [(12, "2026-03-29"), (19, "2026-03-30")])
    func plansForTodayOrOnceTheEveningStartsTomorrow(hour: Int, day: String) async throws {
        planner.fakeNow.date = planner.at(0, hour)
        let todo = try savedTodo()
        let item = try await call("plan_task", ["task_id": .string(todo.id.uuidString)])["plan_item"]?.objectValue
        #expect(item?["day"] == .string(day))
    }

    @Test func plansAtAStartAndMakesTheMinutesTheEstimate() async throws {
        let todo = try savedTodo(estimate: nil)
        let item = try await call("plan_task", [
            "task_id": .string(todo.id.uuidString), "start": "2026-03-30T09:15", "minutes": 25,
        ])["plan_item"]?.objectValue
        #expect(item?["start"] == "2026-03-30T09:15")
        #expect(item?["day"] == "2026-03-30")
        #expect(item?["minutes"] == 25)
        #expect(item?["task"]?.objectValue?["estimate_minutes"] == 25)
    }

    /// Half past midnight belongs to the evening before; the answer says so.
    @Test func aStartAfterMidnightIsOnTheEveningBefore() async throws {
        let todo = try savedTodo()
        let id = Value.string(todo.id.uuidString)
        #expect(try await code("plan_task", ["task_id": id, "day": "2026-03-31", "start": "2026-03-31T00:30"]) == "day_mismatch")
        let item = try await call("plan_task", ["task_id": id, "day": "2026-03-30", "start": "2026-03-31T00:30"])["plan_item"]?.objectValue
        #expect(item?["day"] == "2026-03-30")
        #expect(item?["start"] == "2026-03-31T00:30")
        #expect(todo.blocks?.map(\.startMinute) == [1470])
    }

    @Test func neverMakesALengthUp() async throws {
        let todo = try savedTodo(estimate: nil)
        #expect(try await code("plan_task", ["task_id": .string(todo.id.uuidString)]) == "needs_minutes")
        #expect(todo.blocks?.isEmpty != false)
        #expect(todo.estimateMinutes == nil)
    }

    @Test(arguments: ["2026-03-30", "09:00", "2026-03-30T09:00:00", "2026-03-30T09:00Z", "2026-02-30T09:00"])
    func aBadStartNamesTheForm(start: String) async throws {
        let todo = try savedTodo()
        let refusal = try await read.refusal("plan_task", ["task_id": .string(todo.id.uuidString), "start": .string(start)])
        #expect(refusal.code == "invalid_argument")
        #expect(refusal.message.contains("“start”"))
        #expect(refusal.message.contains("yyyy-mm-ddThh:mm"))
        #expect(todo.blocks?.isEmpty != false)
    }

    @Test(arguments: ["30", 2.5] as [Value])
    func badMinutesNameTheirLimits(minutes: Value) async throws {
        let todo = try savedTodo()
        let refusal = try await read.refusal("plan_task", ["task_id": .string(todo.id.uuidString), "minutes": minutes])
        #expect(refusal.code == "invalid_argument")
        #expect(refusal.message == "“minutes” must be a whole number from 1 to 1440.")
    }

    @Test func planRefusalsComeThroughWithTheirCodes() async throws {
        let todo = try savedTodo()
        let id = Value.string(todo.id.uuidString)
        #expect(try await code("plan_task", [:]) == "invalid_argument")
        #expect(try await code("plan_task", ["task_id": .string(UUID().uuidString)]) == "task_not_found")
        #expect(try await code("plan_task", ["task_id": id, "day": "2026-03-28"]) == "day_over")
        #expect(try await code("plan_task", ["task_id": id, "start": "2026-03-29T09:00"]) == "start_passed")
        #expect(try await code("plan_task", ["task_id": id, "minutes": 0]) == "invalid_minutes")
        _ = try await call("plan_task", ["task_id": id])
        #expect(try await code("plan_task", ["task_id": id]) == "already_planned")
    }

    // MARK: Complete task

    @Test func completesATaskOrTicksItsBlockOff() async throws {
        let backlog = try savedTodo("In the backlog")
        let planned = try savedTodo("On today")
        store.block(planned, day: 0)
        try store.context.save()
        let completed = try await call("complete_task", ["task_id": .string(backlog.id.uuidString)])
        #expect(completed["ticked_on"] == .null)
        #expect(completed["task"]?.objectValue?["status"] == "done")
        #expect(try await call("complete_task", ["task_id": .string(planned.id.uuidString)])["ticked_on"] == "2026-03-29")
        #expect(try await code("complete_task", ["task_id": .string(backlog.id.uuidString)]) == "task_done")
        #expect(try await code("complete_task", ["task_id": .null]) == "invalid_argument")
    }

    // MARK: Set task goal

    @Test func putsATaskUnderAGoalAndTakesItOut() async throws {
        let todo = try savedTodo(), goal = try savedGoal()
        let id = Value.string(todo.id.uuidString)
        let set = try await call("set_task_goal", ["task_id": id, "goal_id": .string(goal.id.uuidString)])
        #expect(set["task"]?.objectValue?["goal"]?.objectValue?["title"] == "Launch")
        #expect(todo.goal === goal)
        let cleared = try await call("set_task_goal", ["task_id": id, "goal_id": .null])
        #expect(cleared["task"]?.objectValue?["goal"] == .null)
        #expect(todo.goal == nil)
    }

    /// Only an explicit null clears a goal: left out or misspelled, it's more
    /// likely a mistake.
    @Test func aMissingGoalDoesNotClearIt() async throws {
        let todo = try savedTodo(), goal = try savedGoal()
        todo.setGoal(goal)
        try store.context.save()
        let id = Value.string(todo.id.uuidString)
        #expect(try await code("set_task_goal", ["task_id": id]) == "invalid_argument")
        #expect(try await code("set_task_goal", ["task_id": id, "goalId": .null]) == "invalid_argument")
        #expect(try await code("set_task_goal", ["task_id": id, "goal_id": ""]) == "invalid_argument")
        #expect(todo.goal === goal)
    }

    // MARK: Create goal

    @Test func createsAGoalForTheCurrentPeriodUnderItsParent() async throws {
        let parent = try savedGoal()
        let goal = try await call("create_goal", [
            "title": "April", "horizon": "month", "day": "2026-04-15", "parent_id": .string(parent.id.uuidString),
        ])["goal"]?.objectValue
        #expect(goal?["period_start"] == "2026-04-01")
        #expect(goal?["period_end"] == "2026-04-30")
        #expect(goal?["parent"]?.objectValue?["title"] == "Launch")
        let current = try await call("create_goal", ["title": "March", "horizon": "month"])["goal"]?.objectValue
        #expect(current?["period_start"] == "2026-03-01")
        let project = try await call("create_goal", ["title": "Drone", "horizon": "project"])["goal"]?.objectValue
        #expect(project?["period_start"] == .null)
    }

    @Test func goalRefusals() async throws {
        #expect(try await code("create_goal", ["title": "T"]) == "invalid_argument")
        #expect(try await code("create_goal", ["horizon": "week"]) == "invalid_argument")
        #expect(try await code("create_goal", ["title": "T", "horizon": "week", "day": "2026-08-01"]) == "period_not_offered")
        // `PlannerActions` would ignore the day.
        #expect(try await code("create_goal", ["title": "T", "horizon": "project", "day": "2026-04-01"]) == "invalid_argument")
        #expect(try store.fetch(FetchDescriptor<Goal>()).isEmpty)
    }

    // MARK: Cancelling

    @Test func aCancelledWriteThrowsRatherThanAnswer() async throws {
        let holding = MCPSignal()
        let actions = planner.actions(isImportHolding: { true }, sleep: {
            await holding.set()
            try await Task.sleep(for: $0 * 1000)
        })
        let tools = MCPTools(actions: actions, clock: planner.clock, settings: { PlannerActionsTests.settings })
        let write = Task { try await tools.call("add_task", ["title": "Late"]) }
        await holding.wait()
        write.cancel()
        await #expect(throws: CancellationError.self) { try await write.value }
        #expect(try store.fetch(FetchDescriptor<Todo>()).isEmpty)
    }
}
#endif
