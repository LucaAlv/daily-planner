import CoreGraphics

/// Where the estimate popover points on the grid (plan-tomorrow D14): the
/// drop slot, held inside the timeline's visible part. A popover can't
/// present at a rect out of view, and the drop would wait with nothing on
/// screen to dismiss, so a slot out of view gets a thin rect on the nearest
/// edge instead.
nonisolated enum TimelinePromptAnchor {
    /// `slot` in the grid's space, clipped to the visible band starting
    /// `visibleTop` down the grid and `visibleHeight` tall. Unchanged until
    /// the scroll view has been measured.
    static func inView(_ slot: CGRect, visibleTop: CGFloat, visibleHeight: CGFloat) -> CGRect {
        guard visibleHeight > 0 else { return slot }
        let bottom = visibleTop + visibleHeight
        if slot.maxY <= visibleTop { return CGRect(x: slot.minX, y: visibleTop, width: slot.width, height: 1) }
        if slot.minY >= bottom { return CGRect(x: slot.minX, y: bottom - 1, width: slot.width, height: 1) }
        let top = max(slot.minY, visibleTop)
        return CGRect(x: slot.minX, y: top, width: slot.width, height: min(slot.maxY, bottom) - top)
    }

    /// Where the popover points with no slot, which a drop can't give
    /// (placement clamps the slot into the range): the block `column`'s
    /// visible bottom edge, so it sits inside the visible grid, below the
    /// Anytime strip, with its arrow over the column. The column's own
    /// bottom when the grid is shorter than the view; the whole column
    /// until the scroll view has been measured.
    static func withoutSlot(column: CGRect, visibleTop: CGFloat, visibleHeight: CGFloat) -> CGRect {
        guard visibleHeight > 0 else { return column }
        let bottom = min(column.maxY, visibleTop + visibleHeight)
        return CGRect(x: column.minX, y: bottom - 1, width: column.width, height: 1)
    }
}
