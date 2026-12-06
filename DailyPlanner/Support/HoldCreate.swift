import Foundation

/// Where a hold on empty timeline space puts a new task. The hold drops a
/// ghost on the grid line at or above the finger, as long as the default
/// length; let go there, and the length is picked afterwards, with the
/// title. Drag on instead, and the hold's cell anchors the task while the
/// finger sizes it, up or down, so one gesture picks the start and the end
/// (`range`). The Mac's drag on empty grid sizes the same way from where it
/// began.
nonisolated enum HoldCreate {
    /// The new block's length until another is picked.
    static let defaultMinutes = 30

    /// How far, in points, the finger travels from where the hold touched
    /// before the drag sizes the task. Wider than a block lift's 3 pt
    /// (`Lift.moveThreshold`): a finger drifts a few points as it lets go,
    /// and that drift has to stay a plain hold, with its chips.
    static let sizingThreshold: CGFloat = 10

    /// Whether a finger `travel` points from where the hold touched, up or
    /// down, sizes the task.
    static func sizes(travel: CGFloat) -> Bool {
        abs(travel) >= sizingThreshold
    }

    /// The start for a hold at `minute` (unsnapped): the grid line at or
    /// before it, so the ghost appears under the finger, kept inside `hours`
    /// and before midnight for a block of `minutes`.
    static func start(atMinute minute: Double, minutes: Int = defaultMinutes, hours: TimelineHours) -> Int {
        let line = (minute / Double(TimeGrid.step)).rounded(.down) * Double(TimeGrid.step)
        return BlockDrag.placedStart(atMinute: line.isFinite ? line : 0, minutes: minutes, hours: hours)
    }

    /// The task a drag sizes, from the hold at `anchor` to the finger at
    /// `finger` (both unsnapped minutes): every grid cell from the one the
    /// hold touched to the one under the finger, in either direction, so
    /// crossing the anchor moves the other edge. A finger on a line is in
    /// the cell below it. At least one step long, inside `hours` and never
    /// past `TimelineHours.latestMinute`. A NaN finger stays at the anchor,
    /// and a NaN anchor is the first line.
    static func range(anchor: Double, to finger: Double, hours: TimelineHours) -> (start: Int, minutes: Int) {
        let step = Double(TimeGrid.step)
        let lower = Double(max(hours.startMinute, 0))
        let upper = Double(min(hours.endMinute, TimelineHours.latestMinute))
        // The start of the cell holding `minute`, its last one held inside.
        func cell(_ minute: Double) -> Double {
            (min(max(minute, lower), max(lower, upper - step)) / step).rounded(.down) * step
        }
        let anchor = anchor.isNaN ? lower : anchor
        let finger = finger.isNaN ? anchor : finger
        let start = min(cell(anchor), cell(finger))
        let end = max(cell(anchor), cell(finger)) + step
        return (Int(start), Int(end - start))
    }
}

extension HoldCreate {
    /// A range of work already done that Log Work Done picks without a
    /// drag, for VoiceOver and Switch Control: two steppers move it and
    /// change its length, a grid step at a time, inside `bounds`, which end
    /// by now. Saved like a drag's log (`Todo.createPlanned(done: true)`).
    nonisolated struct LogRange: Equatable {
        var start: Int
        var minutes: Int
        /// From the timeline's first line to the first line at or after now,
        /// capped at the drawn hours' end.
        let bounds: Range<Int>

        var end: Int { start + minutes }

        /// The `defaultMinutes` ending at the first line at or after
        /// `nowMinute` (9:30–10:00 at 9:58, the slot a drag there marks done
        /// by default), cut at the timeline's start. Nil when not one grid
        /// step of `hours` lies before now. `nowMinute` counts on past
        /// midnight, and can run past `hours`' end before today turns over.
        static func initial(nowMinute: Int, hours: TimelineHours) -> LogRange? {
            let lower = max(hours.startMinute, 0)
            let upper = min(BlockDrag.firstLine(atOrAfter: nowMinute), hours.endMinute, TimelineHours.latestMinute)
            guard upper - lower >= TimeGrid.step else { return nil }
            let start = max(lower, upper - defaultMinutes)
            return LogRange(start: start, minutes: upper - start, bounds: lower..<upper)
        }

        /// The grid steps in an hour, for the Time stepper's hour actions.
        static let hourSteps = 60 / TimeGrid.step

        /// The range `steps` grid lines later (or earlier, below 0), with its
        /// length kept. Each step is one of a block's accessibility moves
        /// (`BlockDrag.steppedStart`), so it stops at the bounds and never
        /// moves against the direction.
        func moved(by steps: Int) -> LogRange {
            var moved = self
            for _ in 0..<abs(steps) {
                moved.start = BlockDrag.steppedStart(
                    start: moved.start, minutes: minutes, by: steps.signum(), bounds: bounds
                )
            }
            return moved
        }

        /// The range a grid line longer (or shorter, below 0), with its start
        /// kept: one of a block's accessibility resizes (`BlockDrag.steppedMinutes`), so
        /// it stays one step long at least and never runs past the bounds. It
        /// stops at a day (`BlockLength.range`), which bounds widened to an
        /// early block can pass after midnight: the block draws no longer, and
        /// a move measures the range by that length.
        func resized(by direction: Int) -> LogRange {
            var resized = self
            let stepped = BlockDrag.steppedMinutes(start: start, minutes: minutes, by: direction, bounds: bounds)
            resized.minutes = min(stepped, max(minutes, BlockLength.range.upperBound))
            return resized
        }

        /// What the Time stepper reads: "9:30 to 10:00", then ", overlapping
        /// Breakfast" (and " and 2 more") when it lands on any of `spans`,
        /// the day's timed blocks and busy events, as `PlanAnnouncement.overlap`
        /// says it. The earliest is named. A span that only touches the range
        /// doesn't overlap it.
        func spokenTime(overlapping spans: [(title: String, span: Range<Int>)], locale: Locale = .current) -> String {
            let time = "\(TimelineHours.label(forMinute: start, locale: locale)) to "
                + TimelineHours.label(forMinute: end, locale: locale)
            let overlapping = spans.filter { $0.span.overlaps(start..<end) }
                .sorted { ($0.span.lowerBound, $0.span.upperBound) < ($1.span.lowerBound, $1.span.upperBound) }
            guard let first = overlapping.first else { return time }
            let more = overlapping.count - 1
            return time + ", overlapping \(first.title)" + (more > 0 ? " and \(more) more" : "")
        }
    }
}
