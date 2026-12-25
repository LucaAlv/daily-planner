import Foundation
import SwiftData
import Testing

/// A closed goal holds no open work, also when one device closes it while
/// another adds to it: `SyncRepair.moveOpenWorkOffClosedGoals`.
@Suite("Sync repair: closed goals")
struct SyncRepairGoalsTests {
    let store: Store
    var context: ModelContext { store.context }

    init() throws { store = try Store() }

    /// A goal as sync delivers it: already closed, with nothing moved.
    @discardableResult
    func goal(
        _ title: String = "Goal", _ horizon: Horizon = .week, outcome: Goal.Outcome? = nil, parent: Goal? = nil,
        continuing previous: UUID? = nil, createdAt offset: Int = 0
    ) -> Goal {
        let goal = Goal(title: title, horizon: horizon, periodStart: store.today)
        goal.createdAt = store.instant(offset)
        goal.outcome = outcome
        if outcome != nil { goal.closedAt = store.now }
        goal.continuesID = previous
        context.insert(goal)
        goal.parent = parent
        return goal
    }

    func todo(on goal: Goal, done: Bool = false) -> Todo {
        let todo = store.todo()
        todo.goal = goal
        if done { todo.completedAt = store.now }
        return todo
    }

    /// Saves, repairs, and checks that a second run changes nothing.
    @discardableResult
    func repair() throws -> Int {
        try context.save()
        let moved = try SyncRepair.run(in: context).movedOffClosedGoals
        #expect(!context.hasChanges)
        #expect(try SyncRepair.run(in: context) == SyncRepair.Result())
        return moved
    }

    // MARK: Where each outcome sends it

    @Test func achievedSendsOpenWorkToTheParent() throws {
        let project = goal("Project", .project)
        let month = goal("Month", .month, outcome: .achieved, parent: project)
        let open = todo(on: month)
        let finished = todo(on: month, done: true)
        let cancelled = todo(on: month)
        cancelled.cancelledAt = store.now
        let week = goal("Week", parent: month)
        let closedWeek = goal("Closed week", outcome: .achieved, parent: month)

        #expect(try repair() == 2)
        #expect(open.goal === project)
        #expect(week.parent === project)
        // The record of what the month achieved.
        #expect(finished.goal === month && cancelled.goal === month)
        #expect(closedWeek.parent === month)
    }

    @Test func achievedWithoutAParentLeavesNoGoal() throws {
        let open = todo(on: goal(outcome: .achieved))
        #expect(try repair() == 1)
        #expect(open.goal == nil && open.isOpen)
    }

    @Test func returnedSendsOpenWorkToTheParent() throws {
        let month = goal("Month", .month)
        let open = todo(on: goal(outcome: .returned, parent: month))
        #expect(try repair() == 1)
        #expect(open.goal === month)
    }

    @Test func droppedLeavesNoGoalWhateverItWasPartOf() throws {
        let month = goal("Month", .month, outcome: .dropped, parent: goal("Project", .project))
        let open = todo(on: month)
        let week = goal("Week", parent: month)
        #expect(try repair() == 2)
        #expect(open.goal == nil && open.isOpen)
        #expect(week.parent == nil && week.isOpen)
    }

    @Test func continuedSendsOpenWorkToTheContinuation() throws {
        let project = goal("Project", .project)
        let first = goal("November", .month, outcome: .continued, parent: project)
        let second = goal("December", .month, parent: project, continuing: first.id)
        let open = todo(on: first)
        let week = goal("Week", parent: first)
        #expect(try repair() == 2)
        #expect(open.goal === second)
        #expect(week.parent === second)
    }

    @Test func leavesOpenGoalsAlone() throws {
        let month = goal("Month", .month)
        let week = goal(parent: month)
        let open = todo(on: week)
        #expect(try repair() == 0)
        #expect(open.goal === week && week.parent === month)
    }

    // MARK: A trail that isn't all here

    /// The trap: the parent is here and the continuation isn't yet.
    @Test func waitsForAContinuationThatHasNotArrived() throws {
        let month = goal("Month", .month)
        let first = goal(outcome: .continued, parent: month)
        let open = todo(on: first)
        #expect(try repair() == 0)
        #expect(open.goal === first)

        let second = goal(parent: month, continuing: first.id)
        #expect(try repair() == 1)
        #expect(open.goal === second)
    }

    /// Whatever order a chain's goals arrive in, with a repair after each
    /// one, the task ends on the goal that is open.
    @Test(arguments: [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]])
    func theOrderGoalsArriveInMakesNoDifference(order: [Int]) throws {
        let month = goal("Month", .month)
        let ids = [UUID(), UUID(), UUID(), UUID()]
        let first = goal("0", outcome: .continued, parent: month)
        first.id = ids[0]
        let open = todo(on: first)
        for (step, index) in order.enumerated() {
            let last = index == 2
            let next = goal("\(index + 1)", outcome: last ? nil : .continued, parent: month, continuing: ids[index])
            next.id = ids[index + 1]
            try repair()
            #expect(open.goal?.id == ids[step == order.count - 1 ? 3 : 0])
        }
    }

    @Test func waitsForAParentASentBackGoalMustHave() throws {
        let week = goal(outcome: .returned)
        let open = todo(on: week)
        #expect(try repair() == 0)
        #expect(open.goal === week)
        let month = goal("Month", .month)
        week.parent = month
        #expect(try repair() == 1)
        #expect(open.goal === month)
    }

    @Test func anOutcomeFromANewerBuildMovesNothing() throws {
        let month = goal("Month", .month)
        let week = goal(parent: month)
        week.outcomeRaw = "paused"
        let open = todo(on: week)
        // Nor further along a trail this build knows the start of.
        let before = goal(outcome: .continued, parent: month)
        week.continuesID = before.id
        let early = todo(on: before)
        #expect(try repair() == 0)
        #expect(open.goal === week && early.goal === before)
    }

    // MARK: A task opened again

    /// The ways a finished task opens again, each of which leaves its goal.
    enum Reopening: CaseIterable { case reopen, untick, undo }

    func open(_ todo: Todo, by way: Reopening) throws {
        switch way {
        case .reopen:
            try #require(try todo.reopen(today: store.today, in: context) != nil)
        case .untick:
            let block = store.block(todo, day: 0)
            block.markDone(at: store.now)
            block.reopen()
        case .undo:
            try BacklogUndo.complete(todo, BacklogUndo.Occasion(today: store.today, now: store.now)).perform(in: context)
        }
        #expect(todo.isOpen)
    }

    /// Before its goal's continuation arrived: it waits there rather than go
    /// to the parent, and the repair takes it on.
    @Test(arguments: Reopening.allCases)
    func aReopenedTaskWaitsForTheContinuation(way: Reopening) throws {
        let month = goal("Month", .month)
        let first = goal(outcome: .continued, parent: month)
        let task = todo(on: first, done: true)
        try context.save()
        try open(task, by: way)
        #expect(task.goal === first)
        #expect(try repair() == 0)

        let second = goal(parent: month, continuing: first.id)
        #expect(try repair() == 1)
        #expect(task.goal === second)
    }

    /// With the whole trail here it goes at once.
    @Test(arguments: Reopening.allCases)
    func aReopenedTaskGoesOnAtOnceWhenItCan(way: Reopening) throws {
        let month = goal("Month", .month)
        let first = goal(outcome: .continued, parent: month)
        let second = goal(parent: month, continuing: first.id)
        let task = todo(on: first, done: true)
        try context.save()
        try open(task, by: way)
        #expect(task.goal === second)
    }

    @Test func aReopenedTaskStaysOnAGoalThisBuildCannotJudge() throws {
        let week = goal(parent: goal("Month", .month))
        week.outcomeRaw = "paused"
        let task = todo(on: week, done: true)
        try context.save()
        try open(task, by: .reopen)
        #expect(task.goal === week)
    }

    /// Its continuation was deleted, so there's nothing to wait for.
    @Test func aReopenedTaskDoesNotWaitForADeletedContinuation() throws {
        let first = goal(outcome: .continued, parent: goal("Month", .month))
        let second = goal(continuing: first.id)
        let task = todo(on: first, done: true)
        try context.save()
        #expect(try second.delete(now: store.now, in: context) == .deleted)
        try open(task, by: .reopen)
        #expect(task.goal == nil)
    }

    // MARK: Chains

    @Test func followsAChainOfClosedGoalsToTheOpenOne() throws {
        let project = goal("Project", .project)
        let month = goal("Month", .month, outcome: .returned, parent: project)
        let first = goal("First", outcome: .continued, parent: month)
        let second = goal("Second", outcome: .continued, parent: month, continuing: first.id)
        goal("Third", outcome: .achieved, parent: month, continuing: second.id)
        let open = todo(on: first)
        #expect(try repair() == 1)
        #expect(open.goal === project)
    }

    @Test func aLoopLeavesNoGoal() throws {
        let first = goal("First", outcome: .continued)
        let second = goal("Second", outcome: .continued, continuing: first.id)
        first.continuesID = second.id
        let open = todo(on: first)
        let under = goal("Under", parent: second)
        #expect(try repair() == 2)
        #expect(open.goal == nil && under.parent == nil)
    }

    /// A trail that leads back to the sub-goal itself.
    @Test func aGoalNeverBecomesItsOwnParent() throws {
        let child = goal("Child", .month)
        let closed = goal("Closed", .month, outcome: .achieved, parent: child)
        child.parent = closed
        #expect(try repair() == 1)
        #expect(child.parent == nil)
    }

    /// Two devices continued the goal. The open one holds the work, then the
    /// one made first, whichever was inserted first here.
    @Test(arguments: [false, true])
    func twoContinuationsAreTakenInOneOrder(reversed: Bool) throws {
        let first = goal(outcome: .continued)
        let open = todo(on: first)
        let made = [(0, Goal.Outcome.achieved), (1, nil), (2, nil)].map { ($0.0, $0.1 as Goal.Outcome?) }
        for (offset, outcome) in reversed ? made.reversed() : made {
            goal("\(offset)", outcome: outcome, continuing: first.id, createdAt: offset)
        }
        #expect(try repair() == 1)
        #expect(open.goal?.title == "1")
    }

    /// A continuation deleted but not saved yet, as a merge earlier in the
    /// run leaves it, is none, also when it's the only open one.
    @Test func aContinuationBeingDeletedIsSkipped() throws {
        let month = goal("Month", .month)
        let first = goal(outcome: .continued, parent: month)
        let kept = goal("Kept", outcome: .achieved, parent: month, continuing: first.id)
        let going = goal("Going", continuing: first.id)
        try context.save()
        context.delete(going)
        #expect(try first.openWorkEnd(in: context)?.goal === month)
        context.delete(kept)
        #expect(try first.openWorkEnd(in: context) == nil)
    }

    // MARK: A continuation that was deleted

    /// It will never arrive. Deleting it drops the goal before it, so the
    /// task another device added there goes where its tasks went: no goal.
    @Test func aDeletedContinuationIsNotWaitedFor() throws {
        let first = goal(parent: goal("Month", .month))
        guard case .continued(let second) = try first.close(
            .continued, continuingAt: store.day(7), now: store.now, in: context
        ) else {
            Issue.record("Expected a continuation")
            return
        }
        #expect(try second.delete(now: store.now, in: context) == .deleted)
        #expect(first.outcome == .dropped && first.closedAt == store.now)
        #expect(first.isReopenable)

        let late = todo(on: first)
        #expect(try repair() == 1)
        #expect(late.goal == nil && late.isOpen)
    }

    /// Deleted from the middle of a chain, the goal after it continues the
    /// one before it, so a late task still finds the open one.
    @Test func deletingTheMiddleOfAChainJoinsItsEnds() throws {
        let first = goal("First", outcome: .continued)
        let second = goal("Second", outcome: .continued, continuing: first.id)
        let third = goal("Third", continuing: second.id)
        try context.save()
        #expect(try second.delete(now: store.now, in: context) == .deleted)
        #expect(first.outcome == .continued && third.continuesID == first.id)

        let late = todo(on: first)
        #expect(try repair() == 1)
        #expect(late.goal === third)
    }

    @Test func deletingOneOfTwoContinuationsDropsNothing() throws {
        let first = goal("First", outcome: .continued)
        let second = goal("Second", continuing: first.id)
        let twin = goal("Twin", continuing: first.id)
        try context.save()
        #expect(try second.delete(now: store.now, in: context) == .deleted)
        #expect(first.outcome == .continued && twin.continuesID == first.id)
    }

    /// Another copy of the goal, from sync, keeps its place in the chain.
    @Test func deletingACopyLeavesTheChainAlone() throws {
        let first = goal("First", outcome: .continued)
        let second = goal("Second", outcome: .continued, continuing: first.id)
        let copy = goal("Second", outcome: .continued, continuing: first.id)
        copy.id = second.id
        let third = goal("Third", continuing: second.id)
        try context.save()
        #expect(try copy.delete(now: store.now, in: context) == .deleted)
        #expect(first.outcome == .continued && third.continuesID == second.id)
    }

    @Test func deletingAGoalThatContinuesNothingDropsNothing() throws {
        let other = goal("Other", outcome: .continued)
        #expect(try goal().delete(now: store.now, in: context) == .deleted)
        #expect(other.outcome == .continued)
    }

    /// A goal closed another way keeps that outcome.
    @Test func deletingAContinuationLeavesAnotherOutcomeAlone() throws {
        let first = goal(outcome: .achieved)
        let second = goal(continuing: first.id)
        try context.save()
        #expect(try second.delete(now: store.now, in: context) == .deleted)
        #expect(first.outcome == .achieved)
    }

    /// Deleted before the goal it continues arrived: kept as dropped, so the
    /// trail ends there once that goal comes in as continued, and a task
    /// added to it doesn't wait for ever.
    @Test func aContinuationIsKeptWhileTheGoalBeforeItHasNotArrived() throws {
        let previous = UUID()
        let second = goal("Second", continuing: previous)
        let task = todo(on: second)
        try context.save()
        #expect(try second.delete(now: store.now, in: context) == .dropped)
        #expect(second.outcome == .dropped && second.continuesID == previous)
        #expect(task.goal == nil && task.isOpen)

        let first = goal("First", outcome: .continued, parent: goal("Month", .month))
        first.id = previous
        let late = todo(on: first)
        #expect(try repair() == 1)
        #expect(late.goal == nil && late.isOpen)

        // Both are here now, so it can go, and the first can be reopened.
        #expect(try second.delete(now: store.now, in: context) == .deleted)
        #expect(first.outcome == .dropped && first.isReopenable)
    }

    /// The same while the goal before it is here but its Continue isn't: it
    /// still reads as open.
    @Test func aContinuationIsKeptWhileTheContinueHasNotArrived() throws {
        let first = goal("First")
        let second = goal("Second", continuing: first.id)
        try context.save()
        #expect(try second.delete(now: store.now, in: context) == .dropped)

        first.outcome = .continued
        let late = todo(on: first)
        #expect(try repair() == 1)
        #expect(late.goal == nil && late.isOpen)
    }

    /// Already closed, it has nothing to drop and stays as it is until the
    /// goal before it arrives.
    @Test func aClosedContinuationIsNotDeletedBeforeTheGoalItContinues() throws {
        let second = goal("Second", outcome: .achieved, continuing: UUID())
        try context.save()
        #expect(try second.delete(now: store.now, in: context) == .refused)
        #expect(second.outcome == .achieved && !second.isGone)
        #expect(!context.hasChanges)
    }

    // MARK: Closed on one device, continued on another

    /// A goal continued here, whose close on another device synced last: its
    /// outcome is that device's, and the goal that continues it is here.
    func closedElsewhere(
        _ outcome: Goal.Outcome, parent: Goal? = nil
    ) throws -> (goal: Goal, next: Goal) {
        let first = goal(parent: parent)
        guard case .continued(let next) = try first.close(
            .continued, continuingAt: store.day(7), now: store.now, in: context
        ) else { throw CocoaError(.validationMissingMandatoryProperty) }
        first.outcome = outcome
        try context.save()
        return (first, next)
    }

    /// Continued wins, as in a merge of copies: the goal that took over is
    /// there.
    @Test(arguments: [Goal.Outcome.achieved, .returned, .dropped])
    func aClosedGoalWithAContinuationReadsAsContinued(outcome: Goal.Outcome) throws {
        let (first, next) = try closedElsewhere(outcome, parent: goal("Month", .month))
        #expect(first.effectiveOutcome == .continued)
        #expect(first.continuation === next && next.isOpen)
        #expect(!first.isReopenable)
        #expect(try !first.reopen(in: context))
        // Nothing is written, so nothing is left wrong if the continuation goes.
        try repair()
        #expect(first.outcome == outcome)
    }

    /// Whether the goal that took over is still open makes no difference.
    @Test func itStillReadsAsContinuedOnceTheContinuationCloses() throws {
        let (first, next) = try closedElsewhere(.achieved)
        try next.close(.achieved, now: store.now, in: context)
        #expect(first.effectiveOutcome == .continued)
        #expect(next.effectiveOutcome == .achieved)
    }

    @Test(arguments: [Goal.Outcome.achieved, .returned, .dropped])
    func itsOpenWorkGoesToTheContinuation(outcome: Goal.Outcome) throws {
        let month = goal("Month", .month)
        let (first, next) = try closedElsewhere(outcome, parent: month)
        let late = todo(on: first)
        #expect(try repair() == 1)
        #expect(late.goal === next)

        let reopened = todo(on: first)
        reopened.leaveClosedGoal()
        #expect(reopened.goal === next)
    }

    /// Deleting the continuation gives the other device's close back, also
    /// where the goal's record and the deletion arrive apart.
    @Test(arguments: [Goal.Outcome.achieved, .returned, .dropped])
    func withTheContinuationDeletedTheCloseCounts(outcome: Goal.Outcome) throws {
        let (first, next) = try closedElsewhere(outcome, parent: goal("Month", .month))
        try repair()
        // As sync deletes it: without `leaveChain`.
        context.delete(next)
        try context.save()
        #expect(first.effectiveOutcome == outcome)
        #expect(first.isReopenable)
        let late = todo(on: first)
        #expect(try repair() == 1)
        #expect(late.goal === (outcome == .dropped ? nil : first.parent))
    }

    @Test func anAchievedGoalThatWasContinuedIsNotCountedAsAchieved() throws {
        let (first, next) = try closedElsewhere(.achieved)
        let other = goal(outcome: .achieved)
        let continued = Goal.continuedIDs(among: [first, other, next])
        #expect(WeekResult(goals: [first, other], continuedIDs: continued).achieved == 1)
        #expect(WeekResult(history: [first, other], continuedIDs: continued).achieved == 1)
    }

    /// An open goal and an outcome from a newer build are left as they are.
    @Test func onlyAKnownCloseGivesWay() throws {
        let (first, _) = try closedElsewhere(.achieved)
        first.outcomeRaw = nil
        #expect(first.effectiveOutcome == nil && first.isOpen)
        first.outcomeRaw = "fromANewerBuild"
        #expect(first.effectiveOutcome == nil && !first.isOpen)
        let late = todo(on: first)
        #expect(try repair() == 0)
        #expect(late.goal === first)
    }

    // MARK: One set for a list, not a fetch per goal

    /// A list's goals as its `@Query` has them, and the expected outcome as a
    /// literal, so neither form can agree with the other by sharing a mistake.
    /// `listed` stands in for a query array that still holds a deleted goal.
    func expectOutcome(_ goal: Goal, _ expected: Goal.Outcome?, listed: [Goal]? = nil) throws {
        let fetched = try context.fetch(FetchDescriptor<Goal>())
        for list in [fetched, listed ?? fetched] {
            #expect(goal.effectiveOutcome(continuedIDs: Goal.continuedIDs(among: list)) == expected)
        }
        #expect(goal.effectiveOutcome == expected)
    }

    @Test(arguments: [Goal.Outcome.achieved, .returned, .dropped])
    func theSetReadsAContinuedGoalAsContinued(outcome: Goal.Outcome) throws {
        let (first, _) = try closedElsewhere(outcome, parent: goal("Month", .month))
        try expectOutcome(first, .continued)
    }

    @Test(arguments: [Goal.Outcome.achieved, .returned, .dropped])
    func theSetGivesTheCloseBackWithTheContinuationDeleted(outcome: Goal.Outcome) throws {
        let (first, next) = try closedElsewhere(outcome, parent: goal("Month", .month))
        context.delete(next)
        try context.save()
        try expectOutcome(first, outcome)
    }

    /// The query array can still hold a goal sync deleted and nothing has
    /// saved yet; its link must not count, as `continuation` skips it.
    @Test(arguments: [Goal.Outcome.achieved, .returned, .dropped])
    func theSetSkipsAContinuationDeletedButNotSaved(outcome: Goal.Outcome) throws {
        let (first, next) = try closedElsewhere(outcome, parent: goal("Month", .month))
        let listed = try context.fetch(FetchDescriptor<Goal>())
        context.delete(next)
        #expect(next.isDeleted)
        try expectOutcome(first, outcome, listed: listed)
        #expect(listed.contains { $0 === next })
    }

    @Test func theSetKeepsAContinuedGoalContinuedOnceTheContinuationCloses() throws {
        let (first, next) = try closedElsewhere(.achieved)
        try next.close(.achieved, now: store.now, in: context)
        try expectOutcome(first, .continued)
        try expectOutcome(next, .achieved)
    }

    @Test func theSetLeavesAnOpenGoalAndAnUnknownCloseAsTheyAre() throws {
        let (first, _) = try closedElsewhere(.achieved)
        first.outcomeRaw = nil
        try expectOutcome(first, nil)
        first.outcomeRaw = "fromANewerBuild"
        try expectOutcome(first, nil)
    }

    @Test func theSetHoldsOnlyTheIDsContinuedGoalsNameOnce() throws {
        let first = goal("First", outcome: .achieved)
        let open = goal("Open")
        let copy = goal("Copy", continuing: first.id)
        let again = goal("Again", continuing: first.id)
        #expect(Goal.continuedIDs(among: [first, open, copy, again]) == [first.id])
        #expect(Goal.continuedIDs(among: [first, open]).isEmpty)
    }

    // MARK: The run

    @Test func unsavedChangesSkipTheRun() throws {
        let month = goal("Month", .month)
        let week = goal(outcome: .achieved, parent: month)
        let open = todo(on: week)
        try context.save()
        month.title = "Being edited"
        let result = try SyncRepair.run(in: context)
        #expect(result.skipped && !result.changed)
        #expect(open.goal === week)
        #expect(context.hasChanges && month.title == "Being edited")
    }

    /// Two devices repairing the same records, each before it hears from the
    /// other, decide the same.
    @Test func twoDevicesComeToTheSameResult() throws {
        func device(_ order: [Int]) throws -> [String] {
            let store = try Store()
            let ids = (0..<3).map { UUID(uuidString: "00000000-0000-0000-0000-00000000000\($0)")! }
            var goals: [Int: Goal] = [:]
            for index in order {
                let goal = Goal(title: "\(index)", horizon: .week, periodStart: store.today)
                goal.id = ids[index]
                goal.createdAt = store.now
                goal.outcome = index == 0 ? .continued : nil
                goal.continuesID = index == 0 ? nil : ids[0]
                store.context.insert(goal)
                goals[index] = goal
            }
            for _ in 0..<3 { store.todo().goal = goals[0] }
            try store.context.save()
            try SyncRepair.run(in: store.context)
            return try store.fetch(FetchDescriptor<Todo>()).map { $0.goal?.title ?? "none" }
        }
        let first = try device([0, 1, 2])
        #expect(try device([2, 1, 0]) == first)
        #expect(first == ["1", "1", "1"])
    }

    @Test func aFailedSaveMovesNothing() throws {
        let readOnly = try ReadOnlyStore { context in
            let week = Goal(title: "Week", horizon: .week, periodStart: .today())
            week.outcome = .achieved
            context.insert(week)
            let todo = Todo(title: "Task")
            context.insert(todo)
            todo.goal = week
        }
        defer { readOnly.remove() }
        let todo = try #require(try readOnly.fetch(FetchDescriptor<Todo>()).first)
        #expect(throws: (any Error).self) { try SyncRepair.run(in: readOnly.context) }
        // Nothing left pending for the user's next save to carry along.
        #expect(!readOnly.context.hasChanges)
        #expect(todo.goal?.title == "Week")
        let fresh = ModelContext(readOnly.container)
        #expect(try fresh.fetch(FetchDescriptor<Todo>()).first?.goal?.title == "Week")
    }
}
