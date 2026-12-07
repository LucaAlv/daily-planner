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

    // Value (extended: the reorder): protects=a template keeps the checklist's order as shown,
    // also after its items were dragged into a new one; fails_when=save reads the unordered
    // `checklist` relationship or insertion order instead of `sortedChecklist`; why_new=the
    // items were saved only in the order they were added, which both orders agree on;
    // seam=none; no_claim=items reordered on another device and not yet synced
    @Test func savingKeepsTheChecklistsOrderUnderTheTrimmedName() throws {
        for title in ["Charger", "Laundry", "Gift for Mum"] { todo.addChecklistItem(title: title, in: store.context) }
        todo.sortedChecklist.first?.isDone = true
        todo.moveChecklistItems(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        let saved = try #require(save("  Trip home \n"))
        #expect(saved.name == "Trip home")
        #expect(saved.items == ["Gift for Mum", "Charger", "Laundry"])
        #expect(try store.fetch(FetchDescriptor<ChecklistTemplate>()).count == 1)
    }

    // Value: protects=a template saved from a checklist that has an item twice (in any case)
    // holds it once, so its titles stay unique for the editor's rows and `retitleItem`;
    // fails_when=save stops dropping repeated titles; why_new=no test saves a checklist with a
    // repeat, which `addChecklistItem` allows; seam=none; no_claim=the editor's row identity
    @Test func savingHoldsARepeatedChecklistItemOnce() throws {
        for title in ["Charger", "Laundry", "charger ", "Laundry"] {
            todo.addChecklistItem(title: title, in: store.context)
        }
        let saved = try #require(save("Trip home"))
        #expect(saved.items == ["Charger", "Laundry"])
        #expect(saved.retitleItem("Charger", to: "Phone charger"))
        #expect(saved.items == ["Phone charger", "Laundry"])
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

    /// Two devices can each make a "Trip home", and sync keeps both until
    /// `SyncRepair` merges them. Meanwhile the name finds the oldest, the one
    /// the merge keeps, whatever order the query handed them over in.
    @Test(arguments: [false, true])
    func aNameSharedByTwoTemplatesFindsTheOldest(newerFirst: Bool) {
        let older = template(["Charger"])
        older.createdAt = store.instant(0)
        let newer = template(["Passport"], name: "trip home")
        newer.createdAt = store.instant(1)
        let fetched = newerFirst ? [newer, older] : [older, newer]
        #expect(ChecklistTemplate.named("Trip home", among: fetched) === older)
    }

    // MARK: Merging same-named templates after sync

    func templates() throws -> [ChecklistTemplate] {
        try store.fetch(FetchDescriptor<ChecklistTemplate>())
    }

    /// Made `day` days apart, as on two devices that each made a "Trip home".
    func template(_ items: [String], name: String, madeOn day: Int) -> ChecklistTemplate {
        let template = template(items, name: name)
        template.createdAt = store.instant(day)
        return template
    }

    /// The oldest stays, under its own name, and gets the items only the
    /// others had, after its own and in their order.
    @Test(arguments: [false, true])
    func sameNamedTemplatesMergeIntoTheOldest(insertedNewestFirst: Bool) throws {
        let made: [([String], String, Int)] = [
            (["Charger", "Laundry"], "Trip home", 0),
            (["laundry ", "Gift for Mum"], " trip HOME", 1),
            (["Passport", "Gift for mum", "Charger"], "Trip home", 2),
        ]
        let all = (insertedNewestFirst ? made.reversed() : made).map { template($0.0, name: $0.1, madeOn: $0.2) }
        let oldest = try #require(all.first { $0.createdAt == store.instant(0) })
        let other = template(["Towel"], name: "Gym bag", madeOn: 3)
        try store.context.save()
        let result = try SyncRepair.run(in: store.context)
        #expect(result.mergedTemplates == 2)
        #expect(Set(try templates().map(ObjectIdentifier.init)) == [ObjectIdentifier(oldest), ObjectIdentifier(other)])
        #expect(oldest.name == "Trip home")
        #expect(oldest.items == ["Charger", "Laundry", "Gift for Mum", "Passport"])
        #expect(other.items == ["Towel"])
        #expect(!store.context.hasChanges)
    }

    func id(_ last: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", last))!
    }

    /// Made too close together for every device to agree which is older
    /// (sync may round `createdAt`), so the smaller id stays, whichever was
    /// made first: two devices each keeping its own would delete both.
    @Test(arguments: [false, true])
    func templatesMadeAtOnceMergeIntoTheSmallerID(smallerIDMadeFirst: Bool) throws {
        let small = template(["Charger"], name: "Trip home", madeOn: 0)
        small.id = id(1)
        let large = template(["Passport"], name: "Trip home", madeOn: 0)
        large.id = id(2)
        let later = smallerIDMadeFirst ? large : small
        later.createdAt = later.createdAt.addingTimeInterval(SyncRepair.minimumCopyGap / 2)
        try store.context.save()
        #expect(ChecklistTemplate.named("Trip home", among: [large, small]) === small)
        #expect(try SyncRepair.run(in: store.context).mergedTemplates == 1)
        #expect(try templates().map(\.id) == [small.id])
        #expect(small.items == ["Charger", "Passport"])
    }

    /// Two copies made at once don't stop a third, made days later, from
    /// merging into them.
    @Test func aLaterCopyMergesWhenTheOldestTwoWereMadeAtOnce() throws {
        let small = template(["Charger"], name: "Trip home", madeOn: 0)
        small.id = id(1)
        let large = template(["Passport"], name: "Trip home", madeOn: 0)
        large.id = id(2)
        small.createdAt = large.createdAt.addingTimeInterval(SyncRepair.minimumCopyGap / 2)
        template(["Towel"], name: "Trip home", madeOn: 3).id = id(0)
        try store.context.save()
        #expect(try SyncRepair.run(in: store.context).mergedTemplates == 2)
        #expect(try templates().map(\.id) == [small.id])
        #expect(small.items == ["Charger", "Passport", "Towel"])
    }

    /// Later copies made at once give their items in id order, so every
    /// device ends with the same list whichever it saw made first.
    @Test(arguments: [false, true])
    func laterCopiesMadeAtOnceGiveTheirItemsInIDOrder(smallerIDMadeFirst: Bool) throws {
        let oldest = template(["Charger"], name: "Trip home", madeOn: 0)
        oldest.id = id(9)
        let small = template(["Passport"], name: "Trip home", madeOn: 2)
        small.id = id(1)
        let large = template(["Towel"], name: "Trip home", madeOn: 2)
        large.id = id(2)
        let later = smallerIDMadeFirst ? large : small
        later.createdAt = later.createdAt.addingTimeInterval(SyncRepair.minimumCopyGap / 2)
        try store.context.save()
        #expect(try SyncRepair.run(in: store.context).mergedTemplates == 2)
        #expect(oldest.items == ["Charger", "Passport", "Towel"])
    }

    @Test func differentlyNamedTemplatesStay() throws {
        template(["Charger"], name: "Trip home", madeOn: 0)
        template(["Charger"], name: "Trip abroad", madeOn: 1)
        try store.context.save()
        #expect(try SyncRepair.run(in: store.context) == SyncRepair.Result())
        #expect(try templates().count == 2)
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

    /// Until sync's two "Trip home"s merge, the newer can still be renamed
    /// to its own name in another case, though the name finds the older.
    @Test func theNewerOfTwoSameNamedTemplatesCanChangeItsNamesCase() {
        let older = template(["Charger"], name: "Trip home", madeOn: 0)
        let newer = template(["Passport"], name: "Trip home", madeOn: 1)
        let other = template(["Towel"], name: "Gym bag", madeOn: 2)
        let all = [older, newer, other]
        #expect(newer.rename(to: "Trip Home", among: all))
        #expect(newer.name == "Trip Home")
        #expect(!newer.rename(to: "gym bag", among: all))
        #expect(newer.name == "Trip Home")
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
        trip.deleteItem("Laundry")
        #expect(!trip.retitleItem("Laundry", to: "Washing"))
        #expect(trip.items == ["Charger", "Towel"])
    }

    @Test(arguments: [
        // `List.onMove` offsets: destination counts positions before removal.
        ([0], 3, ["B", "C", "A"]),
        ([2], 0, ["C", "A", "B"]),
        ([0, 2], 2, ["B", "A", "C"]),
        ([1], 1, ["A", "B", "C"]),
        ([1], 2, ["A", "B", "C"]),
    ] as [([Int], Int, [String])])
    func moveItems(source: [Int], destination: Int, expected: [String]) {
        let trip = template(["A", "B", "C"])
        trip.moveItems(fromOffsets: IndexSet(source), toOffset: destination, shown: trip.items)
        #expect(trip.items == expected)
    }

    /// A drag's offsets count the rows as drawn. Another device's list, of
    /// the same length, can arrive mid-drag: the dragged item moves, to
    /// before the row it was dropped on, not the one now at its offset.
    @Test func aMoveFollowsTheItemsAsShown() {
        let trip = template(["C", "A", "B"])
        trip.moveItems(fromOffsets: IndexSet(integer: 0), toOffset: 3, shown: ["A", "B", "C"])
        #expect(trip.items == ["C", "B", "A"])
        trip.moveItems(fromOffsets: IndexSet(integer: 2), toOffset: 0, shown: ["A", "B", "C"])
        #expect(trip.items == ["B", "C", "A"])
    }

    /// A row's Delete can arrive after its item moved or went (here, or on
    /// another device): it deletes that item, never the one now in its place.
    @Test func deletingAnItemByTitleFollowsItAndIgnoresOneThatIsGone() {
        let trip = template(["Charger", "Laundry", "Towel"])
        trip.moveItems(fromOffsets: IndexSet(integer: 2), toOffset: 0, shown: trip.items)
        trip.deleteItem("Laundry")
        #expect(trip.items == ["Towel", "Charger"])
        trip.deleteItem("Laundry")
        #expect(trip.items == ["Towel", "Charger"])
    }

    /// Offsets past the rows drawn, or a dragged item or drop row that's
    /// gone since (another device deleted it): nothing moves, rather than
    /// the app trapping or another item moving.
    @Test(arguments: [
        (["A", "B", "C"], [3], 0),
        (["A", "B", "C"], [0, 4], 1),
        (["A", "B", "C"], [0], 4),
        (["A", "B", "X"], [2], 0),
        (["A", "X", "C"], [2], 1),
    ] as [([String], [Int], Int)])
    func aMoveThatNoLongerFitsChangesNothing(shown: [String], source: [Int], destination: Int) {
        let trip = template(["A", "B", "C"])
        trip.moveItems(fromOffsets: IndexSet(source), toOffset: destination, shown: shown)
        #expect(trip.items == ["A", "B", "C"])
    }

    /// Swipe to delete, by the titles of the rows as drawn: an item that
    /// moved since goes, wherever it is now; one that's gone, or an offset
    /// past the rows, deletes nothing else.
    @Test func swipeToDeleteFollowsTheItemsAsShown() {
        let trip = template(["C", "A", "B"])
        trip.deleteItems(atOffsets: IndexSet([0, 3]), shown: ["A", "B", "C"])
        #expect(trip.items == ["C", "B"])
        trip.deleteItems(atOffsets: IndexSet(integer: 0), shown: ["A", "B"])
        #expect(trip.items == ["C", "B"])
        trip.deleteItems(atOffsets: IndexSet([0, 1]), shown: ["C", "B"])
        #expect(trip.items.isEmpty)
    }

    // Value (extended: same names): protects=two templates with one name, as two devices
    // can make through sync, are listed oldest first; fails_when=the age tiebreak is dropped
    // or inverted; why_new=the names here differed in case, which localizedStandardCompare
    // orders, so the age branch never ran; seam=none; no_claim=how sync makes the duplicates
    @Test func templatesAreListedByNameThenAge() {
        let zebra = template([], name: "Zoo trip")
        let trip2 = template([], name: "Trip home")
        trip2.createdAt = store.instant(1)
        let trip1 = template([], name: "Trip home")
        trip1.createdAt = store.instant(0)
        let gym = template([], name: "Gym bag 10")
        let gym9 = template([], name: "Gym bag 9")
        let ordered = ChecklistTemplate.inOrder([zebra, trip2, trip1, gym, gym9])
        #expect(ordered.map(\ChecklistTemplate.name) == ["Gym bag 9", "Gym bag 10", "Trip home", "Trip home", "Zoo trip"])
        #expect(ordered[2] === trip1 && ordered[3] === trip2)
    }
}
