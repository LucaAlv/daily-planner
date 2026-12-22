import Foundation
import os
import SwiftData
import Testing

/// A goal, task or block deleted while a view, an undo or a delayed action
/// still holds it (`PersistentModel.isGone`), and what a late write then does.
@Suite("Gone models")
struct GoneModelTests {
    let store: Store
    var context: ModelContext { store.context }

    init() throws { store = try Store() }

    /// Who deletes: this context (`SyncRepair`'s merge, another window) or
    /// another one on the store, as an import from iCloud does.
    enum Deleter: CaseIterable { case here, elsewhere }

    func delete<Model: PersistentModel>(_ model: Model, by deleter: Deleter) throws {
        try delete(model, by: deleter, in: context)
    }

    func delete<Model: PersistentModel>(_ model: Model, by deleter: Deleter, in context: ModelContext) throws {
        try context.save()
        switch deleter {
        case .here:
            context.delete(model)
            try context.save()
        case .elsewhere:
            let other = ModelContext(context.container)
            let copy = try #require(other.model(for: model.persistentModelID) as? Model)
            other.delete(copy)
            try other.save()
        }
    }

    func goal(_ horizon: Horizon = .week, parent: Goal? = nil) -> Goal {
        let goal = Goal(title: "Goal", horizon: horizon, periodStart: store.today)
        context.insert(goal)
        goal.parent = parent
        return goal
    }

    // MARK: isGone

    @Test(arguments: Deleter.allCases) func aDeletedModelIsGone(deleter: Deleter) throws {
        let week = goal()
        let todo = store.todo()
        let block = store.block(todo, day: 0)
        try context.save()
        #expect(!week.isGone && !todo.isGone && !block.isGone)
        try delete(week, by: deleter)
        try delete(todo, by: deleter)
        // The task's deletion takes its blocks along.
        #expect(week.isGone && todo.isGone && block.isGone)
    }

    @Test func onlyADeletedModelIsGone() throws {
        let unsaved = goal()
        #expect(!unsaved.isGone)
        try context.save()
        unsaved.title = "Edited"
        #expect(!unsaved.isGone)
        // Deleted, not saved yet.
        context.delete(unsaved)
        #expect(unsaved.isGone)
        #expect(Goal(title: "Never inserted", horizon: .week, periodStart: nil).isGone)
    }

    // MARK: First saved after a failed save

    /// New Template on a store that refuses it: the template the editor
    /// opens on, inserted but not saved.
    func templateNotSaved(in store: InsertRefusingStore) throws -> ChecklistTemplate {
        let template = try #require(NewTemplate.create(
            named: "Trip home", among: [], in: store.context, failures: SaveFailureHost(),
            logger: Logger(subsystem: "de.lucaveh.DailyPlannerTests", category: "GoneModel")
        ))
        try #require(store.context.hasChanges)
        return template
    }

    func count(_ id: PersistentIdentifier, in context: ModelContext) throws -> Int {
        try context.fetchCount(FetchDescriptor<ChecklistTemplate>(predicate: #Predicate { $0.persistentModelID == id }))
    }

    /// The first good save gives a model a new ID, and a fetch or `@Query` on
    /// the old one then finds nothing. So an empty query on an ID kept from
    /// before doesn't mean the model is gone (`WhileStored`); `isGone` tells.
    @Test func aModelFirstSavedAfterAFailedSaveMovesToANewID() throws {
        let store = try InsertRefusingStore(refusing: "ZCHECKLISTTEMPLATE")
        defer { store.remove() }
        let template = try templateNotSaved(in: store)
        let unsaved = template.persistentModelID
        #expect(throws: (any Error).self) { try store.context.save() }
        #expect(template.persistentModelID == unsaved)
        #expect(try count(unsaved, in: store.context) == 1)
        #expect(!template.isGone)

        try store.acceptInserts()
        try store.context.save()

        #expect(template.persistentModelID != unsaved)
        #expect(try count(unsaved, in: store.context) == 0)
        #expect(try count(template.persistentModelID, in: store.context) == 1)
        #expect(!template.isGone)
    }

    @Test(arguments: Deleter.allCases) func aModelFirstSavedAfterAFailedSaveCanStillGo(deleter: Deleter) throws {
        let store = try InsertRefusingStore(refusing: "ZCHECKLISTTEMPLATE")
        defer { store.remove() }
        let template = try templateNotSaved(in: store)
        try store.acceptInserts()
        try store.context.save()
        #expect(!template.isGone)
        try delete(template, by: deleter, in: store.context)
        #expect(template.isGone)
    }

    // MARK: Goals

    /// Held without any value read, as a link to it is: attaching a task to
    /// it, or reading it, would trap.
    @Test func aGoneGoalNeverReadIsSafe() throws {
        try context.save()
        let other = ModelContext(store.container)
        let made = Goal(title: "Goal", horizon: .week, periodStart: store.today)
        other.insert(made)
        try other.save()
        let week = try #require(context.model(for: made.persistentModelID) as? Goal)
        other.delete(made)
        try other.save()

        #expect(week.isGone)
        #expect(try Todo.capture(title: "Typed", goal: week, in: context)?.goal == nil)
        #expect(!store.todo().setGoal(week))
        #expect(try week.close(.achieved, now: store.now, in: context) == .refused)
        #expect(try week.delete(now: store.now, in: context) == .refused)
    }

    /// Continue on a goal that's gone would add it to the store again.
    @Test(arguments: Deleter.allCases) func aGoneGoalIsNotClosed(deleter: Deleter) throws {
        let week = goal()
        try delete(week, by: deleter)
        #expect(try week.close(.continued, continuingAt: store.day(7), now: store.now, in: context) == .refused)
        #expect(try week.delete(now: store.now, in: context) == .refused)
        #expect(try ModelContext(store.container).fetchCount(FetchDescriptor<Goal>()) == 0)
    }

    /// Add Task, and the title typed as the view goes away.
    @Test(arguments: Deleter.allCases) func aTaskForAGoneGoalIsCapturedWithoutOne(deleter: Deleter) throws {
        let week = goal()
        try delete(week, by: deleter)
        let todo = try #require(try Todo.capture(title: "Typed", goal: week, in: context))
        #expect(todo.goal == nil)
        let stored = try ModelContext(store.container).fetch(FetchDescriptor<Todo>())
        #expect(stored.map(\.title) == ["Typed"])
    }

    @Test(arguments: Deleter.allCases) func aTaskDoesNotMoveToAGoneGoal(deleter: Deleter) throws {
        let week = goal()
        let month = goal(.month)
        let todo = store.todo()
        todo.goal = month
        try delete(week, by: deleter)
        #expect(!todo.setGoal(week))
        #expect(todo.goal === month && !context.hasChanges)
        #expect(todo.setGoal(nil))
    }

    // MARK: Tasks

    @Test(arguments: Deleter.allCases) func aGoneTaskTakesNoAction(deleter: Deleter) throws {
        let month = goal(.month)
        let todo = store.todo()
        try delete(todo, by: deleter)
        #expect(try !todo.complete(today: store.today, now: store.now, in: context))
        #expect(try todo.completeUndoably(today: store.today, now: store.now, in: context) == nil)
        #expect(try todo.delete(today: store.today, now: store.now, in: context) == .refused)
        #expect(try todo.deleteUndoably(today: store.today, now: store.now, in: context) == nil)
        #expect(try todo.plan(on: store.today, startMinute: 600, minutes: 30, today: store.today, in: context) == nil)
        #expect(!todo.setGoal(month))
        #expect(!context.hasChanges)
    }

    @Test(arguments: Deleter.allCases) func aGoneTaskIsNotReopened(deleter: Deleter) throws {
        let todo = store.todo()
        todo.completedAt = store.now
        try delete(todo, by: deleter)
        #expect(try todo.reopen(today: store.today, in: context) == nil)
    }

    @Test(arguments: Deleter.allCases) func undoLeavesAGoneTaskDeleted(deleter: Deleter) throws {
        let todo = store.todo()
        try context.save()
        let undo = try #require(try todo.completeUndoably(today: store.today, now: store.now, in: context))
        try delete(todo, by: deleter)
        try undo.perform(in: context)
        #expect(!context.hasChanges)
        #expect(try ModelContext(store.container).fetchCount(FetchDescriptor<Todo>()) == 0)
    }

    /// The task is still there; one of the blocks the Delete closed isn't.
    @Test(arguments: Deleter.allCases) func undoSkipsAGoneBlock(deleter: Deleter) throws {
        let todo = store.todo()
        let gone = store.block(todo, day: -2)
        let kept = store.block(todo, day: -1)
        try context.save()
        let undo = try #require(try todo.deleteUndoably(today: store.today, now: store.now, in: context))
        try delete(gone, by: deleter)
        try undo.perform(in: context)
        #expect(todo.isOpen && kept.isOpen)
        #expect(try ModelContext(store.container).fetchCount(FetchDescriptor<Block>()) == 1)
    }
}
