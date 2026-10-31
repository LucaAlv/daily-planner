import Foundation

/// Calendar-style columns for overlapping blocks on a day timeline.
///
/// Spans that overlap, directly or through a chain (A–B, B–C), form a cluster.
/// Within a cluster each span takes the first column that's free by its start,
/// and every span gets the cluster's column count, so the cluster splits the
/// width evenly. Touching isn't overlapping: 9:00–9:30 and 9:30–10:00 share a
/// column. Spans are real durations, since blocks are drawn at their true height.
nonisolated enum BlockLayout {
    struct Span<ID: Hashable & Comparable & Sendable>: Sendable {
        let id: ID
        /// Wall-clock minutes after midnight.
        let start: Int
        /// Counted as at least one minute, so a corrupt zero or negative
        /// duration still takes a column.
        let minutes: Int

        var end: Int { start + max(minutes, 1) }
    }

    struct Slot: Equatable, Sendable {
        let column: Int
        let columnCount: Int
    }

    static func columns<ID>(for spans: [Span<ID>]) -> [ID: Slot] {
        // By start, then longer first, then id, so ties lay out the same way every time.
        let sorted = spans.sorted { ($0.start, -$0.end, $0.id) < ($1.start, -$1.end, $1.id) }
        var slots: [ID: Slot] = [:]
        var cluster: [(id: ID, column: Int)] = []
        var columnEnds: [Int] = []
        var clusterEnd = Int.min

        func closeCluster() {
            for member in cluster {
                slots[member.id] = Slot(column: member.column, columnCount: columnEnds.count)
            }
            cluster = []
            columnEnds = []
        }

        for span in sorted {
            if span.start >= clusterEnd {
                closeCluster()
                clusterEnd = span.end
            }
            if let free = columnEnds.firstIndex(where: { $0 <= span.start }) {
                columnEnds[free] = span.end
                cluster.append((span.id, free))
            } else {
                columnEnds.append(span.end)
                cluster.append((span.id, columnEnds.count - 1))
            }
            clusterEnd = max(clusterEnd, span.end)
        }
        closeCluster()
        return slots
    }
}
