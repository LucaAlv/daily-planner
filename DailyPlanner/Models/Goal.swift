import Foundation
import SwiftData

/// An outcome to reach within a horizon, holding the tasks that get it there:
/// a week's goal, a month's goal, or a project with no period. Goals nest: a
/// weekly goal can sit under a monthly goal or a project, a monthly goal
/// under a project.
///
/// A goal that isn't finished in its period is closed as continued and a new
/// goal for the next period takes its open tasks (`close`), so a past week
/// keeps what it achieved. It's the reasoning behind `Block`, one level up.
@Model
final class Goal {
    var id: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    /// Raw `Horizon`. A literal, as the model macro wants for a default.
    var horizonRaw: String = "week"
    /// The first day of the goal's week or month, as a `CalendarDay` number;
    /// nil for a project. Read through `period`, which finds the period
    /// holding that day, so a planning day changed since doesn't orphan the
    /// goal.
    var periodStartNumber: Int?
    var sortIndex: Double = 0
    var createdAt: Date = Date.now
    /// Raw `Outcome`; nil while the goal is open.
    var outcomeRaw: String?
    var closedAt: Date?
    /// The goal this one continues. An id rather than a second relationship
    /// to `Goal` beside `parent`; only history reads it.
    var continuesID: UUID?

    var parent: Goal?

    @Relationship(deleteRule: .nullify, inverse: \Goal.parent)
    var children: [Goal]? = []

    @Relationship(deleteRule: .nullify, inverse: \Todo.goal)
    var todos: [Todo]? = []

    /// The id of the goal Continue adds for `source`: derived from its id, so
    /// two devices continuing the same goal add the same goal, which
    /// `SyncRepair` then merges, instead of listing it twice.
    nonisolated static func continuationID(from source: UUID) -> UUID {
        UUID(derivedFrom: "continue:\(source.uuidString)")
    }

    /// `periodStart` is the period's first day; ignored for a project.
    init(title: String, horizon: Horizon, periodStart: CalendarDay?, sortIndex: Double = 0) {
        self.title = title
        horizonRaw = horizon.rawValue
        periodStartNumber = horizon == .project ? nil : periodStart?.number
        self.sortIndex = sortIndex
    }

    /// See `periodStartNumber`.
    var periodStart: CalendarDay? {
        get { periodStartNumber.map(CalendarDay.init(number:)) }
        set { periodStartNumber = newValue?.number }
    }

    enum Outcome: String, CaseIterable, Sendable {
        /// Reached.
        case achieved
        /// Not finished: a new goal for the next period took the open tasks.
        case continued
        /// Not finished: the open tasks went back to the parent.
        case returned
        /// Given up. Its open tasks stay, without a goal.
        case dropped
    }

    /// An unknown horizon (synced from a newer version) reads as a project,
    /// which has no period to get wrong.
    var horizon: Horizon { Horizon(rawValue: horizonRaw) ?? .project }

    /// As stored: the close that synced last. How the goal ended is
    /// `effectiveOutcome`.
    var outcome: Outcome? {
        get { outcomeRaw.flatMap(Outcome.init(rawValue:)) }
        set { outcomeRaw = newValue?.rawValue }
    }

    /// How the goal ended: its outcome, or continued while a goal continues
    /// it. Closed one way on one device and continued on another, the close
    /// that synced last is the stored one, and the goal that took over is
    /// there either way. Worked out when read rather than written by
    /// `SyncRepair`, so deleting that goal, here or on a device not heard from
    /// yet, can't leave this one continued with no goal continuing it.
    /// Fetches for a closed goal, so it's for one goal. A list uses
    /// `effectiveOutcome(continuedIDs:)`. Nil while open, and for an outcome
    /// this build doesn't know.
    var effectiveOutcome: Outcome? {
        resolved(continued: continuation != nil)
    }

    /// `effectiveOutcome` for a list: `continuedIDs` is `continuedIDs(among:)`
    /// of the goals the list shows, so no goal in it costs a fetch.
    func effectiveOutcome(continuedIDs: Set<UUID>) -> Outcome? {
        resolved(continued: continuedIDs.contains(id))
    }

    /// The ids some goal continues. Skips a goal deleted but not saved yet,
    /// as `continuation` does: a copy `SyncRepair` removed is still in a
    /// query's array until the save, and it must not keep a goal continued.
    static func continuedIDs(among goals: [Goal]) -> Set<UUID> {
        Set(goals.lazy.filter { !$0.isDeleted }.compactMap(\.continuesID))
    }

    /// The one rule behind both forms. `continued` is only read for a closed
    /// goal that isn't continued, so the fetch of the property is skipped for
    /// the rest.
    private func resolved(continued: @autoclosure () -> Bool) -> Outcome? {
        guard let outcome, outcome != .continued, continued() else { return outcome }
        return .continued
    }

    /// No outcome yet. Checks the raw value, so an outcome this build doesn't
    /// know still counts as closed (`Block.isOpen`).
    var isOpen: Bool { outcomeRaw == nil }

    /// The one order for goals: by index, then creation, then id.
    static func isInOrder(_ lhs: Goal, _ rhs: Goal) -> Bool {
        (lhs.sortIndex, lhs.createdAt, lhs.id) < (rhs.sortIndex, rhs.createdAt, rhs.id)
    }
}

// MARK: - Period

extension Goal {
    /// Where a goal's period lies relative to today.
    enum Timing: Equatable, Sendable {
        case past, current, upcoming
    }

    /// The goal week or month this goal belongs to; nil for a project. Found
    /// from the day `periodStart` holds, so a goal set for Monday 16 November
    /// is that Monday's wherever the device has gone since, and a planning
    /// day changed since still finds a period.
    func period(planningDay: PlanningDay) -> Range<CalendarDay>? {
        guard let periodStart else { return nil }
        return GoalPeriod.period(of: horizon, containing: periodStart, planningDay: planningDay)
    }

    /// Nil for a project.
    func timing(today: CalendarDay, planningDay: PlanningDay) -> Timing? {
        guard let period = period(planningDay: planningDay) else { return nil }
        if period.contains(today) { return .current }
        return period.upperBound <= today ? .past : .upcoming
    }

    /// Where Continue sends this goal: the period after its own, or the one
    /// holding `today` when that is later, so a goal left open for three
    /// weeks continues into this week, not into one already gone. Nil for a
    /// project.
    func continuationStart(today: CalendarDay, planningDay: PlanningDay) -> CalendarDay? {
        guard let own = period(planningDay: planningDay),
              let next = GoalPeriod.next(after: own, horizon: horizon, planningDay: planningDay),
              let current = GoalPeriod.period(of: horizon, containing: today, planningDay: planningDay)
        else { return nil }
        return max(next.lowerBound, current.lowerBound)
    }
}

// MARK: - Progress

/// How far a goal is: its finished tasks out of all that count. Cancelled
/// tasks count neither way.
nonisolated struct GoalProgress: Equatable, Sendable {
    var done = 0
    var total = 0

    var open: Int { total - done }
    var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }

    /// "1 of 3", or "No tasks".
    var label: String { total == 0 ? "No tasks" : "\(done) of \(total)" }

    /// "1 of 3 tasks done", or "No tasks".
    var spoken: String { total == 0 ? "No tasks" : "\(done) of \(total) \(total == 1 ? "task" : "tasks") done" }
}

extension Goal {
    /// This goal and every goal under it. A goal reached twice (a loop in
    /// synced data) is taken once.
    var family: [Goal] {
        var seen: Set<UUID> = []
        var result: [Goal] = []
        var queue = [self]
        while let goal = queue.popLast() {
            guard seen.insert(goal.id).inserted else { continue }
            result.append(goal)
            queue.append(contentsOf: goal.children ?? [])
        }
        return result
    }

    /// The tasks of this goal and of every goal under it, so a month's
    /// progress includes its weeks'.
    var progress: GoalProgress {
        var progress = GoalProgress()
        for todo in family.flatMap({ $0.todos ?? [] }) where todo.cancelledAt == nil {
            progress.total += 1
            if todo.completedAt != nil { progress.done += 1 }
        }
        return progress
    }

    /// Its own tasks in backlog order, cancelled ones left out: open first,
    /// then done, latest first.
    var sortedTodos: (open: [Todo], done: [Todo]) {
        let todos = (todos ?? []).filter { $0.cancelledAt == nil }
        let open = todos.filter(\.isOpen).sorted(by: Todo.isInBacklogOrder)
        let done = todos.filter { !$0.isOpen }
            .sorted { ($0.completedAt ?? .distantPast, $0.id) > ($1.completedAt ?? .distantPast, $1.id) }
        return (open, done)
    }

    var sortedChildren: [Goal] { (children ?? []).sorted(by: Goal.isInOrder) }
}

// MARK: - Create and edit

extension Goal {
    /// Creates and saves a goal after every existing one. Returns nil (and
    /// changes nothing) when the title is blank after trimming. A parent that
    /// can't be one (`accepts`) is left out. If the save fails the goal is
    /// removed from the context again and the error is rethrown, as
    /// `Todo.capture` does.
    @discardableResult
    static func create(
        title rawTitle: String, horizon: Horizon, periodStart: CalendarDay?, parent: Goal? = nil,
        in context: ModelContext
    ) throws -> Goal? {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        var highest = FetchDescriptor<Goal>(sortBy: [SortDescriptor(\.sortIndex, order: .reverse)])
        highest.fetchLimit = 1
        let sortIndex = try context.fetch(highest).first.map { $0.sortIndex + 1 } ?? 0

        let goal = Goal(title: title, horizon: horizon, periodStart: periodStart, sortIndex: sortIndex)
        context.insert(goal)
        if let parent, goal.accepts(parent: parent) { goal.parent = parent }
        do {
            try context.save()
        } catch {
            // Out of the parent too, as in `Todo.capture`.
            goal.parent?.children?.removeAll { $0 === goal }
            context.delete(goal)
            throw error
        }
        return goal
    }

    /// Sets the trimmed title. A blank title changes nothing and returns
    /// false, so the caller can show the old title again.
    @discardableResult
    func rename(to rawTitle: String) -> Bool {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        if title != self.title { self.title = title }
        return true
    }

    /// An open goal of a longer horizon. The horizon rule alone keeps the
    /// tree free of loops: nothing under this goal outranks it.
    func accepts(parent candidate: Goal) -> Bool {
        candidate !== self && candidate.isOpen && candidate.horizon.outranks(horizon)
    }

    /// Moves the goal under `new`, or to the top with nil. Returns false and
    /// changes nothing for a parent it can't have.
    @discardableResult
    func setParent(_ new: Goal?) -> Bool {
        if let new, !accepts(parent: new) { return false }
        if parent !== new { parent = new }
        return true
    }

    /// The goals `horizon` can sit under: open ones of a longer horizon,
    /// months before projects, each in the goals' order.
    static func parentCandidates(for horizon: Horizon, from goals: [Goal]) -> [Goal] {
        goals
            .filter { $0.isOpen && $0.horizon.outranks(horizon) }
            .sorted { lhs, rhs in
                if lhs.horizon != rhs.horizon { return rhs.horizon.outranks(lhs.horizon) }
                return isInOrder(lhs, rhs)
            }
    }

    /// The goals a goal of `horizon` for `period` can sit under: as
    /// `parentCandidates(for:from:)`, without the ones whose own period
    /// starts after `period` ends, so a weekly goal isn't offered a month
    /// still to come. Nil (a project) leaves none out.
    static func parentCandidates(
        for horizon: Horizon, period: Range<CalendarDay>?, from goals: [Goal], planningDay: PlanningDay
    ) -> [Goal] {
        let candidates = parentCandidates(for: horizon, from: goals)
        guard let period else { return candidates }
        return candidates.filter { goal in
            guard let own = goal.period(planningDay: planningDay) else { return true }
            return own.lowerBound < period.upperBound
        }
    }
}

// MARK: - Close

extension Goal {
    /// What `close` did.
    enum Closing: Equatable {
        /// Nothing changed: already closed, or the outcome doesn't fit (Back
        /// to the parent without one, Continue on a project).
        case refused
        case closed
        /// Closed as continued; this goal took over.
        case continued(Goal)
    }

    /// Closes the goal with `outcome`. A closed goal holds only finished
    /// tasks, so its open tasks and open sub-goals move:
    ///
    /// - **achieved:** to the parent, or to no goal without one.
    /// - **continued:** to a new goal of the same title, horizon and parent
    ///   whose period starts at `nextStart` (`continuationStart`).
    /// - **returned:** to the parent.
    /// - **dropped:** to no goal. The tasks themselves stay open: dropping a
    ///   goal never cancels one.
    ///
    /// Finished tasks and closed sub-goals stay, as the record of what the
    /// period achieved. Saves; on failure the error is rethrown with the
    /// change still pending in memory, as `Todo.complete` leaves its own.
    @discardableResult
    func close(
        _ outcome: Outcome, continuingAt nextStart: CalendarDay? = nil, now: Date, in context: ModelContext
    ) throws -> Closing {
        let result = markClosed(outcome, continuingAt: nextStart, now: now, in: context)
        if result != .refused { try context.save() }
        return result
    }

    /// `close` without the save, for closing several goals in one
    /// (`WeeklySession.close`).
    func markClosed(
        _ outcome: Outcome, continuingAt nextStart: CalendarDay? = nil, now: Date, in context: ModelContext
    ) -> Closing {
        // Deleted elsewhere under an open detail: Continue would bring it
        // back as a goal of its own.
        guard !isGone, isOpen else { return .refused }
        var successor: Goal?
        let destination: Goal?
        switch outcome {
        case .achieved:
            destination = parent
        case .returned:
            guard let parent else { return .refused }
            destination = parent
        case .dropped:
            destination = nil
        case .continued:
            guard horizon != .project, let nextStart else { return .refused }
            let next = Goal(title: title, horizon: horizon, periodStart: nextStart, sortIndex: sortIndex)
            next.notes = notes
            // A goal continues once, so the derived id is free, or an open
            // copy another device added has it and the two merge. Closed, it
            // would take this one's tasks in that merge: it keeps its own id.
            // (Continued on one device, closed and reopened on a second before
            // the continuation arrived there.)
            if continuation?.isOpen != false { next.id = Self.continuationID(from: id) }
            next.continuesID = id
            context.insert(next)
            next.parent = parent
            successor = next
            destination = next
        }
        for todo in todos ?? [] where todo.isOpen { todo.goal = destination }
        for child in children ?? [] where child.isOpen { child.parent = destination }
        self.outcome = outcome
        closedAt = now
        return successor.map(Closing.continued) ?? .closed
    }

    /// Whether Reopen applies: closed, and not continued, since the goal
    /// that took over is the open one now.
    var isReopenable: Bool { !isOpen && effectiveOutcome != .continued }

    /// Opens a closed goal again, for an outcome picked by mistake. The tasks
    /// that left it stay where they went. Returns false and changes nothing
    /// unless `isReopenable`. Saves, and fails as `close` does.
    @discardableResult
    func reopen(in context: ModelContext) throws -> Bool {
        guard isReopenable else { return false }
        outcomeRaw = nil
        closedAt = nil
        try context.save()
        return true
    }

    /// What `delete(now:in:)` did.
    enum Deletion: Equatable {
        /// Nothing was achieved under it: the goal is gone from the store,
        /// and its tasks have no goal.
        case deleted
        /// It has finished tasks or sub-goals, so it was dropped instead and
        /// past weeks keep their record, as `Todo.delete` cancels a planned
        /// task. Or a goal still to come from sync needs it
        /// (`endsAnUnseenTrail`).
        case dropped
        /// Already closed, and kept for either reason: nothing changed.
        case refused
    }

    /// Something was achieved or planned under it: a finished task, or a
    /// sub-goal. Such a goal is dropped, never deleted.
    var hasRecord: Bool {
        (todos ?? []).contains { $0.completedAt != nil } || !(children ?? []).isEmpty
    }

    /// Removes a goal that holds no record (`hasRecord`) and that no goal
    /// still to come needs (`endsAnUnseenTrail`). Any other open goal is
    /// dropped instead. Saves, and fails as `close` does.
    @discardableResult
    func delete(now: Date, in context: ModelContext) throws -> Deletion {
        guard !isGone else { return .refused }
        if !hasRecord, try !endsAnUnseenTrail(in: context) {
            for todo in todos ?? [] { todo.goal = nil }
            try leaveChain(in: context)
            context.delete(self)
            try context.save()
            return .deleted
        }
        guard isOpen else { return .refused }
        return try close(.dropped, now: now, in: context) == .closed ? .dropped : .refused
    }

    /// Whether this is the last goal of a chain whose goal before it isn't
    /// here yet, or is but still reads as open, its Continue on its way.
    /// Deleting it would leave nothing to drop that goal by when it comes in
    /// as continued, and it would wait for ever for a goal to continue it.
    /// Kept as dropped, this one ends its trail.
    private func endsAnUnseenTrail(in context: ModelContext) throws -> Bool {
        guard let previous = continuesID, try isOnlyCopy(in: context), try continuations(of: id, in: context).isEmpty,
              try continuations(of: previous, in: context).allSatisfy({ $0 === self })
        else { return false }
        return try context.fetch(FetchDescriptor<Goal>(predicate: #Predicate { $0.id == previous })).allSatisfy(\.isOpen)
    }

    /// Before this goal is deleted: the goals that continue it continue the
    /// one before it instead. With none, the one before was given up after
    /// all, so it's dropped, as this goal's tasks end up without a goal. A
    /// goal that reads as continued then always has the goal that continued
    /// it, in the store or on its way here, which is what `SyncRepair` waits
    /// for. Doesn't save.
    private func leaveChain(in context: ModelContext) throws {
        // Another copy of this goal (from sync) keeps its place.
        guard try isOnlyCopy(in: context) else { return }
        let next = try continuations(of: id, in: context)
        for goal in next where goal !== self { goal.continuesID = continuesID }
        guard next.isEmpty, let previous = continuesID,
              try continuations(of: previous, in: context).allSatisfy({ $0 === self })
        else { return }
        for goal in try context.fetch(FetchDescriptor<Goal>(predicate: #Predicate { $0.id == previous }))
        where goal.outcome == .continued {
            goal.outcome = .dropped
        }
    }

    private func isOnlyCopy(in context: ModelContext) throws -> Bool {
        let own = id
        return try context.fetchCount(FetchDescriptor<Goal>(predicate: #Predicate { $0.id == own })) < 2
    }

    /// The goals that continue the goal with `id`.
    private func continuations(of id: UUID, in context: ModelContext) throws -> [Goal] {
        let link: UUID? = id
        return try context.fetch(FetchDescriptor<Goal>(predicate: #Predicate { $0.continuesID == link }))
    }
}

// MARK: - The Goals list

/// The Goals tab's sections, from every goal in the store. Each list is in
/// the goals' order, open goals before closed ones.
struct GoalList {
    /// Open goals whose week or month has passed: still to be closed.
    var overdue: [Goal] = []
    /// The current goal week's goals, closed ones included, so a week shows
    /// what it already achieved.
    var thisWeek: [Goal] = []
    var thisMonth: [Goal] = []
    /// Open goals of a week or month still to come, by the start of their
    /// period, a week before a month starting the same day.
    var upcoming: [Goal] = []
    /// Open projects.
    var projects: [Goal] = []

    var isEmpty: Bool {
        overdue.isEmpty && thisWeek.isEmpty && thisMonth.isEmpty && upcoming.isEmpty && projects.isEmpty
    }

    init(goals: [Goal], today: CalendarDay, planningDay: PlanningDay) {
        let ordered = goals.sorted { lhs, rhs in
            if lhs.isOpen != rhs.isOpen { return lhs.isOpen }
            return Goal.isInOrder(lhs, rhs)
        }
        for goal in ordered {
            switch goal.timing(today: today, planningDay: planningDay) {
            case nil:
                if goal.isOpen { projects.append(goal) }
            case .current:
                if goal.horizon == .week { thisWeek.append(goal) } else { thisMonth.append(goal) }
            case .past:
                if goal.isOpen { overdue.append(goal) }
            case .upcoming:
                if goal.isOpen { upcoming.append(goal) }
            }
        }
        // In time order: New Goal reaches the month after next, so the goals
        // set ahead span several weeks and months.
        upcoming = upcoming
            .map { (goal: $0, start: $0.period(planningDay: planningDay)?.lowerBound) }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start, let l = lhs.start, let r = rhs.start { return l < r }
                if lhs.goal.horizon != rhs.goal.horizon { return rhs.goal.horizon.outranks(lhs.goal.horizon) }
                return Goal.isInOrder(lhs.goal, rhs.goal)
            }
            .map(\.goal)
    }
}

// MARK: - Tasks

extension Todo {
    /// Where a task stands, for a goal's list of its tasks.
    enum Standing: Equatable, Sendable {
        case done
        case cancelled
        /// Its first open block from today on: the day, and the start minute
        /// unless it's an anytime block.
        case planned(day: CalendarDay, startMinute: Int?)
        case backlog
    }

    func standing(today: CalendarDay) -> Standing {
        if cancelledAt != nil { return .cancelled }
        if completedAt != nil { return .done }
        let next = (blocks ?? [])
            .filter { $0.isOpen && $0.day >= today }
            .min { ($0.day, $0.startMinute ?? -1) < ($1.day, $1.startMinute ?? -1) }
        guard let next else { return .backlog }
        return .planned(day: next.day, startMinute: next.startMinute)
    }

    /// For a task that is open again (reopened, a block unticked, a Complete
    /// or Delete undone): a closed goal holds only finished tasks, so the
    /// task moves to the goal that holds that goal's unfinished work now
    /// (`Goal.openWorkEnd`), or to no goal. While that isn't known yet it
    /// stays, and `SyncRepair` moves it later. An open task on an open goal
    /// stays too. Doesn't save.
    func leaveClosedGoal() {
        guard isOpen, let goal, !goal.isOpen, let modelContext,
              // A failed fetch waits too.
              let end = try? goal.openWorkEnd(in: modelContext)
        else { return }
        self.goal = end.goal
    }

    /// Attaches the task to `new`, or to no goal with nil. Returns whether
    /// anything changed: not for a task or a goal deleted meanwhile. Doesn't
    /// save.
    @discardableResult
    func setGoal(_ new: Goal?) -> Bool {
        guard !isGone, new?.isGone != true, goal !== new else { return false }
        goal = new
        return true
    }
}
