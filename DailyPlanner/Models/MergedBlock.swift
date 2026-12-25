import Foundation
import SwiftData

/// What a day's lists read of a block (`Block.timeline(on:from:)` and its
/// neighbours): a stored block, or a block's copies as merged.
nonisolated protocol DayBlock {
    var id: UUID { get }
    var todo: Todo? { get }
    var day: CalendarDay { get }
    var startMinute: Int? { get }
    var plannedMinutes: Int { get }
    var outcome: Block.Outcome? { get }
    var isOpen: Bool { get }
    var isAnytime: Bool { get }
    var minuteSpan: Range<Int>? { get }
    var clampedPlannedMinutes: Int { get }
}

nonisolated extension Block: DayBlock {}

/// One block, as all its copies in the store say together: what `SyncRepair`
/// makes of them, worked out without writing anything. The repair writes it
/// (`apply()`) and deletes the other copies; Siri, Shortcuts and the MCP
/// server read it (`PlannerActions`), since the repair runs about 2 s after an
/// import, later while edits are unsaved, and never on copies that share a
/// `copyID`. One rule for both, so what they read is what stays.
///
/// Decided from synced fields alone, whatever order the copies are fetched
/// in, so every device with the same copies comes to the same answer.
nonisolated struct MergedBlock: DayBlock {
    /// The copy that stays, whose stored values may differ from these.
    let block: Block
    private(set) var day: CalendarDay
    private(set) var startMinute: Int?
    private(set) var plannedMinutes: Int
    private(set) var outcomeRaw: String?
    private(set) var actualMinutes: Int?
    private(set) var completedAt: Date?
    private(set) var movedTo: CalendarDay?

    var id: UUID { block.id }
    var todo: Todo? { block.todo }
    var outcome: Block.Outcome? { outcomeRaw.flatMap(Block.Outcome.init(rawValue:)) }
    var isOpen: Bool { outcomeRaw == nil }
    var isAnytime: Bool { startMinute == nil }
    var clampedPlannedMinutes: Int { BlockLength.clamped(plannedMinutes) }
    var minuteSpan: Range<Int>? {
        startMinute.map { $0..<BlockLength.end(start: $0, minutes: plannedMinutes) }
    }

    /// `copies` are all the copies of one block, in any order; nil for none.
    ///
    /// The first in `mergeOrder` stays. It takes the strongest decision any
    /// copy holds (`mergeRank`), else, all still open, what the others
    /// changed since the carry (`takeEdits`): since the block it was carried
    /// from, whose own copies count as merged too, as the repair has merged
    /// them by then. Ends, since each source is a step back in the chain.
    ///
    /// Throws when the source can't be looked up, which only a merge of open
    /// copies does: without it the repair would write a wrong merge.
    init?(copies: [Block]) throws {
        let sorted = Self.mergeOrder(copies).map(Self.init(stored:))
        guard let keeper = sorted.first else { return nil }
        let others = Array(sorted.dropFirst())
        self = keeper
        // The strongest decision any copy holds (`mergeRank`), the first in
        // order on a tie, so every device picks the same one.
        let topRank = sorted.map(\.mergeRank).max() ?? 0
        if topRank > 0, let decided = sorted.first(where: { $0.mergeRank == topRank }) {
            take(decided)
        } else if !others.isEmpty,
                  let source = try Self(
                      copies: Self.blocks(ofCopiesOf: keeper.todo).filter { Block.carryID(from: $0.id) == keeper.id }
                  ) {
            takeEdits(from: others, carriedFrom: source)
        }
        // Done, moved or sent to the backlog without a time: another copy
        // with the same outcome keeps its confirmed time or effort. A moved
        // copy and a backlog copy don't rescue each other.
        if [.done, .moved, .backlog].contains(outcome), actualMinutes == nil,
           let timed = others.first(where: { $0.outcomeRaw == outcomeRaw && $0.actualMinutes != nil }) {
            actualMinutes = timed.actualMinutes
        }
    }

    /// The blocks of a task and of its other copies in the store: the source's
    /// copies can hang on any of them, and the repair merges those by id,
    /// whichever that is.
    private static func blocks(ofCopiesOf todo: Todo?) throws -> [Block] {
        guard let todo else { return [] }
        guard let context = todo.modelContext else { return todo.blocks ?? [] }
        let id = todo.id
        let copies = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { $0.id == id }))
        return copies.filter { !$0.isDeleted }.flatMap { $0.blocks ?? [] }.filter { !$0.isDeleted }
    }

    /// One copy's own values. An open one of a dropped task reads as dropped:
    /// the repair closes it so before it merges
    /// (`SyncRepair.closeOpenBlocksOfDroppedTasks`).
    private init(stored block: Block) {
        self.block = block
        day = block.day
        startMinute = block.startMinute
        plannedMinutes = block.plannedMinutes
        outcomeRaw = block.outcomeRaw
        actualMinutes = block.actualMinutes
        completedAt = block.completedAt
        movedTo = block.movedTo
        if block.isOpen, block.todo?.cancelledAt != nil {
            outcomeRaw = Block.Outcome.dropped.rawValue
            actualMinutes = nil
        }
    }

    /// The copy that stays first: the smallest `copyID`, which never changes.
    ///
    /// Copies that share one (rows from before it existed, or a block Undo put
    /// back beside the original, whose deletion is still on its way) go by
    /// their own synced values. Those can change, so the repair never deletes
    /// by them; they only make every device, and every fetch, read such
    /// copies alike. One with a task comes first, since a block without one
    /// isn't listed. Two alike in all of it read the same whichever comes
    /// first.
    static func mergeOrder(_ copies: [Block]) -> [Block] {
        guard copies.count > 1 else { return copies }
        return copies.sorted { lhs, rhs in
            let (left, right) = (lhs.copyID.uuidString, rhs.copyID.uuidString)
            guard left == right else { return left < right }
            let (first, second) = (placementKey(lhs), placementKey(rhs))
            guard first == second else { return first < second }
            return outcomeKey(lhs) < outcomeKey(rhs)
        }
    }

    private static func placementKey(_ block: Block) -> (Int, Int, Int, Int) {
        (block.todo == nil ? 1 : 0, block.dayNumber, block.startMinute ?? -1, block.plannedMinutes)
    }

    private static func outcomeKey(_ block: Block) -> (String, Int, Date, Int) {
        (block.outcomeRaw ?? "", block.actualMinutes ?? -1, block.completedAt ?? .distantPast, block.movedToNumber ?? -1)
    }

    /// Writes the merged values to `copy`, or to the copy that stays: those
    /// that differ.
    func apply(to copy: Block? = nil) {
        let block = copy ?? block
        if block.day != day { block.day = day }
        if block.startMinute != startMinute { block.startMinute = startMinute }
        if block.plannedMinutes != plannedMinutes { block.plannedMinutes = plannedMinutes }
        if block.outcomeRaw != outcomeRaw { block.outcomeRaw = outcomeRaw }
        if block.actualMinutes != actualMinutes { block.actualMinutes = actualMinutes }
        if block.completedAt != completedAt { block.completedAt = completedAt }
        if block.movedTo != movedTo { block.movedTo = movedTo }
    }

    /// How strongly a copy's state wins a merge: a tick beats a carry or a
    /// return to the backlog, which beat a Drop, and any decision beats open.
    /// Done wins so a confirmed tick and its time aren't lost to a copy
    /// that happens to sort first. An outcome from a newer build beats all
    /// of them: this build can't judge it, so it's kept, never overwritten.
    private var mergeRank: Int {
        guard outcomeRaw != nil else { return 0 }
        return switch outcome {
        case .dropped: 1
        case .moved, .backlog: 2
        case .done: 3
        case nil: 4
        }
    }

    /// Another copy's review decision.
    private mutating func take(_ other: MergedBlock) {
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
    private mutating func takeEdits(from others: [MergedBlock], carriedFrom source: MergedBlock) {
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
