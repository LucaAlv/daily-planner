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

    @Relationship(deleteRule: .cascade, inverse: \ChecklistItem.todo)
    var checklist: [ChecklistItem]? = []

    @Relationship(deleteRule: .cascade, inverse: \Block.todo)
    var blocks: [Block]? = []

    init(title: String, estimateMinutes: Int? = nil, backlogSortIndex: Double = 0) {
        self.title = title
        self.estimateMinutes = estimateMinutes
        self.backlogSortIndex = backlogSortIndex
    }

    var isOpen: Bool { completedAt == nil && cancelledAt == nil }

    var sortedChecklist: [ChecklistItem] {
        (checklist ?? []).sorted { $0.sortIndex < $1.sortIndex }
    }

    func hasOpenBlock(onOrAfter day: Date) -> Bool {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        return (blocks ?? []).contains { $0.isOpen && calendar.startOfDay(for: $0.day) >= start }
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
    /// `Block.timeline`) and the view and `moveBacklog` can't disagree.
    static func isInBacklogOrder(_ lhs: Todo, _ rhs: Todo) -> Bool {
        (lhs.backlogSortIndex, lhs.createdAt, lhs.id.uuidString)
            < (rhs.backlogSortIndex, rhs.createdAt, rhs.id.uuidString)
    }

    /// Open todos with no open block today or later, in backlog order.
    /// A todo whose only open block is in the past is back in the backlog.
    static func backlog(from todos: [Todo], today: Date) -> [Todo] {
        todos
            .filter { $0.isOpen && !$0.hasOpenBlock(onOrAfter: today) }
            .sorted(by: isInBacklogOrder)
    }
}

// MARK: - Reorder

extension Todo {
    /// Moves backlog rows with `List.onMove` semantics. `rendered` is the ids
    /// of the rows the view drew; if the backlog no longer matches (it changed
    /// between render and drop), or the offsets are out of range, nothing is
    /// written.
    ///
    /// The order is global across every open todo, so hidden (scheduled) todos
    /// keep their slots: the moved rows trade the slots the visible rows held,
    /// then every open todo is renumbered 0..<n, writing only the values that
    /// changed. Renumbering just the visible rows would collide with the hidden
    /// todos' indices. Fetches the open todos itself, like `capture`, so no
    /// caller can leave hidden ones out. Doesn't save.
    static func moveBacklog(
        fromOffsets source: IndexSet, toOffset destination: Int,
        rendered: [UUID], today: Date, in context: ModelContext
    ) throws {
        let global = try context.fetch(openDescriptor).sorted(by: isInBacklogOrder)
        let visible = backlog(from: global, today: today)
        guard visible.map(\.id) == rendered,
              source.allSatisfy({ visible.indices.contains($0) }),
              (0...visible.count).contains(destination)
        else { return }

        let reordered = visible.reordered(fromOffsets: source, toOffset: destination)
        guard reordered.map(\.id) != rendered else { return }

        let visibleIDs = Set(rendered)
        let slots = global.indices.filter { visibleIDs.contains(global[$0].id) }
        var arranged = global
        for (slot, todo) in zip(slots, reordered) { arranged[slot] = todo }
        for (index, todo) in arranged.enumerated() where todo.backlogSortIndex != Double(index) {
            todo.backlogSortIndex = Double(index)
        }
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
    /// can keep the typed text.
    @discardableResult
    static func capture(
        title rawTitle: String, estimateMinutes: Int? = nil, in context: ModelContext
    ) throws -> Todo? {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        var highestOpen = openDescriptor
        highestOpen.sortBy = [SortDescriptor(\.backlogSortIndex, order: .reverse)]
        highestOpen.fetchLimit = 1
        let sortIndex = try context.fetch(highestOpen).first.map { $0.backlogSortIndex + 1 } ?? 0

        let estimate = estimateMinutes.flatMap { $0 > 0 ? $0 : nil }
        let todo = Todo(title: title, estimateMinutes: estimate, backlogSortIndex: sortIndex)
        context.insert(todo)
        do {
            try context.save()
        } catch {
            context.delete(todo)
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
