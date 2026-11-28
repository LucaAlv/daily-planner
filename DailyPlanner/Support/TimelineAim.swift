/// What a timeline scrolls to when its scroll view's geometry changes: as
/// the layout settles over several passes, and when an inset such as the
/// Evening session card comes or goes and changes the visible height.
nonisolated enum TimelineAim: Equatable {
    /// The end a flow landed the page at (`DayFlow`), until the user scrolls.
    case landedEdge
    /// Now, until the user scrolls (`DayTimeline.scrollToNowUntilUserScrolls`).
    case now

    /// A landed page aims at its edge on any change, its content's too. Any
    /// other page aims at now on a new visible height, never on a content
    /// change alone: a drop that changes the hours must not move the view.
    /// Nothing moves under a lifted block, which would land where the grid
    /// slid to rather than where it was let go.
    static func afterGeometryChange(
        heightChanged: Bool, contentChanged: Bool, landed: Bool, isDragging: Bool
    ) -> TimelineAim? {
        guard !isDragging else { return nil }
        if landed, heightChanged || contentChanged { return .landedEdge }
        return heightChanged ? .now : nil
    }
}
