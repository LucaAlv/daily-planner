import Foundation
import SwiftData
import Testing

/// Planning's backlog by goal (`PlanningSections`) over an in-memory store.
/// "Today" is Saturday 21 November 2026 in the machine's calendar, in the
/// goal week of Monday 16 to Sunday 22 November.
@Suite("Planning sections")
struct PlanningSectionsTests {
    let store: Store
    let calendar = Calendar.current
    let today: Date
    let planningDay = PlanningDay.default

    init() throws {
        store = try Store()
        today = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 21))!
    }

    var context: ModelContext { store.context }

    func day(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day))!
    }

    var tomorrow: Date { day(11, 22) }
    var thisWeek: Date { day(11, 16) }
    var nextWeek: Date { day(11, 23) }

    @discardableResult
    func goal(_ title: String, _ horizon: Horizon = .week, start: Date? = nil, parent: Goal? = nil) throws -> Goal {
        let periodStart: Date? = switch horizon {
        case .week: start ?? thisWeek
        case .month: start ?? day(11, 1)
        case .project: nil
        }
        return try #require(
            try Goal.create(title: title, horizon: horizon, periodStart: periodStart, parent: parent, in: context)
        )
    }

    @discardableResult
    func todo(_ title: String, _ sortIndex: Double, in goal: Goal? = nil) -> Todo {
        let todo = store.todo(title, sortIndex: sortIndex)
        todo.goal = goal
        return todo
    }

    @discardableResult
    func plan(_ todo: Todo, on day: Date) -> Block {
        let block = Block(todo: todo, day: day, startMinute: 9 * 60, plannedMinutes: 30)
        context.insert(block)
        return block
    }

    func backlog() throws -> [Todo] {
        Todo.backlog(from: try store.fetch(Todo.openDescriptor), today: today)
    }

    func sections(for day: Date? = nil, planningDay: PlanningDay? = nil) throws -> PlanningSections {
        Todo.planningSections(
            try backlog(), for: day ?? tomorrow, today: today, planningDay: planningDay ?? self.planningDay
        )
    }

    func titles(_ sections: PlanningSections) -> [[String]] {
        sections.goals.map { [$0.goal.title] + $0.todos.map(\.title) }
    }

    // MARK: Order and membership

    @Test func aBacklogWithoutGoalsIsAllEverythingElse() throws {
        todo("B", 2)
        todo("A", 1)
        let sections = try sections()
        #expect(sections.marked.isEmpty)
        #expect(sections.goals.isEmpty)
        #expect(sections.other.map(\.title) == ["A", "B"])
        #expect(sections.count == 2)
    }

    @Test func theWeeksGoalsComeInTheGoalsOrderEachWithItsBacklogTasks() throws {
        let drone = try goal("Drone")
        let taxes = try goal("Taxes")
        // The backlog's order runs against the goals': the goals' wins
        // between sections, the backlog's within one.
        todo("Submit", 1, in: taxes)
        todo("Plain", 2)
        todo("Flight tests", 4, in: drone)
        todo("Solder", 3, in: drone)
        todo("Forms", 5, in: taxes)

        let sections = try sections()
        #expect(titles(sections) == [["Drone", "Solder", "Flight tests"], ["Taxes", "Submit", "Forms"]])
        #expect(sections.other.map(\.title) == ["Plain"])
        #expect(sections.count == 5)
        #expect(!sections.isEmpty)
    }

    @Test func onlyOpenWeeklyGoalsOfThePlannedDaysWeekGetASection() throws {
        let project = try goal("Project", .project)
        let month = try goal("Month", .month, parent: project)
        let week = try goal("Week", parent: month)
        let lastWeek = try goal("Last week", start: day(11, 9))
        let following = try goal("Next week", start: nextWeek)
        let closed = try goal("Closed")
        todo("In the project", 1, in: project)
        todo("In the month", 2, in: month)
        todo("In the week", 3, in: week)
        todo("Left over", 4, in: lastWeek)
        todo("Ahead", 5, in: following)
        // A closed goal holds no open task (`Goal.close`); one synced in
        // anyway gets no section.
        let stray = todo("Stray", 6, in: closed)
        try closed.close(.achieved, now: store.now, in: context)
        stray.goal = closed

        let sections = try sections()
        #expect(titles(sections) == [["Week", "In the week"]])
        #expect(sections.other.map(\.title) == ["In the project", "In the month", "Left over", "Ahead", "Stray"])
    }

    @Test func aTaskMarkedForTheDayIsListedOnceAsMarked() throws {
        let drone = try goal("Drone")
        let taxes = try goal("Taxes")
        let marked = todo("Flight tests", 1, in: drone)
        marked.preferredDay = tomorrow
        todo("Solder", 2, in: drone)
        // Its only backlog task is marked: no section for Taxes.
        let only = todo("Submit", 3, in: taxes)
        only.preferredDay = tomorrow

        let sections = try sections()
        #expect(sections.marked.map(\.title) == ["Flight tests", "Submit"])
        #expect(titles(sections) == [["Drone", "Solder"]])
        #expect(sections.other.isEmpty)
        #expect(sections.count == 3)
    }

    @Test func aGoalWhoseTasksAreAllScheduledOrFinishedHasNoSection() throws {
        let drone = try goal("Drone")
        plan(todo("Flight tests", 1, in: drone), on: tomorrow)
        todo("Solder", 2, in: drone).completedAt = store.now
        try goal("Empty")
        todo("Plain", 3)

        let sections = try sections()
        #expect(sections.goals.isEmpty)
        #expect(sections.other.map(\.title) == ["Plain"])
    }

    // MARK: The heading

    @Test func theHeadingCountsTheGoalsOpenTasksPlannedOnesIncluded() throws {
        let drone = try goal("Build the drone")
        todo("Flight tests", 1, in: drone)
        plan(todo("Landing software", 2, in: drone), on: tomorrow)
        todo("Solder", 3, in: drone).completedAt = store.now
        todo("Paint it", 4, in: drone).cancelledAt = store.now

        let section = try #require(try sections().goals.first)
        #expect(section.todos.map(\.title) == ["Flight tests"])
        #expect(section.left == 2)
        #expect(section.title == "Build the drone · 2 left")
        #expect(section.spokenTitle == "Build the drone, 2 tasks left")
    }

    @Test func oneTaskLeftIsSpokenInTheSingular() throws {
        let taxes = try goal("Taxes")
        todo("Submit", 1, in: taxes)
        let section = try #require(try sections().goals.first)
        #expect(section.title == "Taxes · 1 left")
        #expect(section.spokenTitle == "Taxes, 1 task left")
    }

    // MARK: Which week

    /// Sunday evening plans Monday, the first day of the next goal week.
    @Test func planningTheNextWeeksFirstDayListsThatWeeksGoals() throws {
        let ending = try goal("This week")
        let coming = try goal("Next week", start: nextWeek)
        todo("Old", 1, in: ending)
        todo("New", 2, in: coming)

        #expect(titles(try sections(for: day(11, 22))) == [["This week", "Old"]])
        let monday = try sections(for: nextWeek)
        #expect(titles(monday) == [["Next week", "New"]])
        #expect(monday.other.map(\.title) == ["Old"])
    }

    /// With Wednesday as the planning day the goal week runs Thursday to
    /// Wednesday: a goal set for Monday 16 November is in the week of
    /// Thursday 12 to Wednesday 18.
    @Test func theWeekFollowsThePlanningDay() throws {
        let midweek = PlanningDay(weekday: 4)
        let drone = try goal("Drone")
        todo("Flight tests", 1, in: drone)

        #expect(titles(try sections(for: day(11, 18), planningDay: midweek)) == [["Drone", "Flight tests"]])
        #expect(try sections(for: day(11, 19), planningDay: midweek).goals.isEmpty)
        #expect(titles(try sections(for: day(11, 19))) == [["Drone", "Flight tests"]])
    }

    // MARK: The Timeline's bubble

    @Test func theBubbleListsTasksMarkedForAnyDayFirstThenTheShownDaysGoals() throws {
        let drone = try goal("Drone")
        let coming = try goal("Next week", start: nextWeek)
        let later = todo("Marked for Monday", 1, in: drone)
        later.preferredDay = nextWeek
        let sooner = todo("Marked for tomorrow", 2)
        sooner.preferredDay = tomorrow
        todo("Flight tests", 3, in: drone)
        todo("New", 4, in: coming)
        todo("Plain", 5)

        func bubble(_ day: Date) throws -> PlanningSections {
            Todo.bubbleSections(try backlog(), for: day, today: today, planningDay: planningDay)
        }
        let shownToday = try bubble(today)
        #expect(shownToday.marked.map(\.title) == ["Marked for tomorrow", "Marked for Monday"])
        #expect(titles(shownToday) == [["Drone", "Flight tests"]])
        #expect(shownToday.other.map(\.title) == ["New", "Plain"])
        #expect(shownToday.count == 5)

        let shownMonday = try bubble(nextWeek)
        #expect(shownMonday.marked.map(\.title) == ["Marked for tomorrow", "Marked for Monday"])
        #expect(titles(shownMonday) == [["Next week", "New"]])
        #expect(shownMonday.other.map(\.title) == ["Flight tests", "Plain"])

        // Planning tomorrow leaves Monday's mark for Monday.
        let planned = try sections()
        #expect(planned.marked.map(\.title) == ["Marked for tomorrow"])
        #expect(titles(planned) == [["Drone", "Marked for Monday", "Flight tests"]])
    }
}
