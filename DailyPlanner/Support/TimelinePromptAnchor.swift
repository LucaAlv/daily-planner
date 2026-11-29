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
}
