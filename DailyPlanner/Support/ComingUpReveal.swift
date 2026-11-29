import Foundation

/// When Goals for the Month scrolls to a goal its New Goal just set for a
/// later month, and announces it: once the sheet has finished closing and
/// Coming Up lists the goal, and once only. A save the query reports while
/// the sheet is still closing doesn't scroll under it. A goal for the page's
/// own month, Cancel, a failed save and a goal arriving by sync reveal
/// nothing.
nonisolated struct ComingUpReveal: Equatable, Sendable {
    private var pending: UUID?
    private var closed = false

    /// New Goal opens: an earlier goal that never showed up is forgotten.
    mutating func sheetOpened() {
        pending = nil
        closed = false
    }

    /// The sheet saved the goal `id`, starting `periodStart`, on the page
    /// for `page`.
    mutating func added(_ id: UUID, periodStart: CalendarDay?, page: Range<CalendarDay>) {
        guard let periodStart, !page.contains(periodStart) else { return }
        pending = id
    }

    mutating func sheetClosed() {
        closed = true
    }

    /// The goal to reveal now that Coming Up lists `ids`, if any; taken, so
    /// it's revealed once.
    mutating func take(listed ids: [UUID]) -> UUID? {
        guard closed, let pending, ids.contains(pending) else { return nil }
        self.pending = nil
        return pending
    }
}
