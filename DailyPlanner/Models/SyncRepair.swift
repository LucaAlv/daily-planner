import Foundation
import os
import SwiftData

/// Puts back two rules that sync between devices can break, since each
/// device writes on its own and CloudKit only merges records:
/// - A dropped task never keeps an open block. One device drops the task
///   while another plans it: the block arrives open on a cancelled task.
///   It's closed as dropped, as the Drop would have done (issue #11).
/// - One block per `id`. Review's Tomorrow on two devices adds the same
///   block (`Block.carryID(from:)`) on each, and duplicate ids would share a
///   review choice and a row. The copy with the smallest `copyID` stays,
///   taking the strongest decision any copy holds (done first: `mergeRank`)
///   and a done copy's confirmed time, else, all still open, what the
///   others changed since the carry (`takeEdits`), and the others are
///   deleted. `copyID` never changes, so every device keeps the same copy.
///
/// Both changes come out the same on every device, so running it on several
/// at once is safe. The app runs it at launch and after store changes.
/// It saves only its own changes: with other unsaved changes in the context
/// it does nothing (`Result.skipped`) and the app runs it after the next
/// save, so neither its save nor a failed save's rollback touches the
/// user's edits.
nonisolated enum SyncRepair {
    struct Result: Equatable {
        var closed = 0
        var merged = 0
        /// Not run: the context had unsaved changes.
        var skipped = false
        var changed: Bool { closed + merged > 0 }
    }

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "SyncRepair")

    @discardableResult
    static func run(in context: ModelContext) throws -> Result {
        var result = Result()
        guard !context.hasChanges else {
            result.skipped = true
            return result
        }
        // A fetch that fails partway rolls back too, so no half-done repair
        // is left pending for the user's next save to carry along.
        do {
            result.closed = try closeOpenBlocksOfDroppedTasks(in: context)
            result.merged = try mergeDuplicateBlocks(in: context)
            guard result.changed else { return result }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        logger.info("Closed \(result.closed, privacy: .public) blocks of dropped tasks, merged \(result.merged, privacy: .public) duplicate blocks")
        return result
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

    private static func mergeDuplicateBlocks(in context: ModelContext) throws -> Int {
        var light = FetchDescriptor<Block>()
        light.propertiesToFetch = [\.id, \.copyID]
        let byID = Dictionary(grouping: try context.fetch(light), by: \.id).filter { $0.value.count > 1 }
        var merged = 0
        for copies in byID.values {
            let sorted = copies.sorted { $0.copyID.uuidString < $1.copyID.uuidString }
            let keeper = sorted[0]
            // Two copies with one `copyID` (rows from before it existed) give
            // no order every device agrees on, and deleting by a local order
            // could delete both. Never made by a carry, so they stay.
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
            // Done without a confirmed time: another done copy's time stays.
            if keeper.outcome == .done, keeper.actualMinutes == nil,
               let timed = others.first(where: { $0.outcome == .done && $0.actualMinutes != nil }) {
                keeper.actualMinutes = timed.actualMinutes
            }
            for copy in sorted.dropFirst() {
                copy.todo?.blocks?.removeAll { $0 === copy }
                context.delete(copy)
                merged += 1
            }
        }
        return merged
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
        let calendar = Calendar.current
        if let label = source.movedTo.map({ calendar.startOfDay(for: $0) }),
           calendar.startOfDay(for: day) != label,
           let onLabel = others.first(where: { calendar.startOfDay(for: $0.day) == label }) {
            day = onLabel.day
        }
    }
}
