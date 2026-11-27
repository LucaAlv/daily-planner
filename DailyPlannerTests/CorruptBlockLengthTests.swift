import Foundation
import SwiftData
import Testing

/// A corrupt synced `plannedMinutes` used to overflow wherever a block's end
/// was worked out, trapping the Today and Plan timelines on every launch.
@Suite("Corrupt block length")
struct CorruptBlockLengthTests {
    let store: Store

    init() throws { store = try Store() }

    /// Lengths and the clamped length they count as.
    @Test(arguments: [(Int.max, 1440), (0, 1), (-30, 1), (90, 90)] as [(Int, Int)])
    func endMinuteUsesTheClampedLength(planned: Int, clamped: Int) {
        let start = 9 * 60
        let block = store.block(store.todo(), day: 1, startMinute: start, plannedMinutes: planned)
        #expect(block.endMinute == start + clamped)
        #expect(block.minuteSpan == start..<start + clamped)
    }

    /// What the Plan tab does on every render.
    @Test func theTimelineRangeWidensWithoutTrapping() {
        let block = store.block(store.todo(), day: 1, startMinute: 9 * 60, plannedMinutes: .max)
        let hours = TimelineHours(start: 8, end: 20).widened(toFit: [block.minuteSpan].compactMap(\.self))
        // Counted as a day: 9:00 to 9:00 the next morning.
        #expect(hours == TimelineHours(start: 8, end: 33))
    }

    @Test func visibleSpanClampsTheLength() {
        let geometry = TimelineGeometry(hours: TimelineHours(start: 8, end: 20))
        #expect(geometry.visibleSpan(start: 9 * 60, minutes: .max) == 9 * 60..<20 * 60)
        #expect(geometry.visibleSpan(start: 9 * 60, minutes: 0) == 9 * 60..<9 * 60 + 1)
    }

    @Test func movingAHugeBlockFailsWithoutTrapping() {
        let block = store.block(store.todo(), day: 1, startMinute: 9 * 60, plannedMinutes: .max)
        #expect(!block.move(toStartMinute: 24 * 60 + 1))
        #expect(block.move(toStartMinute: 0))
    }

    /// A corrupt start isn't drawn (no visible span), and its end saturates
    /// instead of trapping the range widening.
    @Test(arguments: [Int.max - 10, Int.min])
    func aHugeStartDoesntTrap(start: Int) {
        let block = store.block(store.todo(), day: 1, startMinute: start, plannedMinutes: 30)
        #expect(block.endMinute == BlockLength.end(start: start, minutes: 30))
        let span = block.minuteSpan
        #expect(span != nil)
        #expect(TimelineHours(start: 8, end: 20).widened(toFit: [span].compactMap(\.self)).end >= 20)
        #expect(TimelineGeometry(hours: .default).visibleSpan(start: start, minutes: 30) == nil)
    }

    /// `BlockView` builds its VoiceOver steps on every render, so these ran
    /// at launch for a block with a corrupt length.
    @Test func accessibilityStepsClampTheLength() {
        let bounds = 6 * 60..<24 * 60
        #expect(BlockDrag.steppedMinutes(start: 9 * 60, minutes: .max, by: 1, bounds: bounds) == .max)
        #expect(BlockDrag.steppedMinutes(start: 9 * 60, minutes: .max, by: -1, bounds: bounds) == 15 * 60)
        #expect(BlockDrag.steppedStart(start: 9 * 60, minutes: .max, by: 1, bounds: bounds) == 9 * 60)
        #expect(BlockDrag.steppedStart(start: 9 * 60, minutes: .max, by: -1, bounds: bounds) == 6 * 60)
    }

    @Test func dragsClampTheLength() {
        let bounds = 6 * 60..<20 * 60
        #expect(BlockDrag.resizedMinutes(start: 9 * 60, minutes: .max, deltaMinutes: -30, bounds: bounds) == 11 * 60)
        let preview = BlockLift<Int>.Preview(id: 1, kind: .resize, startMinute: 9 * 60, minutes: .max, isAtLimit: false)
        #expect(preview.endMinute == 9 * 60 + 24 * 60)

        let geometry = TimelineGeometry(hours: TimelineHours(start: 6, end: 20))
        let drop = BlockLift<Int>.drop(id: 1, kind: .resize, start: 9 * 60, minutes: .max, translation: 30, geometry: geometry)
        #expect(drop == BlockLift<Int>.Drop(id: 1, kind: .resize, value: 11 * 60))
    }

    @Test func addingSaturatingHoldsAtTheLimits() {
        #expect(Int.max.addingSaturating(1) == .max)
        #expect(Int.min.addingSaturating(-1) == .min)
        #expect(40.addingSaturating(2) == 42)
        #expect(BlockLength.end(start: .max - 10, minutes: 30) == .max)
    }
}
