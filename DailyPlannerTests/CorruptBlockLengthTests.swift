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
        #expect(hours == TimelineHours(start: 8, end: 24))
    }

    @Test func visibleSpanClampsTheLength() {
        let geometry = TimelineGeometry(hours: TimelineHours(start: 8, end: 20))
        #expect(geometry.visibleSpan(start: 9 * 60, minutes: .max) == 9 * 60..<20 * 60)
        #expect(geometry.visibleSpan(start: 9 * 60, minutes: 0) == 9 * 60..<9 * 60 + 1)
    }

    @Test func movingAHugeBlockFailsWithoutTrapping() {
        let block = store.block(store.todo(), day: 1, startMinute: 9 * 60, plannedMinutes: .max)
        #expect(!block.move(toStartMinute: 10 * 60))
        #expect(block.move(toStartMinute: 0))
    }
}
