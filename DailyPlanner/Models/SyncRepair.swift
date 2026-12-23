import Foundation
import os
import SwiftData

/// Puts back six rules that sync between devices can break, since each
/// device writes on its own and CloudKit only merges records:
/// - A dropped task never keeps an open block. One device drops the task
///   while another plans it: the block arrives open on a cancelled task.
///   It's closed as dropped, as the Drop would have done (issue #11).
/// - One block per `id`. Review's Tomorrow on two devices adds the same
///   block (`Block.carryID(from:)`) on each, and duplicate ids would share a
///   review choice and a row. The copy with the smallest `copyID` stays,
///   taking the strongest decision any copy holds (done first: `mergeRank`)
///   and a confirmed time or effort from a copy closed the same way (done,
///   moved or backlog), else, all still open, what the
///   others changed since the carry (`takeEdits`), and the others are
///   deleted. `copyID` never changes, so every device keeps the same copy.
/// - One plan per open task and day. Two devices that plan a task before
///   either hears from the other each add a block with its own `id` (issue
///   #150). Planning (`Todo.plan`) gives a fresh `id` and refuses a task
///   with an open block today or later, so two open plans of an open task
///   on one day can only come from two devices. A plan is any open block
///   that isn't a carry (`Block.carryID(from:)` of another of the task's
///   blocks). The one with the smallest `copyID` stays as it is and the
///   others are deleted. Neither plan happened and open blocks hold no time
///   or effort, so only the deleted plan's start, length and any review
///   choice made for it go. Two with one `copyID` (Undo's restore beside
///   its original) stay: no order every device agrees on. Pairs the
///   app makes on purpose stay: open blocks on different days (a missed
///   block and its replan look the same as two devices planning different
///   days, and the review settles both), a completed task's leftovers, and
///   a carry beside a block that was unticked or reopened, which is also
///   the shape of a carry on one device beside a plan on another. Limits: a
///   tick on a deleted plan, made where the deletion hasn't arrived yet, is
///   lost with it and the task stays completed, as with copies of one `id`;
///   a carry whose source isn't on this device yet counts as a plan; and a
///   plan ticked before the other device's plan arrives completes the task,
///   so the other stays as a leftover to remove.
/// - One goal per `id`. Continue on two devices adds the same goal
///   (`Goal.continuationID(from:)`) on each. The copy made first
///   (`createdAt`, never changed) stays, with every copy's tasks and goals
///   under it. As with blocks it takes the strongest decision any copy holds,
///   else, all still open, what the others changed since (`takeEdits`). One
///   limit: a task added offline to the copy that goes, after another device
///   merged it, loses its goal when that device's deletion arrives. The task
///   itself stays.
/// - A closed goal never keeps open work, whether a merge or another device's
///   edit left it there (`moveOpenWorkOffClosedGoals`).
/// - One checklist template per name (trimmed, in any case). Two devices can
///   each make a "Trip home". The oldest stays, under its own name, and gets
///   the items only the others had, after its own; the others are deleted.
///   Copies made closer than `minimumCopyGap` go by id instead
///   (`ChecklistTemplate.mergeOrder`), since their ids differ. One limit, as
///   with goals: what another device changes offline in a copy that goes,
///   after this device merged it, is lost when the deletion arrives; and
///   that copy's editor here closes, taking an unfinished name or item
///   with it.
///
/// The changes come out the same on every device, so running it on several
/// at once is safe. The app runs it at launch and after store changes.
/// It saves only its own changes: with other unsaved changes in the context
/// it does nothing (`Result.skipped`) and the app runs it after the next
/// save, so neither its save nor a failed save's rollback touches the
/// user's edits.
nonisolated enum SyncRepair {
    struct Result: Equatable {
        var closed = 0
        /// Blocks.
        var merged = 0
        /// Open plans of one open task on one day, deleted into the one with
        /// the smallest `copyID` (`mergeSameDayPlans`).
        var mergedSameDayBlocks = 0
        var mergedGoals = 0
        /// Checklist templates deleted into one of the same name.
        var mergedTemplates = 0
        /// Open tasks and goals taken off a closed goal (`SyncRepairGoals`).
        var movedOffClosedGoals = 0
        /// Not run: the context had unsaved changes.
        var skipped = false
        var changed: Bool {
            closed + merged + mergedSameDayBlocks + mergedGoals + mergedTemplates + movedOffClosedGoals > 0
        }
    }

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "SyncRepair")

    @discardableResult
    static func run(in context: ModelContext) throws -> Result {
        var result = Result()
        guard !context.hasChanges else {
            result.skipped = true
            return result
        }
        // How to undo each task, block and parent a merge moves. `rollback()`
        // leaves those as moved in memory.
        var takeBack: [() -> Void] = []
        // A fetch that fails partway rolls back too, so no half-done repair
        // is left pending for the user's next save to carry along.
        do {
            result.closed = try closeOpenBlocksOfDroppedTasks(in: context)
            result.merged = try mergeDuplicateBlocks(in: context, takeBack: &takeBack)
            // After the same-id merge, so copies of one plan count once.
            result.mergedSameDayBlocks = try mergeSameDayPlans(in: context, takeBack: &takeBack)
            result.mergedGoals = try mergeDuplicateGoals(in: context, takeBack: &takeBack)
            result.mergedTemplates = try mergeSameNamedTemplates(in: context)
            // After the merge: a copy of a closed goal can bring open work.
            result.movedOffClosedGoals = try moveOpenWorkOffClosedGoals(in: context)
            guard result.changed else { return result }
            try context.save()
        } catch {
            // Before it, so putting them back isn't left pending either.
            for undo in takeBack.reversed() { undo() }
            context.rollback()
            refresh(context)
            throw error
        }
        logger.info("Closed \(result.closed, privacy: .public) blocks of dropped tasks, merged \(result.merged, privacy: .public) duplicate blocks, \(result.mergedSameDayBlocks, privacy: .public) same-day plans, \(result.mergedGoals, privacy: .public) duplicate goals and \(result.mergedTemplates, privacy: .public) same-named templates, moved \(result.movedOffClosedGoals, privacy: .public) off closed goals")
        return result
    }

    /// After a rollback, makes everything the repair touches read its stored
    /// values at once, as `DayReview.refresh` does for a failed Finish.
    /// `rollback()` alone isn't enough: it clears `hasChanges`, but until a
    /// fetch the outcomes, times and items still read as merged, and the
    /// user's next save stores the failed repair with it, deletions included.
    /// Each fetch is `try?`, so a failing one can't replace the save error.
    private static func refresh(_ context: ModelContext) {
        _ = try? context.fetch(FetchDescriptor<Block>())
        context.processPendingChanges()
        _ = try? context.fetch(FetchDescriptor<Block>())
        _ = try? context.fetch(FetchDescriptor<Todo>())
        _ = try? context.fetch(FetchDescriptor<Goal>())
        _ = try? context.fetch(FetchDescriptor<ChecklistTemplate>())
    }

    /// Open blocks are few (today, the days ahead, unreviewed days), so
    /// they're fetched and their tasks checked here.
    private static func closeOpenBlocksOfDroppedTasks(in context: ModelContext) throws -> Int {
        let open = try context.fetch(FetchDescriptor<Block>(predicate: #Predicate { $0.outcomeRaw == nil }))
        var closed = 0
        for block in open where block.todo?.cancelledAt != nil {
            block.outcome = .dropped
            block.actualMinutes = nil
            closed += 1
        }
        return closed
    }

    private static func mergeDuplicateBlocks(in context: ModelContext, takeBack: inout [() -> Void]) throws -> Int {
        var light = FetchDescriptor<Block>()
        light.propertiesToFetch = [\.id, \.copyID]
        let byID = Dictionary(grouping: try context.fetch(light), by: \.id).filter { $0.value.count > 1 }
        var merged = 0
        for copies in byID.values {
            let sorted = copies.sorted { $0.copyID.uuidString < $1.copyID.uuidString }
            let keeper = sorted[0]
            // Two copies with one `copyID` (rows from before it existed, or a
            // block Undo put back beside the original, whose deletion is still
            // on its way) give no order every device agrees on, and deleting
            // by a local order could delete both. Never made by a carry, so
            // they stay.
            guard sorted[1].copyID != keeper.copyID else { continue }
            let others = Array(sorted.dropFirst())
            // The strongest decision any copy holds (`mergeRank`), the first
            // in `copyID` order on a tie, so every device picks the same one.
            let topRank = sorted.map(\.mergeRank).max() ?? 0
            let decided = topRank > 0 ? sorted.first { $0.mergeRank == topRank } : nil
            if let decided, decided !== keeper {
                keeper.take(decided)
            } else if keeper.isOpen,
                      let source = keeper.todo?.blocks?.first(where: { Block.carryID(from: $0.id) == keeper.id }) {
                keeper.takeEdits(from: others, carriedFrom: source)
            }
            // Done, moved or sent to the backlog without a time: another copy
            // with the same outcome keeps its confirmed time or effort. A
            // moved copy and a backlog copy don't rescue each other.
            if [.done, .moved, .backlog].contains(keeper.outcome), keeper.actualMinutes == nil,
               let timed = others.first(where: { $0.outcomeRaw == keeper.outcomeRaw && $0.actualMinutes != nil }) {
                keeper.actualMinutes = timed.actualMinutes
            }
            for copy in sorted.dropFirst() {
                if let todo = copy.todo {
                    todo.blocks?.removeAll { $0 === copy }
                    takeBack.append { copy.todo = todo }
                }
                context.delete(copy)
                merged += 1
            }
        }
        return merged
    }

    /// An open task's plans, grouped by day (see the header). Re-checked in
    /// memory: the fetch may still return a block the passes before closed
    /// or deleted.
    private static func mergeSameDayPlans(in context: ModelContext, takeBack: inout [() -> Void]) throws -> Int {
        struct TaskDay: Hashable {
            let todo: ObjectIdentifier
            let dayNumber: Int
        }
        let open = try context.fetch(FetchDescriptor<Block>(predicate: #Predicate { $0.outcomeRaw == nil }))
        var plans: [TaskDay: [Block]] = [:]
        for block in open where block.isOpen && !block.isDeleted {
            // A block whose task hasn't arrived yet waits for it.
            guard let todo = block.todo, todo.isOpen,
                  !(todo.blocks ?? []).contains(where: { Block.carryID(from: $0.id) == block.id })
            else { continue }
            plans[TaskDay(todo: ObjectIdentifier(todo), dayNumber: block.dayNumber), default: []].append(block)
        }
        var merged = 0
        for group in plans.values where group.count > 1 {
            let sorted = group.sorted { $0.copyID.uuidString < $1.copyID.uuidString }
            // As in `mergeDuplicateBlocks`: no order every device agrees on.
            guard sorted[1].copyID != sorted[0].copyID else { continue }
            for plan in sorted.dropFirst() {
                if let todo = plan.todo {
                    todo.blocks?.removeAll { $0 === plan }
                    takeBack.append { plan.todo = todo }
                }
                context.delete(plan)
                merged += 1
            }
        }
        return merged
    }

    /// How far apart two copies must have been made for `createdAt` to
    /// order them the same on every device: sync may round it (CloudKit
    /// keeps milliseconds). Goals whose first two copies are closer stay,
    /// since two devices that order them differently would delete both;
    /// checklist templates that close go by id (`ChecklistTemplate.mergeOrder`).
    static let minimumCopyGap: TimeInterval = 1

    /// The groups of copies, each after the group of the goal it continues:
    /// `takeEdits` compares with that goal, which must be down to one copy
    /// by then or any of them might be the one compared with.
    private static func earliestInChainFirst(_ byID: [UUID: [Goal]]) -> [[Goal]] {
        var left = byID
        var ordered: [[Goal]] = []
        // Taken out before its source is looked up, so a loop in synced data
        // ends.
        func add(_ id: UUID) {
            guard let copies = left.removeValue(forKey: id) else { return }
            if let source = copies.lazy.compactMap(\.continuesID).first { add(source) }
            ordered.append(copies)
        }
        for id in byID.keys { add(id) }
        return ordered
    }

    private static func mergeDuplicateGoals(in context: ModelContext, takeBack: inout [() -> Void]) throws -> Int {
        var light = FetchDescriptor<Goal>()
        light.propertiesToFetch = [\.id, \.createdAt]
        let byID = Dictionary(grouping: try context.fetch(light), by: \.id).filter { $0.value.count > 1 }
        var merged = 0
        for copies in earliestInChainFirst(byID) {
            let sorted = copies.sorted { $0.createdAt < $1.createdAt }
            let keeper = sorted[0]
            let others = Array(sorted.dropFirst())
            guard others[0].createdAt.timeIntervalSince(keeper.createdAt) >= minimumCopyGap else { continue }
            // As for blocks: the strongest decision any copy holds, the
            // first made on a tie.
            let topRank = sorted.map(\.mergeRank).max() ?? 0
            let decided = topRank > 0 ? sorted.first { $0.mergeRank == topRank } : nil
            let ownParent = keeper.parent
            takeBack.append { if keeper.parent !== ownParent { keeper.parent = ownParent } }
            if let decided {
                if decided !== keeper { keeper.take(decided) }
            } else {
                keeper.takeEdits(from: others, continuing: keeper.predecessor)
            }
            for copy in others {
                for todo in copy.todos ?? [] {
                    todo.goal = keeper
                    takeBack.append { todo.goal = copy }
                }
                for child in copy.children ?? [] {
                    child.parent = keeper
                    takeBack.append { child.parent = copy }
                }
                if let parent = copy.parent {
                    copy.parent = nil
                    takeBack.append { copy.parent = parent }
                }
                context.delete(copy)
                merged += 1
            }
        }
        return merged
    }
}

nonisolated extension SyncRepair {
    /// Templates are few, so they're all fetched.
    private static func mergeSameNamedTemplates(in context: ModelContext) throws -> Int {
        let byName = Dictionary(grouping: try context.fetch(FetchDescriptor<ChecklistTemplate>())) {
            ChecklistTitle.key($0.name)
        }
        var merged = 0
        for copies in byName.values where copies.count > 1 {
            let sorted = ChecklistTemplate.mergeOrder(copies)
            let keeper = sorted[0]
            var items = keeper.items
            var present = Set(items.map(ChecklistTitle.key))
            for copy in sorted.dropFirst() {
                items += copy.items.filter { present.insert(ChecklistTitle.key($0)).inserted }
                context.delete(copy)
                merged += 1
            }
            if items != keeper.items { keeper.items = items }
        }
        return merged
    }
}

private extension Goal {
    /// How strongly a copy's state wins a merge, as `Block.mergeRank`: any
    /// decision beats open, achieved beats sent back, which beats dropped.
    /// Continued beats them all, since the goal that took over is there and
    /// holds the work: any other outcome would leave it open behind a goal
    /// that says it's finished. An outcome from a newer build beats all.
    var mergeRank: Int {
        guard let outcomeRaw else { return 0 }
        return switch Outcome(rawValue: outcomeRaw) {
        case .dropped: 1
        case .returned: 2
        case .achieved: 3
        case .continued: 4
        case nil: 5
        }
    }

    /// A copy's decision, for a merge into a copy without it. A missing
    /// parent isn't taken: it may only not be on this device yet.
    func take(_ other: Goal) {
        title = other.title
        notes = other.notes
        horizonRaw = other.horizonRaw
        periodStartNumber = other.periodStartNumber
        sortIndex = other.sortIndex
        outcomeRaw = other.outcomeRaw
        closedAt = other.closedAt
        if let parent = other.parent { self.parent = parent }
    }

    /// For a merge of open copies: what another copy changed since the goal
    /// was continued, so a rename on the copy that goes isn't lost. A field
    /// this copy still has as continued (from `source`) takes the first other
    /// copy's changed value. Copies continued into different periods end in
    /// the later one, the last one it was planned for. Without the source on
    /// this device, only the period is taken.
    func takeEdits(from others: [Goal], continuing source: Goal?) {
        if let own = periodStartNumber, let latest = others.compactMap(\.periodStartNumber).max(), latest > own {
            periodStartNumber = latest
        }
        guard let source else { return }
        if title == source.title, let edited = others.first(where: { $0.title != source.title }) {
            title = edited.title
        }
        if notes == source.notes, let edited = others.first(where: { $0.notes != source.notes }) {
            notes = edited.notes
        }
        if sortIndex == source.sortIndex, let edited = others.first(where: { $0.sortIndex != source.sortIndex }) {
            sortIndex = edited.sortIndex
        }
        // By id, which copies of one parent share. A missing one isn't
        // taken, as in `take`.
        if parent?.id == source.parent?.id,
           let moved = others.first(where: { $0.parent != nil && $0.parent?.id != source.parent?.id }) {
            parent = moved.parent
        }
    }
}

private extension Block {
    /// How strongly a copy's state wins a merge: a tick beats a carry or a
    /// return to the backlog, which beat a Drop, and any decision beats open.
    /// Done wins so a confirmed tick and its time aren't lost to a copy
    /// that happens to sort first. An outcome from a newer build beats all
    /// of them: this build can't judge it, so it's kept, never overwritten.
    var mergeRank: Int {
        guard let outcomeRaw else { return 0 }
        return switch Outcome(rawValue: outcomeRaw) {
        case .dropped: 1
        case .moved, .backlog: 2
        case .done: 3
        case nil: 4
        }
    }

    /// A copy's review decision, for a merge into a copy without it.
    func take(_ other: Block) {
        day = other.day
        startMinute = other.startMinute
        plannedMinutes = other.plannedMinutes
        outcomeRaw = other.outcomeRaw
        actualMinutes = other.actualMinutes
        completedAt = other.completedAt
        movedTo = other.movedTo
    }

    /// For a merge of open copies: what another copy changed since the
    /// carry, so a reschedule made on the copy that goes isn't lost. A field
    /// this copy still has as carried (from `source`) takes the first other
    /// copy's changed value. The day follows the source's `movedTo`, which
    /// its Review row names: two devices may have carried to different days
    /// (one before the evening start, one after), and the last to sync set
    /// the label.
    func takeEdits(from others: [Block], carriedFrom source: Block) {
        if startMinute == source.startMinute,
           let edited = others.first(where: { $0.startMinute != source.startMinute }) {
            startMinute = edited.startMinute
        }
        if plannedMinutes == source.plannedMinutes,
           let edited = others.first(where: { $0.plannedMinutes != source.plannedMinutes }) {
            plannedMinutes = edited.plannedMinutes
        }
        if let label = source.movedTo, day != label, others.contains(where: { $0.day == label }) {
            day = label
        }
    }
}
