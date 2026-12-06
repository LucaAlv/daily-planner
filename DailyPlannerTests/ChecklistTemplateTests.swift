import Foundation
import SwiftData
import Testing

@Suite("Checklist templates")
struct ChecklistTemplateTests {
    let store: Store
    let todo: Todo

    init() throws {
        store = try Store()
        todo = store.todo("Pack things")
    }

    func titles() -> [String] { todo.sortedChecklist.map(\.title) }

    func template(_ items: [String], name: String = "Trip home") -> ChecklistTemplate {
        let template = ChecklistTemplate(name: name, items: items)
        store.context.insert(template)
        return template
    }

    // MARK: Adding a template's items to a task

    @Test func itemsGoAfterTheChecklistInTheTemplatesOrderUnticked() {
        todo.addChecklistItem(title: "Book train", in: store.context)
        todo.sortedChecklist.first?.isDone = true
        let added = todo.addChecklistItems(from: template(["Charger", "Laundry", "Gift for Mum"]), in: store.context)
        #expect(added == 3)
        #expect(titles() == ["Book train", "Charger", "Laundry", "Gift for Mum"])
        #expect(todo.sortedChecklist.map(\.isDone) == [true, false, false, false])
        #expect(todo.sortedChecklist.map(\.sortIndex) == [0, 1, 2, 3])
    }

    /// Adding the same template twice, or to a list that already has some of
    /// it ticked off, doesn't double anything up.
    @Test func itemsAlreadyOnTheChecklistAreSkippedWhateverTheirCase() {
        todo.addChecklistItem(title: "charger", in: store.context)
        todo.sortedChecklist.first?.isDone = true
        let trip = template(["Charger", "Laundry"])
        #expect(todo.addChecklistItems(from: trip, in: store.context) == 1)
        #expect(todo.addChecklistItems(from: trip, in: store.context) == 0)
        #expect(titles() == ["charger", "Laundry"])
        #expect(todo.sortedChecklist.map(\.isDone) == [true, false])
    }

    @Test func blankAndRepeatedTemplateItemsAddNothing() {
        let added = todo.addChecklistItems(from: template([" Charger ", "", "  ", "CHARGER", "Laundry"]), in: store.context)
        #expect(added == 2)
        #expect(titles() == ["Charger", "Laundry"])
    }

    /// The items are copies: editing the template later leaves the task alone.
    @Test func changingTheTemplateLaterLeavesTheChecklist() {
        let trip = template(["Charger"])
        todo.addChecklistItems(from: trip, in: store.context)
        trip.items = ["Passport"]
        #expect(titles() == ["Charger"])
    }

    // MARK: Saving a task's checklist as a template

    func save(_ name: String) -> ChecklistTemplate? {
        let existing = (try? store.fetch(FetchDescriptor<ChecklistTemplate>())) ?? []
        return ChecklistTemplate.save(checklistOf: todo, named: name, among: existing, in: store.context)
    }

    @Test func savingKeepsTheChecklistsOrderUnderTheTrimmedName() throws {
        for title in ["Charger", "Laundry"] { todo.addChecklistItem(title: title, in: store.context) }
        todo.sortedChecklist.first?.isDone = true
        let saved = try #require(save("  Trip home \n"))
        #expect(saved.name == "Trip home")
        #expect(saved.items == ["Charger", "Laundry"])
        #expect(try store.fetch(FetchDescriptor<ChecklistTemplate>()).count == 1)
    }

    @Test(arguments: ["", "   "])
    func aBlankNameSavesNothing(name: String) throws {
        todo.addChecklistItem(title: "Charger", in: store.context)
        #expect(save(name) == nil)
        #expect(try store.fetch(FetchDescriptor<ChecklistTemplate>()).isEmpty)
    }

    @Test func anEmptyChecklistSavesNothing() throws {
        #expect(save("Trip home") == nil)
        #expect(try store.fetch(FetchDescriptor<ChecklistTemplate>()).isEmpty)
    }

    /// Saving under a name that's taken, in any case, updates that template
    /// rather than making a second "Trip home".
    @Test func aTakenNameReplacesThatTemplatesItems() throws {
        let old = template(["Passport"])
        todo.addChecklistItem(title: "Charger", in: store.context)
        let saved = try #require(save("trip HOME"))
        #expect(saved === old)
        #expect(old.items == ["Charger"])
        #expect(try store.fetch(FetchDescriptor<ChecklistTemplate>()).count == 1)
        #expect(ChecklistTemplate.named("Trip Home ", among: [old]) === old)
        #expect(ChecklistTemplate.named("Trip abroad", among: [old]) == nil)
    }

    // MARK: Editing a template

    @Test func renamingTrimsAndKeepsTheOldNameWhenBlankOrTaken() {
        let trip = template(["Charger"])
        let other = template(["Passport"], name: "Trip abroad")
        let all = [trip, other]
        #expect(trip.rename(to: " Home for Christmas ", among: all))
        #expect(trip.name == "Home for Christmas")
        #expect(!trip.rename(to: "  ", among: all))
        #expect(!trip.rename(to: "trip ABROAD", among: all))
        #expect(trip.name == "Home for Christmas")
        // Its own name in another case is fine.
        #expect(trip.rename(to: "home for christmas", among: all))
        #expect(trip.name == "home for christmas")
    }

    @Test func addedItemsGoLastTrimmedAndNeverBlankOrTwice() {
        let trip = template(["Charger"])
        #expect(trip.addItem("  Laundry "))
        #expect(!trip.addItem(" "))
        #expect(!trip.addItem("charger"))
        #expect(trip.items == ["Charger", "Laundry"])
    }

    @Test func anItemCanBeRetitledButNotBlankedOrDoubled() {
        let trip = template(["Charger", "Laundy"])
        #expect(trip.retitleItem("Laundy", to: " Laundry "))
        #expect(!trip.retitleItem("Laundry", to: ""))
        #expect(!trip.retitleItem("Laundry", to: "CHARGER"))
        // Its own title in another case is fine.
        #expect(trip.retitleItem("Charger", to: "charger"))
        #expect(trip.items == ["charger", "Laundry"])
    }

    /// A row's edit can arrive after its item went (deleted here, or by
    /// another device): it must not land on the item now in its place.
    @Test func retitlingAnItemThatIsGoneChangesNothing() {
        let trip = template(["Charger", "Laundry", "Towel"])
        trip.deleteItems(atOffsets: IndexSet(integer: 1))
        #expect(!trip.retitleItem("Laundry", to: "Washing"))
        #expect(trip.items == ["Charger", "Towel"])
    }

    @Test(arguments: [
        // `List.onMove` offsets: destination counts positions before removal.
        ([0], 3, ["B", "C", "A"]),
        ([2], 0, ["C", "A", "B"]),
        ([0, 2], 2, ["B", "A", "C"]),
    ] as [([Int], Int, [String])])
    func moveItems(source: [Int], destination: Int, expected: [String]) {
        let trip = template(["A", "B", "C"])
        trip.moveItems(fromOffsets: IndexSet(source), toOffset: destination)
        #expect(trip.items == expected)
    }

    @Test func deleteItems() {
        let trip = template(["A", "B", "C"])
        trip.deleteItems(atOffsets: IndexSet([0, 2]))
        #expect(trip.items == ["B"])
    }

    @Test func templatesAreListedByNameThenAge() {
        let zebra = template([], name: "Zoo trip")
        let trip2 = template([], name: "Trip home")
        trip2.createdAt = store.instant(1)
        let trip1 = template([], name: "trip home")
        trip1.createdAt = store.instant(0)
        let gym = template([], name: "Gym bag 10")
        let gym9 = template([], name: "Gym bag 9")
        #expect(ChecklistTemplate.inOrder([zebra, trip2, trip1, gym, gym9]).map(\ChecklistTemplate.name)
            == ["Gym bag 9", "Gym bag 10", "trip home", "Trip home", "Zoo trip"])
    }
}
