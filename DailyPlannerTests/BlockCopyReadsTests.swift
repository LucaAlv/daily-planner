import Foundation
import SwiftData
import Testing

/// Copies of one block that sync left (Review's Tomorrow on two devices, or
/// Undo beside its original), read by Siri, Shortcuts and MCP before
/// `SyncRepair` has merged them: the reads say what they'll say after it.
@Suite("Block copies, read before the repair")
struct BlockCopyReadsTests {
    let store: Store

    init() throws { store = try Store() }

    func actions(_ store: Store) -> PlannerActions {
        PlannerActions(
            context: store.context,
            clock: DayClock(now: { store.now }, dayStartHour: { 6 }, notificationCenter: NotificationCenter()),
            isImportHolding: { false }, settings: { PlannerActionsTests.settings }
        )
    }

    /// What a day plan or a lookup by id says of a block.
    struct Read: Equatable {
        var day: CalendarDay
        var startMinute: Int?
        var minutes: Int
        var outcome: PlanItemOutcome

        init(_ item: PlanItemInfo) {
            (day, startMinute, minutes, outcome) = (item.day, item.startMinute, item.minutes, item.outcome)
        }
    }

    /// Everything the actions say of block `id`: looked up, and on each day.
    struct Reads: Equatable {
        var found: [Read]
        var listed: [[Read]]
        var plannedMinutes: [Int]
    }

    func reads(_ id: UUID, in store: Store) throws -> Reads {
        let actions = actions(store)
        let plans = try (-2...3).map { try actions.dayPlan(on: store.day($0)) }
        return Reads(
            found: try actions.planItems(ids: [id]).map(Read.init),
            listed: plans.map { $0.items.filter { $0.id == id }.map(Read.init) },
            plannedMinutes: plans.map(\.capacity.plannedMinutes)
        )
    }

    /// The n-th `copyID`, in the order `SyncRepair` sorts them.
    func copyID(_ index: Int) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-00000000000\(index)")!
    }

    // Value: protects=a block ticked, sent back or dropped on the copy that goes reads so at once, on the day and at the time that copy holds, and the same after the repair; fails_when=a read takes the kept copy's own outcome or placement (#185); why_new=aBlockCopiedOntoTwoDaysIsListedOnTheKeptCopysDayOnly has open copies only; seam=none; no_claim=which decision should win, SyncRepairTests' part
    @Test(arguments: [Block.Outcome.done, .moved, .backlog, .dropped])
    func aDecisionOnTheOtherCopyIsRead(outcome: Block.Outcome) throws {
        let todo = store.todo()
        let kept = store.block(todo, day: 0, startMinute: 9 * 60)
        kept.copyID = copyID(1)
        let other = store.block(todo, day: 1, startMinute: 14 * 60, plannedMinutes: 45, outcome: outcome)
        other.copyID = copyID(2)
        other.id = kept.id
        try store.context.save()

        let before = try reads(kept.id, in: store)

        let expected = try #require(PlanItemOutcome(rawValue: outcome.rawValue))
        #expect(before.found.map(\.outcome) == [expected])
        #expect(before.found.map(\.day) == [store.day(1)])
        #expect(before.found.map(\.startMinute) == [14 * 60])
        #expect(before.found.map(\.minutes) == [45])
        #expect(before.listed.map(\.count) == [0, 0, 0, outcome == .done ? 1 : 0, 0, 0])
        #expect(!store.context.hasChanges)
        #expect(try SyncRepair.run(in: store.context).merged == 1)
        #expect(try reads(kept.id, in: store) == before)
    }

    // Value: protects=a move or a new length made on the copy that goes, and the day the source's row names, are read before the repair as after it; fails_when=a read leaves out the edits a merge of open copies takes (#185); why_new=aDecisionOnTheOtherCopyIsRead has a closed copy; seam=none; no_claim=whether the label should win over a move (#235)
    @Test func anEditOnTheOtherCopyIsRead() throws {
        let todo = store.todo()
        let source = store.block(todo, day: -1, startMinute: 9 * 60, outcome: .moved)
        source.movedTo = store.day(1)
        let kept = store.block(todo, day: 0, startMinute: 9 * 60)
        kept.copyID = copyID(1)
        let other = store.block(todo, day: 1, startMinute: 15 * 60, plannedMinutes: 45)
        other.copyID = copyID(2)
        for copy in [kept, other] { copy.id = Block.carryID(from: source.id) }
        try store.context.save()

        let before = try reads(kept.id, in: store)

        #expect(before.found.map(\.day) == [store.day(1)])
        #expect(before.found.map(\.startMinute) == [15 * 60])
        #expect(before.found.map(\.minutes) == [45])
        #expect(before.listed.map(\.count) == [0, 0, 0, 1, 0, 0])
        #expect(try SyncRepair.run(in: store.context).merged == 1)
        #expect(try reads(kept.id, in: store) == before)
    }

    // Value: protects=a block still open on a task another device dropped isn't listed, as once the repair closes it; fails_when=a read takes the stored outcome of an open block without its task's; why_new=closesABlockDeliveredAfterADrop checks the repair, not a read; seam=none; no_claim=Get Backlog, which leaves out dropped tasks anyway
    @Test func anOpenBlockOfADroppedTaskReadsAsDropped() throws {
        let todo = store.todo()
        let block = store.block(todo, day: 1)
        todo.cancelledAt = store.now
        try store.context.save()

        let before = try reads(block.id, in: store)

        #expect(before.found.map(\.outcome) == [.dropped])
        #expect(before.listed.map(\.count) == [0, 0, 0, 0, 0, 0])
        #expect(try SyncRepair.run(in: store.context).closed == 1)
        #expect(try reads(block.id, in: store) == before)
    }

    // Value: protects=Complete Task ticks a block on the day and at the time Get Day Plan lists it, and the repair keeps it there; fails_when=it goes by the kept copy's stored day (refused as planned later), or ticks that copy without the merged placement, so the done block moves to a day it wasn't done on; why_new=completeTaskTicksTodaysOpenBlockAndSaves has one copy; seam=none; no_claim=a task that has copies too
    @Test func completeTaskTicksABlockWhereItsCopiesMergeTo() async throws {
        let todo = store.todo()
        let source = store.block(todo, day: -1, startMinute: 9 * 60, outcome: .moved)
        source.movedTo = store.day(0)
        let kept = store.block(todo, day: 1, startMinute: 9 * 60)
        kept.copyID = copyID(1)
        let other = store.block(todo, day: 0, startMinute: 15 * 60)
        other.copyID = copyID(2)
        for copy in [kept, other] { copy.id = Block.carryID(from: source.id) }
        try store.context.save()

        let completed = try await actions(store).completeTask(id: todo.id)

        #expect(completed.tickedOn == store.day(0))
        #expect(!store.context.hasChanges)
        try SyncRepair.run(in: store.context)
        let left = try store.fetch(FetchDescriptor<Block>()).filter { $0.id == kept.id }
        #expect(left.map(\.outcome) == [.done])
        #expect(left.map(\.day) == [store.day(0)])
        #expect(left.map(\.startMinute) == [15 * 60])
    }

    // MARK: Any copies

    /// Always the same numbers for one seed.
    struct Numbers: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    /// A copy's synced values, so two stores can hold the same ones.
    struct Copy {
        var copyID: UUID
        var day: Int
        var startMinute: Int?
        var minutes: Int
        var outcome: Block.Outcome?
        var actualMinutes: Int?
    }

    /// Two to four copies of a carried block. With `sharing`, the first two
    /// have one `copyID`; otherwise all differ.
    func copies(sharing: Bool, _ numbers: inout Numbers) -> [Copy] {
        (0..<Int.random(in: 2...4, using: &numbers)).map { index in
            let outcomes: [Block.Outcome?] = [nil, nil, .done, .moved, .backlog, .dropped]
            let outcome = outcomes.randomElement(using: &numbers)!
            return Copy(
                copyID: copyID(sharing ? max(index, 1) : index),
                day: Int.random(in: -1...2, using: &numbers),
                startMinute: [nil, 9 * 60, 14 * 60].randomElement(using: &numbers)!,
                minutes: [30, 45].randomElement(using: &numbers)!,
                outcome: outcome,
                actualMinutes: outcome == .done ? [nil, 20, 50].randomElement(using: &numbers)! : nil
            )
        }
    }

    // Value: protects=whatever a block's copies disagree on, and in whatever order they're fetched, Get Day Plan and a lookup say before the repair what they say after it, copies the repair leaves alone (one `copyID`) included; fails_when=a read merges by another rule than the repair, or picks among copies with one `copyID` by fetch order (#185); why_new=the tests above have one shape each; seam=none; no_claim=two plans with their own ids on one day, which the repair deletes one of (#150)
    @Test(arguments: [false, true], 0..<20)
    func anyCopiesReadTheSameBeforeAndAfterTheRepair(sharing: Bool, seed: UInt64) throws {
        var numbers = Numbers(state: seed)
        let copies = copies(sharing: sharing, &numbers)
        let sourceID = UUID()
        let id = Block.carryID(from: sourceID)

        func fill(_ store: Store, _ copies: [Copy]) throws {
            let todo = store.todo()
            let source = store.block(todo, day: -2, startMinute: 9 * 60, outcome: .moved)
            source.id = sourceID
            source.movedTo = store.day(1)
            for copy in copies {
                let block = store.block(
                    todo, day: copy.day, startMinute: copy.startMinute, plannedMinutes: copy.minutes,
                    outcome: copy.outcome, actualMinutes: copy.actualMinutes
                )
                block.id = id
                block.copyID = copy.copyID
            }
            try store.context.save()
        }
        try fill(store, copies)
        let otherDevice = try Store()
        try fill(otherDevice, copies.reversed())

        let before = try reads(id, in: store)
        #expect(before.found.count == 1)
        #expect(try reads(id, in: otherDevice) == before)

        #expect(try SyncRepair.run(in: store.context).merged == (sharing ? 0 : copies.count - 1))
        #expect(try reads(id, in: store) == before)
        try SyncRepair.run(in: otherDevice.context)
        #expect(try reads(id, in: otherDevice) == before)
    }
}
