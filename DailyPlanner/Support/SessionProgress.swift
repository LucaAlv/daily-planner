import Foundation

/// Where the evening session is (`page`), and the weekly periods it keeps
/// once past the intro. Every page change goes through `go(to:due:)`.
///
/// Past the intro the session keeps the week and month it left the intro
/// with. What's due can drop while it runs: a return from the background
/// holds the import again, and an import that lands mid-session (after a
/// hold the cap ended) can bring the week's or month's plan from another
/// device. Either would take away the page being shown and leave it blank.
nonisolated struct SessionProgress: Equatable, Sendable {
    private(set) var page = SessionPage.intro
    /// What was due when the session left the intro; nil on the intro.
    private(set) var pinned: WeeklySession.SessionPeriods?

    /// Shows `newPage`. Leaving the intro pins `due`, the periods due in the
    /// same render as the button tapped; entering it clears them; between
    /// the other pages they stay.
    mutating func go(to newPage: SessionPage, due: WeeklySession.SessionPeriods) {
        if newPage == .intro {
            pinned = nil
        } else if page == .intro {
            pinned = due
        }
        page = newPage
    }

    /// The periods the pages are for: what's due on the intro, what was
    /// pinned past it.
    func periods(due: WeeklySession.SessionPeriods) -> WeeklySession.SessionPeriods {
        pinned ?? due
    }
}
