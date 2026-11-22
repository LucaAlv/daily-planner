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
///   taking a closed copy's outcome if it was still open, and the others
///   are deleted. `copyID` never changes, so every device keeps the same copy.
///
/// Both changes come out the same on every device, so running it on several
/// at once is safe. The app runs it at launch and after each import from
/// iCloud. Saves only when something changed.
nonisolated enum SyncRepair {
    struct Result: Equatable {
        var closed = 0
        var merged = 0
        var changed: Bool { closed + merged > 0 }
    }

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "SyncRepair")

    @discardableResult
    static func run(in context: ModelContext) throws -> Result {
        var result = Result()
        result.closed = try closeOpenBlocksOfDroppedTasks(in: context)
        result.merged = try mergeDuplicateBlocks(in: context)
        guard result.changed else { return result }
        do {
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
            if keeper.isOpen, let decided = sorted.dropFirst().first(where: { !$0.isOpen }) {
                keeper.take(decided)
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
    /// A copy's review decision, for a merge into an open copy.
    func take(_ other: Block) {
        day = other.day
        startMinute = other.startMinute
        plannedMinutes = other.plannedMinutes
        outcomeRaw = other.outcomeRaw
        actualMinutes = other.actualMinutes
        completedAt = other.completedAt
        movedTo = other.movedTo
    }
}
