#if DEBUG
import Foundation
import SwiftData

/// The DEBUG `-sampleGoals` launch argument's data, and the previews': goals
/// three levels deep (a project, its month, the month's week) with tasks in
/// every state, a second weekly goal, one achieved this week, one left open
/// from last week, a monthly goal two calendar months ahead, and a history for
/// Earlier: closed weeks, last month and a closed project. For checking the
/// Goals tab on a simulator without typing goals in. The goal ahead is under
/// the Goals tab's Coming Up and, unless the month page shows a month already
/// past, under the month page's Coming Up too (its second or third month).
enum SampleGoals {
    static let launchArgument = "-sampleGoals"

    /// Inserts and saves the samples into a store without goals. They bring
    /// their own tasks, so it works on any store.
    static func insert(now: Date, planningDay: PlanningDay = .default, into context: ModelContext) throws {
        guard try context.fetchCount(FetchDescriptor<Goal>()) == 0 else { return }
        let today = CalendarDay(now)
        let week = GoalPeriod.week(containing: today, planningDay: planningDay)
        let month = GoalPeriod.month(containing: today)
        let lastWeek = week.lowerBound.adding(days: -7)
        let twoWeeksAgo = week.lowerBound.adding(days: -14)
        let lastMonth = month.lowerBound.firstOfMonth(adding: -1)
        let tomorrow = today.next

        var goalIndex = 0.0
        func goal(_ title: String, _ horizon: Horizon, start: CalendarDay? = nil, parent: Goal? = nil) -> Goal {
            let goal = Goal(title: title, horizon: horizon, periodStart: start, sortIndex: goalIndex)
            goalIndex += 1
            context.insert(goal)
            goal.parent = parent
            return goal
        }
        // After the store's own tasks, which keep their order.
        var highest = FetchDescriptor<Todo>(sortBy: [SortDescriptor(\.backlogSortIndex, order: .reverse)])
        highest.fetchLimit = 1
        var todoIndex = try context.fetch(highest).first.map { $0.backlogSortIndex + 1 } ?? 0
        @discardableResult
        func todo(_ title: String, _ minutes: Int?, in goal: Goal, done: Bool = false) -> Todo {
            let todo = Todo(title: title, estimateMinutes: minutes, backlogSortIndex: todoIndex)
            todoIndex += 1
            context.insert(todo)
            todo.goal = goal
            if done { todo.completedAt = now }
            return todo
        }

        let drone = goal("Build the drone", .project)
        let flight = goal("First flight", .month, start: month.lowerBound, parent: drone)
        let airframe = goal("Flight-ready airframe", .week, start: week.lowerBound, parent: flight)
        let taxes = goal("Tax return filed", .week, start: week.lowerBound)
        let passport = goal("Passport renewed", .week, start: week.lowerBound)
        let garage = goal("Garage cleared out", .week, start: lastWeek)
        _ = goal("Fly a 2 km route", .month, start: month.lowerBound.firstOfMonth(adding: 2), parent: drone)

        todo("Order spare propellers", 15, in: drone)
        todo("Register the drone", 30, in: flight)
        todo("Solder the battery pack to the main chip", 60, in: airframe, done: true)
        let landing = todo("Finish the software for automated landing", 120, in: airframe)
        todo("Flight tests", 90, in: airframe)
        context.insert(Block(todo: landing, day: tomorrow, startMinute: 14 * 60, plannedMinutes: 120))

        todo("Collect the receipts", 30, in: taxes, done: true)
        todo("Fill in the forms", 90, in: taxes, done: true)
        todo("Ask about the home office deduction", nil, in: taxes)
        todo("Submit", 15, in: taxes)

        todo("Take the photos", 30, in: passport, done: true)
        todo("Hand in the application", 45, in: passport, done: true)
        passport.outcome = .achieved
        passport.closedAt = now

        todo("Take the old paint to the depot", 45, in: garage)

        // Earlier: what came before.
        func close(_ goal: Goal, _ outcome: Goal.Outcome) {
            goal.outcome = outcome
            goal.closedAt = now
        }
        let garageBefore = goal("Garage cleared out", .week, start: twoWeeksAgo)
        todo("Sell the old bike", 30, in: garageBefore, done: true)
        close(garageBefore, .continued)
        garage.continuesID = garageBefore.id
        let bike = goal("Bike serviced", .week, start: twoWeeksAgo)
        close(bike, .dropped)
        let parts = goal("Parts list complete", .month, start: lastMonth, parent: drone)
        todo("Compare flight controllers", 45, in: parts, done: true)
        close(parts, .achieved)
        let motors = goal("Motors ordered", .week, start: lastWeek, parent: drone)
        todo("Pick the motors", 30, in: motors, done: true)
        todo("Order them", 10, in: motors, done: true)
        close(motors, .achieved)
        let soldering = goal("Learn to solder", .project)
        todo("Practice kit", 60, in: soldering, done: true)
        close(soldering, .achieved)
        try context.save()
    }

    /// An in-memory store holding the samples, for previews.
    static func container() -> ModelContainer {
        let container = try! AppSchema.inMemoryContainer()
        try! insert(now: .now, into: container.mainContext)
        return container
    }
}
#endif
