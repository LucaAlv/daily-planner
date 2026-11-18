import CoreGraphics

/// The touch target of a selected block's resize grabber, like the handles on
/// a selected event in Calendar: a square of `side` points, centred on the
/// block's bottom edge where the grabber is drawn. It reaches at most half
/// the block's height inside, so the top half of a short block still takes
/// its taps and holds, and the rest hangs past the edge, over whatever lies
/// below. A 15-minute block, about 15 pt tall, gets a full-size target.
nonisolated enum ResizeHandle {
    static func hitRect(blockFrame frame: CGRect, side: CGFloat) -> CGRect {
        let inside = min(side, frame.height) / 2
        return CGRect(x: frame.midX - side / 2, y: frame.maxY - inside, width: side, height: side)
    }
}
