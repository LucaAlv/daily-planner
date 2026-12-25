import Foundation
import SwiftData

// Named `Todo` rather than `Task` to avoid clashing with Swift concurrency's `Task`.
// CloudKit sync requires every attribute to be optional or defaulted and every
// relationship to be optional, so all models follow that rule.
@Model
final class Todo {
    var id: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    /// nil means "not estimated yet".
    var estimateMinutes: Int?
    var backlogSortIndex: Double = 0
    var createdAt: Date = Date.now
    var completedAt: Date?
    /// Set when the todo is dropped during review.
    var cancelledAt: Date?
    /// The day the evening review's Tomorrow sent the task back to the
    /// backlog for, as a `CalendarDay` number: planning that day lists it
    /// first. Only counts while it's today or later and the task has no block
    /// on or after it (`activePreferredDay`); planning it there clears it.
    /// Read and set it through `preferredDay`.
    var preferredDayNumber: Int?
    /// The goal the task works towards: one, the most specific. Finished
    /// tasks keep theirs, as the record of what the goal achieved.
    var goal: Goal?

    @Relationship(deleteRule: .cascade, inverse: \ChecklistItem.todo)
    var checklist: [ChecklistItem]? = []

    @Relationship(deleteRule: .cascade, inverse: \Block.todo)
    var blocks: [Block]? = []

    init(title: String, estimateMinutes: Int? = nil, backlogSortIndex: Double = 0) {
        self.title = title
        self.estimateMinutes = estimateMinutes
        self.backlogSortIndex = backlogSortIndex
    }

    /// See `preferredDayNumber`.
    var preferredDay: CalendarDay? {
        get { preferredDayNumber.map(CalendarDay.init(number:)) }
        set { preferredDayNumber = newValue?.number }
    }

    var isOpen: Bool { completedAt == nil && cancelledAt == nil }

    var sortedChecklist: [ChecklistItem] {
        (checklist ?? []).sorted { $0.sortIndex < $1.sortIndex }
    }

    func hasOpenBlock(onOrAfter day: CalendarDay) -> Bool {
        (blocks ?? []).contains { $0.isOpen && $0.day >= day }
    }
}

// MARK: - Backlog

extension Todo {
    /// Open todos, for `@Query`. SwiftData predicates can't filter on the
    /// optional to-many `blocks`, so pass the result through `backlog(from:today:)`.
    static var openDescriptor: FetchDescriptor<Todo> {
        FetchDescriptor(predicate: #Predicate { $0.completedAt == nil && $0.cancelledAt == nil })
    }

    /// The one backlog order: by index, then creation, then id, so rows with
    /// equal index and creation time sort the same way everywhere (as in
    /// `Block.timeline`) and the view and `moveBacklog` can't disagree. `UUID`
    /// compares its bytes in order, the same order as `Block.timeline`'s
    /// `uuidString`, without building strings. A NaN index sorts as infinity,
    /// last, so the order stays total. Only an unsaved one can get here: the
    /// store turns NaN into 0 on save, CloudKit imports included. Infinity is
    /// stored, and the next move gives it a finite index.
    static func isInBacklogOrder(_ lhs: Todo, _ rhs: Todo) -> Bool {
        (lhs.backlogOrderKey, lhs.createdAt, lhs.id) < (rhs.backlogOrderKey, rhs.createdAt, rhs.id)
    }

    private var backlogOrderKey: Double { backlogSortIndex.isNaN ? .infinity : backlogSortIndex }

    /// Open todos with no open block today or later, in backlog order.
    /// A todo whose only open block is in the past is back in the backlog.
    static func backlog(from todos: [Todo], today: CalendarDay) -> [Todo] {
        todos
            .filter { $0.isPlannable(today: today) }
            .sorted(by: isInBacklogOrder)
    }
}

// MARK: - Preferred day

extension Todo {
    /// `preferredDay` while it still counts: from `today` on, and before the
    /// task got a block on or after it (any outcome: a block placed there,
    /// even one since reviewed, answered the wish). Nil otherwise, so a task
    /// never stays pinned to the top of the backlog.
    func activePreferredDay(today: CalendarDay) -> CalendarDay? {
        activePreferredDay(today: today, blocks: blocks ?? [])
    }

    /// `activePreferredDay(today:)` with `blocks` as the task's, for
    /// `PlannerActions`, which counts those on its other copies too.
    func activePreferredDay(today: CalendarDay, blocks: [some DayBlock]) -> CalendarDay? {
        guard let preferredDay, preferredDay >= today else { return nil }
        let answered = blocks.contains { $0.day >= preferredDay }
        return answered ? nil : preferredDay
    }

    /// The tasks marked for a day, by that day and then in backlog order,
    /// and the rest in backlog order. `backlog` is in backlog order
    /// (`backlog(from:today:)`).
    static func preferredSplit(_ backlog: [Todo], today: CalendarDay) -> (marked: [Todo], rest: [Todo]) {
        preferredSplit(backlog) { $0.activePreferredDay(today: today) }
    }

    /// `preferredSplit(_:today:)` with each task's day from `preferredDay`.
    static func preferredSplit(
        _ backlog: [Todo], preferredDay: (Todo) -> CalendarDay?
    ) -> (marked: [Todo], rest: [Todo]) {
        let marked = backlog.compactMap { todo in preferredDay(todo).map { (todo, $0) } }
        let ids = Set(marked.map(\.0.id))
        // A stable sort by day keeps backlog order within a day.
        let first = marked.enumerated()
            .sorted { ($0.element.1, $0.offset) < ($1.element.1, $1.offset) }
            .map(\.element.0)
        return (first, backlog.filter { !ids.contains($0.id) })
    }
}

// MARK: - Planning sections

/// The backlog as planning lists it for a day: the tasks marked for the day,
/// then a section per goal of that day's goal week, then everything else.
/// Every backlog task is in exactly one of the three.
nonisolated struct PlanningSections {
    /// An open weekly goal of the planned day's week, with its backlog tasks.
    struct GoalSection: Identifiable {
        let goal: Goal
        /// Its tasks waiting in the backlog, in backlog order. Never empty.
        let todos: [Todo]

        var id: UUID { goal.id }

        /// The goal's open tasks, those already on a day included: what is
        /// left to do for it, not only what is left to plan.
        var left: Int { goal.progress.open }

        /// "Build the drone · 2 left".
        var title: String { "\(goal.title) · \(left) left" }

        /// "Build the drone, 2 tasks left".
        var spokenTitle: String { "\(goal.title), \(left) \(left == 1 ? "task" : "tasks") left" }
    }

    var marked: [Todo] = []
    /// In the goals' order (`Goal.isInOrder`).
    var goals: [GoalSection] = []
    /// Tasks without a goal, and those of a goal that isn't one of the
    /// week's: a month's or a project's that no weekly goal has taken, or a
    /// week's other than the planned day's.
    var other: [Todo] = []

    var count: Int { marked.count + other.count + goals.reduce(0) { $0 + $1.todos.count } }
    var isEmpty: Bool { count == 0 }

    /// `marked` as given; `rest`, in backlog order, goes to the goals of the
    /// goal week holding `day` and to `other`.
    init(marked: [Todo], rest: [Todo], day: CalendarDay, planningDay: PlanningDay) {
        self.marked = marked
        var byGoal: [UUID: (goal: Goal, todos: [Todo])] = [:]
        // A goal's period is the same for each of its tasks.
        var isOfWeek: [UUID: Bool] = [:]
        for todo in rest {
            guard let goal = todo.goal else {
                other.append(todo)
                continue
            }
            let fits = isOfWeek[goal.id] ?? {
                let fits = goal.isOpen && goal.horizon == .week
                    && goal.period(planningDay: planningDay)?.contains(day) == true
                isOfWeek[goal.id] = fits
                return fits
            }()
            if fits {
                byGoal[goal.id, default: (goal, [])].todos.append(todo)
            } else {
                other.append(todo)
            }
        }
        goals = byGoal.values
            .sorted { Goal.isInOrder($0.goal, $1.goal) }
            .map { GoalSection(goal: $0.goal, todos: $0.todos) }
    }
}

extension Todo {
    /// The planning page's lists for `day`: the tasks marked for it (or an
    /// earlier day still to come), then the week's goals, then everything
    /// else, each in backlog order. A marked task with a goal is listed once,
    /// as marked. `backlog` is in backlog order.
    static func planningSections(
        _ backlog: [Todo], for day: CalendarDay, today: CalendarDay, planningDay: PlanningDay
    ) -> PlanningSections {
        var marked: [Todo] = []
        var rest: [Todo] = []
        for todo in backlog {
            if let preferred = todo.activePreferredDay(today: today), preferred <= day {
                marked.append(todo)
            } else {
                rest.append(todo)
            }
        }
        return PlanningSections(marked: marked, rest: rest, day: day, planningDay: planningDay)
    }

    /// The Timeline's bubble for the shown `day`: the tasks marked for any
    /// day first, by that day, then that day's week's goals, then
    /// everything else.
    static func bubbleSections(
        _ backlog: [Todo], for day: CalendarDay, today: CalendarDay, planningDay: PlanningDay
    ) -> PlanningSections {
        let split = preferredSplit(backlog, today: today)
        return PlanningSections(marked: split.marked, rest: split.rest, day: day, planningDay: planningDay)
    }
}

// MARK: - Reorder

extension Todo {
    /// Moves backlog rows with `List.onMove` semantics. `rendered` is the ids
    /// of the rows the view drew; if the backlog no longer matches (it changed
    /// between render and drop), or the offsets are out of range, nothing is
    /// written.
    ///
    /// The order is global across every open todo, with hidden (scheduled)
    /// todos between the backlog rows. The moved todos go into one gap in it
    /// and take indices between the gap's neighbours (the midpoint, for one
    /// row), or steps of 1 past the first or last open todo, so usually only
    /// they are written (one CloudKit record each) and every other todo keeps
    /// its place. When the neighbours are tied or `Double` has no room left
    /// between them, the todos around the gap are respaced too, widening until
    /// there's room. A todo whose index isn't finite (corrupt synced data,
    /// sorted to an end) gets a finite one the same way, in the same pass.
    /// Only changed values are written.
    ///
    /// The gap: rows moved down land right after the row they now follow, and
    /// rows moved up right before the row they now precede, so a moved row
    /// stays on its own side of any hidden todo between those two. Several
    /// rows move as one block, on the side the first one's move picks.
    /// Fetches the open todos itself, like `capture`, so no caller can leave
    /// hidden ones out. Doesn't save.
    static func moveBacklog(
        fromOffsets source: IndexSet, toOffset destination: Int,
        rendered: [UUID], today: CalendarDay, in context: ModelContext
    ) throws {
        let global = try context.fetch(openDescriptor).sorted(by: isInBacklogOrder)
        let visible = backlog(from: global, today: today)
        guard visible.map(\.id) == rendered,
              source.allSatisfy({ visible.indices.contains($0) }),
              (0...visible.count).contains(destination)
        else { return }

        let reordered = visible.reordered(fromOffsets: source, toOffset: destination)
        guard reordered.map(\.id) != rendered else { return }

        // `reordered` keeps the moved rows together. They moved down when the
        // block now starts past the first one's old offset; then a row that
        // didn't move sits before them, and otherwise one sits after them.
        let moved = source.map { visible[$0] }
        let movedIDs = Set(moved.map(\.id))
        guard let firstSource = source.first,
              let start = reordered.firstIndex(where: { movedIDs.contains($0.id) })
        else { return }
        let movesDown = start > firstSource
        let neighbour = movesDown ? reordered[start - 1] : reordered[start + moved.count]
        var arranged = global.filter { !movedIDs.contains($0.id) }
        guard let found = arranged.firstIndex(where: { $0.id == neighbour.id }) else { return }
        let gap = movesDown ? found + 1 : found
        arranged.insert(contentsOf: moved, at: gap)

        // Each run of todos that need an index (the moved block, and
        // non-finite ones at either end) is respaced in turn. A window may
        // cover the next run, which is then done.
        let needsIndex = arranged.map { movedIDs.contains($0.id) || !$0.backlogSortIndex.isFinite }
        var position = arranged.startIndex
        while let runStart = needsIndex[position...].firstIndex(of: true) {
            let runEnd = needsIndex[runStart...].firstIndex(of: false) ?? arranged.endIndex
            position = respace(arranged, around: runStart..<runEnd).upperBound
        }
    }

    /// Gives `todos[run]` indices between their neighbours' and returns the
    /// window it wrote. Each pass that finds no room triples the window
    /// around `run`; the whole list always fits, as 0..<n.
    private static func respace(_ todos: [Todo], around run: Range<Int>) -> Range<Int> {
        var window = run
        while true {
            let lower = window.lowerBound > todos.startIndex ? todos[window.lowerBound - 1].backlogSortIndex : nil
            let upper = window.upperBound < todos.endIndex ? todos[window.upperBound].backlogSortIndex : nil
            if let indices = sortIndices(count: window.count, after: lower, before: upper) {
                for (todo, index) in zip(todos[window], indices) where todo.backlogSortIndex != index {
                    todo.backlogSortIndex = index
                }
                return window
            }
            window = max(window.lowerBound - window.count, todos.startIndex)
                ..< min(window.upperBound + window.count, todos.endIndex)
        }
    }

    /// `count` increasing indices strictly between `lower` and `upper`, evenly
    /// spaced, or 1 apart past whichever bound is nil (0..<count with
    /// neither). Nil when there's no room: the bounds are tied or out of
    /// order, a bound isn't finite, or a `Double` can't tell the new indices
    /// apart from the bounds or each other (a gap halved too often, huge
    /// bounds). `count` is at least 1.
    private static func sortIndices(count: Int, after lower: Double?, before upper: Double?) -> [Double]? {
        let steps = (1...count).map(Double.init)
        let indices = switch (lower, upper) {
        case let (lower?, upper?): steps.map { lower + (upper - lower) / Double(count + 1) * $0 }
        case let (lower?, nil): steps.map { lower + $0 }
        case let (nil, upper?): steps.map { upper - (Double(count + 1) - $0) }
        case (nil, nil): steps.map { $0 - 1 }
        }
        let bounded = [lower].compactMap(\.self) + indices + [upper].compactMap(\.self)
        guard indices.allSatisfy(\.isFinite), zip(bounded, bounded.dropFirst()).allSatisfy({ $0 < $1 })
        else { return nil }
        return indices
    }
}

// MARK: - Capture

extension Todo {
    /// Creates and saves a backlog todo from quick entry. Returns nil (and
    /// changes nothing) when the title is blank after trimming. The new todo
    /// goes after every open todo, scheduled ones included. A non-positive
    /// estimate is stored as none; larger ones aren't clamped, since the
    /// stepper's range is only a UI limit. If the save fails, the todo is
    /// removed from the context again and the error is rethrown, so the caller
    /// can keep the typed text; with `keepsUnsaved` it stays, pending, for a
    /// caller whose field is going away. `goal`, when given, is the goal it was
    /// captured into; one deleted meanwhile is left out, as its other tasks
    /// stay without a goal, so nothing typed is lost. `notes`, trimmed of
    /// outer whitespace, go in the same save, so a failed save undoes both.
    @discardableResult
    static func capture(
        title rawTitle: String, estimateMinutes: Int? = nil, notes: String = "", goal: Goal? = nil,
        keepsUnsaved: Bool = false, in context: ModelContext
    ) throws -> Todo? {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        var highestOpen = openDescriptor
        highestOpen.sortBy = [SortDescriptor(\.backlogSortIndex, order: .reverse)]
        highestOpen.fetchLimit = 1
        let sortIndex = try context.fetch(highestOpen).first.map { $0.backlogSortIndex + 1 } ?? 0

        let estimate = estimateMinutes.flatMap { $0 > 0 ? $0 : nil }
        let todo = Todo(title: title, estimateMinutes: estimate, backlogSortIndex: sortIndex)
        todo.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        context.insert(todo)
        if let goal, !goal.isGone { todo.goal = goal }
        do {
            try context.save()
        } catch {
            if !keepsUnsaved {
                // Out of the goal too: an unsaved insert deleted from the
                // context can otherwise stay in its `todos`, and show there
                // beside the typed text.
                todo.goal?.todos?.removeAll { $0 === todo }
                context.delete(todo)
            }
            throw error
        }
        return todo
    }
}

// MARK: - Detail

extension Todo {
    /// Sets the trimmed title. A blank title changes nothing and returns false,
    /// so the caller can show the old title again.
    @discardableResult
    func rename(to rawTitle: String) -> Bool {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        if title != self.title { self.title = title }
        return true
    }

    /// A non-positive estimate is stored as none, as in `capture`.
    func setEstimate(minutes: Int?) {
        estimateMinutes = minutes.flatMap { $0 > 0 ? $0 : nil }
    }
}

// MARK: - Complete and delete

extension Todo {
    /// What `delete(includingPlanned:today:now:in:)` did.
    enum Deletion: Equatable {
        /// Never planned, or none of its blocks has started: the todo, its
        /// checklist and its blocks are gone from the store.
        case deleted
        /// It has history, so it was cancelled instead, as Review's Drop
        /// cancels one, and past days keep it.
        case cancelled
        /// Closed, or planned where only a backlog task may go: nothing changed.
        case refused
    }

    /// Completes a backlog task without a block: done outside the plan, so
    /// there's no time to record and nothing to review. It leaves every list,
    /// as a tick on Today makes it do. An open block on an earlier day (a
    /// missed session not reviewed yet) stays open, so its day's review still
    /// sees the miss and can record it as done after all (the completion date
    /// set here is kept) or plan more work with Tomorrow, as on any completed
    /// task (`Block.committed`).
    ///
    /// Returns false and changes nothing unless the todo is in the backlog
    /// on `today` (`isPlannable`): one planned or closed meanwhile, in
    /// another window or by a sync, keeps its state. Saves. On failure the
    /// error is rethrown with the change still pending in memory, as
    /// `Block.removeFromPlan` leaves its own. Never `rollback()`, which would
    /// discard every other pending edit in the shared context.
    @discardableResult
    func complete(today: CalendarDay, now: Date, in context: ModelContext) throws -> Bool {
        guard !isGone, isPlannable(today: today) else { return false }
        completedAt = now
        try context.save()
        return true
    }

    /// Takes a task out of every list. A todo that was never planned (no
    /// block at all: a typo, a duplicate) is deleted with its checklist.
    /// One with history is cancelled instead, as Review's Drop does: deleting
    /// it would take its blocks out of finished reviews and the 14-day
    /// accuracy. Its open blocks that started or were missed are closed as
    /// dropped with no actual time, so a cancelled task never keeps an open
    /// block (`DayReview.finish`'s drops).
    ///
    /// `includingPlanned` is the Timeline's Delete Task: it takes a task with
    /// open blocks from today on too. Those still ahead (`Block.isAhead`) are
    /// deleted either way, as Plan's Remove deletes one: nothing happened, so
    /// no review should count them. `today` is the Timeline's then
    /// (`DayClock.timelineToday`). Without it, for the Backlog, a task
    /// planned meanwhile in another window or by a sync is refused.
    ///
    /// Returns `.refused` and changes nothing for a closed todo, one deleted
    /// meanwhile, or a planned one without `includingPlanned`. Saves, and
    /// fails as `complete(today:now:in:)` does.
    @discardableResult
    func delete(
        includingPlanned: Bool = false, today: CalendarDay, now: Date, in context: ModelContext
    ) throws -> Deletion {
        let deletion = markDeleted(includingPlanned: includingPlanned, today: today, now: now, in: context)
        if deletion != .refused { try context.save() }
        return deletion
    }

    /// `delete` without the save, for Redo (`BacklogRedo`).
    func markDeleted(
        includingPlanned: Bool, today: CalendarDay, now: Date, in context: ModelContext
    ) -> Deletion {
        guard !isGone, includingPlanned ? isOpen : isPlannable(today: today) else { return .refused }
        let keepsHistory = hasHistory(today: today, now: now)
        // Out of the relationship first, as in `Block.removeFromPlan`. Not
        // left to the cascade either, which only runs in a save: after a
        // failed one the blocks would stay on the timeline.
        let ahead = (blocks ?? []).filter { $0.isAhead(today: today, now: now) }
        blocks?.removeAll { block in ahead.contains { $0 === block } }
        ahead.forEach(context.delete)
        guard keepsHistory else {
            context.delete(self)
            return .deleted
        }
        cancelledAt = now
        for block in blocks ?? [] where block.isOpen {
            block.outcome = .dropped
            block.actualMinutes = nil
        }
        return .cancelled
    }

    /// A block that a review counts or will count: closed, started, missed,
    /// or on an earlier day; any other is still ahead (`Block.isAhead`).
    /// Decides whether Delete deletes or cancels.
    func hasHistory(today: CalendarDay, now: Date) -> Bool {
        (blocks ?? []).contains { !$0.isAhead(today: today, now: now) }
    }
}

// MARK: - Reopen

extension Todo {
    /// Where a reopened task went (`reopen(today:in:)`), for the line that
    /// says so (`ReopenNote`).
    nonisolated struct Reopening: Equatable, Sendable {
        /// Days before today with a block Reopen opened again, oldest first:
        /// each is back in Review (`DayReview.unreviewedDays`).
        let reviewDays: [CalendarDay]
        /// The first day from today on with an open block of the task
        /// afterwards; nil when it's back in the backlog.
        let plannedDay: CalendarDay?
        /// Confirmed actual times Reopen cleared from done blocks other than
        /// the most recently ticked one (presumably the mistaken tick), by
        /// day: real sessions whose time the user may want to enter again.
        var clearedTimes: [ClearedTime] = []
    }

    /// A confirmed actual time Reopen cleared (`Reopening.clearedTimes`).
    nonisolated struct ClearedTime: Equatable, Sendable {
        /// The block's day.
        let day: CalendarDay
        let minutes: Int
    }

    /// `reopen(today:in:)` made the change but its save failed. The change
    /// stays pending (SwiftData's autosave and the next save retry it), so the
    /// caller still says where the task went with `reopening`.
    nonisolated struct ReopenSaveFailed: Error, Sendable {
        let reopening: Reopening
        let underlying: any Error
    }

    /// Completed and not cancelled: what Reopen undoes.
    var isReopenable: Bool { completedAt != nil && cancelledAt == nil }

    /// The inverse of completing (a tick, Review's Done or the Backlog's
    /// Complete). Every done block is reopened as an untick on Today reopens
    /// one (`Block.reopen`: no outcome, tick time or actual time), then the
    /// task. Every one, because `Block.reopen` keeps the task completed while
    /// another block is done, so a leftover would make a later untick leave
    /// it completed. Blocks with other outcomes, and blocks a review Done
    /// deleted when it finished the task (D16), stay as they are. The cost:
    /// a session that really was done loses its confirmed time too;
    /// `Reopening.clearedTimes` names those, so the line can say so. Moved
    /// and backlog blocks keep their effort (Worked on It): that work was
    /// real.
    ///
    /// A reopened block before today is open, so undecided, and its day is
    /// back in Review, where it gets an outcome like any missed block. One on
    /// today is open on Today again.
    ///
    /// Returns nil and changes nothing unless `isReopenable`. Saves, and
    /// fails as `complete(today:now:in:)` does, the change staying pending, but
    /// throws `ReopenSaveFailed`, which carries the `Reopening`.
    @discardableResult
    func reopen(today: CalendarDay, in context: ModelContext) throws -> Reopening? {
        guard !isGone, isReopenable else { return nil }
        let done = (blocks ?? []).filter { $0.outcome == .done }
        let latest = done.max { ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast) }
        let clearedTimes = done
            .filter { $0 !== latest }
            .compactMap { block in
                block.actualMinutes.map { ClearedTime(day: block.day, minutes: $0) }
            }
            .sorted { $0.day < $1.day }
        for block in done { block.reopen() }
        completedAt = nil
        // Its goal may have closed while it counted as done.
        leaveClosedGoal()
        let reviewDays = Set(done.map(\.day).filter { $0 < today }).sorted()
        let plannedDay = (blocks ?? [])
            .filter(\.isOpen)
            .map(\.day)
            .filter { $0 >= today }
            .min()
        let reopening = Reopening(reviewDays: reviewDays, plannedDay: plannedDay, clearedTimes: clearedTimes)
        do {
            try context.save()
        } catch {
            throw ReopenSaveFailed(reopening: reopening, underlying: error)
        }
        return reopening
    }

    /// The first moment of the Recently Completed window: the start, in
    /// `calendar`'s zone, of the day 13 days before `today`, so 14 days with
    /// today, as the accuracy figure's (`EstimateAccuracy.windowDays`).
    /// Completion times are instants, so the window is one too.
    /// The user's calendar read in `timeZone`: the window's calendar for a
    /// view that holds the clock's zone (`DayClock.timeZone`).
    static func calendar(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        return calendar
    }

    static func recentlyCompletedStart(today: CalendarDay, calendar: Calendar = .current) -> Date {
        today.adding(days: -(EstimateAccuracy.windowDays - 1)).start(in: calendar)
    }

    /// When the task was last completed: its newest done block's tick (a
    /// review Done counts as one), or `completedAt` when that's later, as for
    /// a task completed without a block. Not `completedAt` alone: `markDone`
    /// keeps the first completion, so a leftover block ticked by mistake weeks
    /// after the first wouldn't count. Nil unless `isReopenable`.
    var latestCompletion: Date? {
        guard isReopenable else { return nil }
        let ticks = (blocks ?? []).filter { $0.outcome == .done }.compactMap(\.completedAt)
        return (ticks + [completedAt].compactMap(\.self)).max()
    }

    /// Reopenable, and last completed within the window.
    func isRecentlyCompleted(today: CalendarDay, calendar: Calendar = .current) -> Bool {
        guard let latestCompletion else { return false }
        return latestCompletion >= Self.recentlyCompletedStart(today: today, calendar: calendar)
    }

    /// Tasks first completed within the window: one half of what Recently
    /// Completed fetches (`recentlyCompleted(todos:doneBlocks:today:)`). The
    /// window bounds the fetch, as `BlockScope` bounds block fetches.
    static func recentlyCompletedDescriptor(today: CalendarDay, calendar: Calendar = .current) -> FetchDescriptor<Todo> {
        let start = recentlyCompletedStart(today: today, calendar: calendar)
        let none = Date.distantPast
        return FetchDescriptor(predicate: #Predicate { $0.cancelledAt == nil && ($0.completedAt ?? none) >= start })
    }

    /// Done blocks ticked within the window: the other half, which finds a
    /// task first completed earlier and ticked again since.
    static func recentlyDoneBlocksDescriptor(today: CalendarDay, calendar: Calendar = .current) -> FetchDescriptor<Block> {
        let start = recentlyCompletedStart(today: today, calendar: calendar)
        let none = Date.distantPast
        let done: String? = Block.Outcome.done.rawValue
        return FetchDescriptor(predicate: #Predicate { $0.outcomeRaw == done && ($0.completedAt ?? none) >= start })
    }

    /// Recently Completed: the tasks of both fetches, each once, that
    /// `isRecentlyCompleted`, last completed first.
    static func recentlyCompleted(todos: [Todo], doneBlocks: [Block], today: CalendarDay) -> [Todo] {
        var seen = Set<UUID>()
        let candidates = (todos + doneBlocks.compactMap(\.todo)).filter { seen.insert($0.id).inserted }
        return candidates
            .filter { $0.isRecentlyCompleted(today: today) }
            .map { (todo: $0, last: $0.latestCompletion ?? .distantPast) }
            .sorted { ($0.last, $0.todo.createdAt, $0.todo.id) > ($1.last, $1.todo.createdAt, $1.todo.id) }
            .map(\.todo)
    }
}

// MARK: - Checklist

extension Todo {
    /// Appends an item with the trimmed title after every existing item.
    /// Returns nil (and changes nothing) when the title is blank. Doesn't save.
    @discardableResult
    func addChecklistItem(title rawTitle: String, in context: ModelContext) -> ChecklistItem? {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let sortIndex = (checklist ?? []).map(\.sortIndex).max().map { $0 + 1 } ?? 0
        let item = ChecklistItem(title: title, sortIndex: sortIndex)
        context.insert(item)
        item.todo = self
        return item
    }

    /// Moves items within `sortedChecklist`, with `List.onMove` semantics, and
    /// renumbers every item 0..<n so equal indices can't leave the order
    /// ambiguous.
    func moveChecklistItems(fromOffsets source: IndexSet, toOffset destination: Int) {
        let items = sortedChecklist.reordered(fromOffsets: source, toOffset: destination)
        for (index, item) in items.enumerated() where item.sortIndex != Double(index) {
            item.sortIndex = Double(index)
        }
    }

    /// Deletes items at offsets in `sortedChecklist`. Doesn't save.
    func deleteChecklistItems(atOffsets offsets: IndexSet, in context: ModelContext) {
        let items = sortedChecklist
        for offset in offsets {
            let item = items[offset]
            checklist?.removeAll { $0 === item }
            context.delete(item)
        }
    }
}
