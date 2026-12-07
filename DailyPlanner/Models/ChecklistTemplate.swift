import Foundation
import SwiftData

/// A named list of checklist items to add to a task in one go, such as a
/// packing list for the trip home. Adding copies the items: a later change to
/// the template leaves the checklists made from it as they are.
@Model
final class ChecklistTemplate {
    var id: UUID = UUID()
    var name: String = ""
    /// The items' titles, in order. A list in one attribute rather than a
    /// model per item, since a template's items only ever change together.
    /// Sync writes it whole: edited on two devices before they sync, one
    /// device's list wins (kept as a known limit; docs/SPEC.md).
    var items: [String] = []
    var createdAt: Date = Date.now

    init(name: String, items: [String] = []) {
        self.name = name
        self.items = items
    }
}

/// How two item titles compare when deciding whether one is already there:
/// trimmed, and ignoring case, so "charger" counts as "Charger ".
nonisolated enum ChecklistTitle {
    static func key(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

extension Todo {
    /// Appends `template`'s items after the checklist, unticked and in the
    /// template's order, skipping blank ones and any the checklist already
    /// has (ticked or not), so adding a template twice adds nothing.
    /// Returns how many were added. Doesn't save.
    @discardableResult
    func addChecklistItems(from template: ChecklistTemplate, in context: ModelContext) -> Int {
        var present = Set((checklist ?? []).map { ChecklistTitle.key($0.title) })
        var added = 0
        for title in template.items where present.insert(ChecklistTitle.key(title)).inserted {
            if addChecklistItem(title: title, in: context) != nil { added += 1 }
        }
        return added
    }
}

// MARK: - Saving a task's checklist

extension ChecklistTemplate {
    /// The one of `templates` called `name`, trimmed and in any case. Sync
    /// can leave several (made on two devices) until `SyncRepair` merges
    /// them: then the first in `mergeOrder`, the one the merge keeps,
    /// whatever order `templates` is in.
    static func named(_ name: String, among templates: [ChecklistTemplate]) -> ChecklistTemplate? {
        let key = ChecklistTitle.key(name)
        return mergeOrder(templates.filter { ChecklistTitle.key($0.name) == key }).first
    }

    /// Made first, then by id. For listing; `mergeOrder` for anything every
    /// device must agree on.
    static func isOlder(_ lhs: ChecklistTemplate, _ rhs: ChecklistTemplate) -> Bool {
        (lhs.createdAt, lhs.id) < (rhs.createdAt, rhs.id)
    }

    /// Oldest first, in an order every device agrees on: sync may round
    /// `createdAt` (CloudKit keeps milliseconds), so copies made less than
    /// `SyncRepair.minimumCopyGap` after the one before go by id instead.
    /// Neither changes.
    static func mergeOrder(_ templates: [ChecklistTemplate]) -> [ChecklistTemplate] {
        var runs: [[ChecklistTemplate]] = []
        for template in templates.sorted(by: isOlder) {
            if let previous = runs.last?.last,
               template.createdAt.timeIntervalSince(previous.createdAt) < SyncRepair.minimumCopyGap {
                runs[runs.count - 1].append(template)
            } else {
                runs.append([template])
            }
        }
        return runs.flatMap { $0.sorted { $0.id < $1.id } }
    }

    /// Saves `todo`'s checklist, in its order and ticked or not, as the
    /// template called `name` (trimmed). A template already called that, in
    /// any case, gets the items instead of a second one being made. Nil, and
    /// nothing changes, for a blank name or an empty checklist. Doesn't save.
    @discardableResult
    static func save(
        checklistOf todo: Todo, named rawName: String, among existing: [ChecklistTemplate], in context: ModelContext
    ) -> ChecklistTemplate? {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<String>()
        let items = todo.sortedChecklist.map(\.title).filter { seen.insert(ChecklistTitle.key($0)).inserted }
        guard !name.isEmpty, !items.isEmpty else { return nil }
        if let template = named(name, among: existing) {
            template.name = name
            template.items = items
            return template
        }
        let template = ChecklistTemplate(name: name, items: items)
        context.insert(template)
        return template
    }
}

// MARK: - Editing

extension ChecklistTemplate {
    /// By name as the Finder sorts ("Gym bag 9" before "Gym bag 10"), then
    /// oldest first.
    static func inOrder(_ templates: [ChecklistTemplate]) -> [ChecklistTemplate] {
        templates.sorted { lhs, rhs in
            switch lhs.name.localizedStandardCompare(rhs.name) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: isOlder(lhs, rhs)
            }
        }
    }

    /// Renames to `rawName`, trimmed. Returns false, and keeps the name, when
    /// it's blank or another of `templates` is already called that. Its own
    /// name in another case is fine, even while sync has left another
    /// template with it too.
    @discardableResult
    func rename(to rawName: String, among templates: [ChecklistTemplate]) -> Bool {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = ChecklistTitle.key(name)
        guard !name.isEmpty else { return false }
        if key != ChecklistTitle.key(self.name),
           templates.contains(where: { $0 !== self && ChecklistTitle.key($0.name) == key }) {
            return false
        }
        if self.name != name { self.name = name }
        return true
    }

    /// Appends `rawTitle`, trimmed. Returns false, and adds nothing, when
    /// it's blank or already an item.
    @discardableResult
    func addItem(_ rawTitle: String) -> Bool {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !hasItem(title, except: nil) else { return false }
        items.append(title)
        return true
    }

    /// Retitles the item called `oldTitle` to `rawTitle`, trimmed. By title,
    /// which is unique, not by position: an edit that arrives after its item
    /// moved or went can't land on another one. Returns false, and changes
    /// nothing, when there's no such item or the new title is blank or
    /// another item's.
    @discardableResult
    func retitleItem(_ oldTitle: String, to rawTitle: String) -> Bool {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index = items.firstIndex(of: oldTitle), !title.isEmpty, !hasItem(title, except: index) else {
            return false
        }
        if items[index] != title { items[index] = title }
        return true
    }

    /// With `List.onMove` semantics, the offsets counting `shown`, the items
    /// as the rows were drawn. By title, as `retitleItem`: another device's
    /// list can arrive mid-drag, so the dragged items move to before the
    /// item they were dropped on (or last), wherever those are now. Offsets
    /// past `shown`, or a dragged or drop item that's gone, move nothing.
    func moveItems(fromOffsets source: IndexSet, toOffset destination: Int, shown: [String]) {
        guard !source.isEmpty, source.allSatisfy(shown.indices.contains), (0...shown.count).contains(destination)
        else { return }
        let moved = source.map { shown[$0] }
        guard moved.allSatisfy(items.contains) else { return }
        var rest = items.filter { !moved.contains($0) }
        var at = rest.endIndex
        if let anchor = shown.indices[destination...].first(where: { !source.contains($0) }).map({ shown[$0] }) {
            guard let index = rest.firstIndex(of: anchor) else { return }
            at = index
        }
        rest.insert(contentsOf: moved, at: at)
        if rest != items { items = rest }
    }

    /// Deletes the item called `title`. By title, as `retitleItem`: a
    /// Delete that arrives after its item moved can't take another one, and
    /// one whose item went does nothing.
    func deleteItem(_ title: String) {
        guard let index = items.firstIndex(of: title) else { return }
        items.remove(at: index)
    }

    /// Swipe to delete: the offsets count `shown`, the items as the rows
    /// were drawn, and each goes by title (`deleteItem`).
    func deleteItems(atOffsets offsets: IndexSet, shown: [String]) {
        for offset in offsets where shown.indices.contains(offset) { deleteItem(shown[offset]) }
    }

    private func hasItem(_ title: String, except index: Int?) -> Bool {
        let key = ChecklistTitle.key(title)
        return items.indices.contains { $0 != index && ChecklistTitle.key(items[$0]) == key }
    }
}
