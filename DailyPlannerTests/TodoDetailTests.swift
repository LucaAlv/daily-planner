import Foundation
import SwiftData
import Testing

@Suite("Todo detail")
struct TodoDetailTests {
    let store: Store

    init() throws { store = try Store() }

    @Test func renameTrimsAndSets() {
        let todo = store.todo("Old")
        #expect(todo.rename(to: "  New title \n"))
        #expect(todo.title == "New title")
    }

    @Test(arguments: ["", "   ", " \t\n "])
    func blankRenameKeepsTitle(title: String) {
        let todo = store.todo("Old")
        #expect(!todo.rename(to: title))
        #expect(todo.title == "Old")
    }

    @Test func setEstimateStoresPositiveValuesUnclamped() {
        let todo = store.todo()
        todo.setEstimate(minutes: 750)
        #expect(todo.estimateMinutes == 750)
        todo.setEstimate(minutes: nil)
        #expect(todo.estimateMinutes == nil)
    }

    @Test(arguments: [0, -15])
    func nonPositiveEstimateIsStoredAsNone(minutes: Int) {
        let todo = store.todo()
        todo.estimateMinutes = 30
        todo.setEstimate(minutes: minutes)
        #expect(todo.estimateMinutes == nil)
    }
}

@Suite("Checklist")
struct ChecklistTests {
    let store: Store
    let todo: Todo

    init() throws {
        store = try Store()
        todo = store.todo()
    }

    func titles() -> [String] { todo.sortedChecklist.map(\.title) }

    @discardableResult
    func add(_ titles: String...) -> [ChecklistItem?] {
        titles.map { todo.addChecklistItem(title: $0, in: store.context) }
    }

    @Test func addedItemsGoLastTrimmedAndOpen() throws {
        add("  First ", "Second")
        #expect(titles() == ["First", "Second"])
        #expect(todo.sortedChecklist.allSatisfy { !$0.isDone && $0.todo === todo })
        #expect(todo.sortedChecklist.map(\.sortIndex) == [0, 1])
    }

    @Test func addGoesAfterHighestIndexNotCount() {
        let item = ChecklistItem(title: "High", sortIndex: 7)
        store.context.insert(item)
        item.todo = todo
        #expect(add("Next").first??.sortIndex == 8)
    }

    @Test(arguments: ["", "  ", "\n"])
    func blankItemCreatesNothing(title: String) throws {
        #expect(add(title) == [nil])
        #expect(todo.sortedChecklist.isEmpty)
        #expect(try store.fetch(FetchDescriptor<ChecklistItem>()).isEmpty)
    }

    @Test(arguments: [
        // `List.onMove` offsets: destination counts positions before removal.
        ([0], 3, ["B", "C", "A"]),
        ([2], 0, ["C", "A", "B"]),
        ([0], 2, ["B", "A", "C"]),
        ([1], 1, ["A", "B", "C"]),
        // Two rows dropped before "C": both land there, in their old order.
        ([0, 2], 2, ["B", "A", "C"]),
    ] as [([Int], Int, [String])])
    func move(source: [Int], destination: Int, expected: [String]) {
        add("A", "B", "C")
        todo.moveChecklistItems(fromOffsets: IndexSet(source), toOffset: destination)
        #expect(titles() == expected)
        #expect(todo.sortedChecklist.map(\.sortIndex) == [0, 1, 2])
    }

    @Test func moveRenumbersTiedIndices() {
        for title in ["A", "B"] {
            let item = ChecklistItem(title: title, sortIndex: 0)
            store.context.insert(item)
            item.todo = todo
        }
        let before = titles()
        todo.moveChecklistItems(fromOffsets: IndexSet([1]), toOffset: 0)
        #expect(titles() == before.reversed())
        #expect(todo.sortedChecklist.map(\.sortIndex) == [0, 1])
    }

    @Test func deleteRemovesItemFromTodoAndStore() throws {
        add("A", "B", "C")
        todo.deleteChecklistItems(atOffsets: IndexSet([1]), in: store.context)
        #expect(titles() == ["A", "C"])
        try store.context.save()
        #expect(try store.fetch(FetchDescriptor<ChecklistItem>()).map(\.title).sorted() == ["A", "C"])
    }

    @Test func deletingTodoDeletesItsChecklist() throws {
        add("A", "B")
        try store.context.save()
        store.context.delete(todo)
        try store.context.save()
        #expect(try store.fetch(FetchDescriptor<ChecklistItem>()).isEmpty)
    }
}
