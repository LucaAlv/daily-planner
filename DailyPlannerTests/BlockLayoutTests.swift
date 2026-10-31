import Testing

@Suite("Block layout")
struct BlockLayoutTests {
    /// Spans from (id, start, minutes) in wall-clock minutes.
    func columns(_ spans: [(Int, Int, Int)]) -> [Int: BlockLayout.Slot] {
        BlockLayout.columns(for: spans.map { BlockLayout.Span(id: $0.0, start: $0.1, minutes: $0.2) })
    }

    func slot(_ column: Int, of count: Int) -> BlockLayout.Slot {
        BlockLayout.Slot(column: column, columnCount: count)
    }

    @Test func noSpansGiveNoSlots() {
        #expect(columns([]).isEmpty)
    }

    @Test func singleSpanTakesTheWholeWidth() {
        #expect(columns([(1, 540, 30)]) == [1: slot(0, of: 1)])
    }

    @Test func twoOverlappingSpansSitSideBySide() {
        #expect(columns([(1, 540, 60), (2, 570, 60)]) == [1: slot(0, of: 2), 2: slot(1, of: 2)])
    }

    @Test func touchingSpansShareAColumn() {
        #expect(columns([(1, 540, 30), (2, 570, 30)]) == [1: slot(0, of: 1), 2: slot(0, of: 1)])
    }

    /// A–B and B–C overlap, A and C don't: one cluster of 2 columns, C reuses column 0.
    @Test func chainFormsOneCluster() {
        let result = columns([(1, 540, 60), (2, 570, 60), (3, 600, 60)])
        #expect(result == [1: slot(0, of: 2), 2: slot(1, of: 2), 3: slot(0, of: 2)])
    }

    @Test func equalStartsPutTheLongerFirstThenOrderById() {
        let result = columns([(3, 540, 30), (2, 540, 30), (1, 540, 60)])
        #expect(result == [1: slot(0, of: 3), 2: slot(1, of: 3), 3: slot(2, of: 3)])
    }

    @Test func threeWayOverlapGivesThreeColumns() {
        let result = columns([(1, 540, 90), (2, 555, 60), (3, 570, 30)])
        #expect(result == [1: slot(0, of: 3), 2: slot(1, of: 3), 3: slot(2, of: 3)])
    }

    @Test func separateClustersKeepTheirOwnCounts() {
        let result = columns([(1, 540, 60), (2, 570, 60), (3, 720, 30)])
        #expect(result == [1: slot(0, of: 2), 2: slot(1, of: 2), 3: slot(0, of: 1)])
    }

    /// Blocks are drawn at their true height (no minimum), so short back-to-back
    /// blocks don't collide.
    @Test func backToBackShortBlocksShareAColumn() {
        #expect(columns([(1, 540, 15), (2, 555, 15)]) == [1: slot(0, of: 1), 2: slot(0, of: 1)])
    }

    /// A non-positive duration lays out as one minute, so the block still
    /// occupies a column and overlaps what starts with it.
    @Test(arguments: [0, -15])
    func nonPositiveDurationCountsAsOneMinute(minutes: Int) {
        #expect(columns([(1, 540, minutes), (2, 540, 30)]) == [2: slot(0, of: 2), 1: slot(1, of: 2)])
        #expect(columns([(1, 540, minutes), (2, 541, 30)]) == [1: slot(0, of: 1), 2: slot(0, of: 1)])
    }
}
