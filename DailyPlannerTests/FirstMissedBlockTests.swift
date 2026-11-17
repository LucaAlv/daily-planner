import Foundation
import SwiftData
import Testing

/// `Block.firstMissed`, the block Today's move-and-resize tip points at, and
/// whose presence is the tip's rule.
@Suite("First missed block")
struct FirstMissedBlockTests {
    let store: Store

    init() throws { store = try Store() }

    private func firstMissedTitle(nowMinute: Int?) throws -> String? {
        let blocks = Block.timeline(on: store.now, from: try store.fetch())
        return Block.firstMissed(in: blocks, nowMinute: nowMinute)?.todo?.title
    }

    @Test func picksTheEarliestMissedBlock() throws {
        store.block(store.todo("Later"), day: 0, startMinute: 11 * 60)
        store.block(store.todo("Earlier"), day: 0, startMinute: 9 * 60)
        #expect(try firstMissedTitle(nowMinute: 14 * 60) == "Earlier")
    }

    /// Done blocks keep their slot and can't move, so they're never missed.
    @Test func skipsDoneBlocks() throws {
        store.block(store.todo("Done"), day: 0, startMinute: 8 * 60, outcome: .done)
        store.block(store.todo("Missed"), day: 0, startMinute: 10 * 60)
        #expect(try firstMissedTitle(nowMinute: 14 * 60) == "Missed")
    }

    /// Current and upcoming blocks aren't over yet, so the tip waits.
    @Test func noneWhileNothingIsOver() throws {
        store.block(store.todo("Current"), day: 0, startMinute: 13 * 60 + 45, plannedMinutes: 30)
        store.block(store.todo("Upcoming"), day: 0, startMinute: 16 * 60)
        #expect(try firstMissedTitle(nowMinute: 14 * 60) == nil)
    }

    /// A block ending exactly now is over, as `BlockState.missed` draws it.
    @Test func aBlockEndingNowIsMissed() throws {
        store.block(store.todo("Just over"), day: 0, startMinute: 13 * 60 + 30, plannedMinutes: 30)
        #expect(try firstMissedTitle(nowMinute: 14 * 60) == "Just over")
    }

    /// Not today (Plan's tomorrow): nothing is missed.
    @Test func noneWithoutNow() throws {
        store.block(store.todo("Morning"), day: 0, startMinute: 9 * 60)
        #expect(try firstMissedTitle(nowMinute: nil) == nil)
    }

    /// Anytime blocks aren't on the timeline and have no end to be past.
    @Test func ignoresAnytimeBlocks() throws {
        let anytime = store.block(store.todo("Anytime"), day: 0, startMinute: nil)
        #expect(Block.firstMissed(in: [anytime], nowMinute: 23 * 60) == nil)
    }

    /// Two missed blocks at the same start: the timeline's order decides,
    /// so the tip doesn't jump between them as the view redraws.
    @Test func tiesFollowTheTimelineOrder() throws {
        store.block(store.todo("A"), day: 0, startMinute: 9 * 60)
        store.block(store.todo("B"), day: 0, startMinute: 9 * 60)
        let blocks = Block.timeline(on: store.now, from: try store.fetch())
        let first = Block.firstMissed(in: blocks, nowMinute: 14 * 60)
        #expect(first === blocks.first)
        #expect(Block.firstMissed(in: blocks.reversed(), nowMinute: 14 * 60) === first)
    }
}
