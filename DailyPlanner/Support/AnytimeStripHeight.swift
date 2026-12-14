import CoreGraphics

/// How tall the Anytime strip draws its rows. Collapsed, it's as tall as its
/// rows up to `visibleRows`, then shows `cappedRows` and scrolls: the part
/// row reads as "more below". Expanded (its arrow), it shows every row up to
/// a limit the page sets, then scrolls with a part row the same way.
nonisolated struct AnytimeStripHeight: Equatable, Sendable {
    let rowHeight: CGFloat
    /// The space between rows.
    let gap: CGFloat
    /// Rows shown collapsed before the strip scrolls.
    let visibleRows: Int
    /// Rows a collapsed strip shows once it scrolls, a part row included.
    let cappedRows: Double

    /// One row and the gap under it.
    private var pitch: CGFloat { rowHeight + gap }

    /// Every row, with gaps between them.
    private func natural(rows: Int) -> CGFloat {
        let count = CGFloat(rows)
        return count * rowHeight + max(count - 1, 0) * gap
    }

    /// Whether some rows are hidden collapsed.
    private func isCapped(rows: Int) -> Bool {
        rows > visibleRows
    }

    /// Whether the arrow is offered: some rows are hidden collapsed, and the
    /// rows shown are tall enough for the arrow under the label (two rows
    /// and a gap), or the arrow would make the strip taller.
    func isExpandable(rows: Int) -> Bool {
        isCapped(rows: rows) && cappedRows * pitch >= natural(rows: 2)
    }

    func collapsed(rows: Int) -> CGFloat {
        isCapped(rows: rows) ? cappedRows * pitch : natural(rows: rows)
    }

    /// Every row while they fit in `maxHeight`; past it, the most rows and a
    /// half that do. Never shorter than collapsed.
    func expanded(rows: Int, maxHeight: CGFloat) -> CGFloat {
        let all = natural(rows: rows)
        guard all > maxHeight else { return all }
        let shown = ((maxHeight / pitch) - 0.5).rounded(.down) + 0.5
        return max(shown * pitch, collapsed(rows: rows))
    }
}
