import Foundation

/// A page of the evening session, in the order the session shows them
/// (goals P7): review comes before the week closes, so forgotten ticks count;
/// the month's goals come before the week's, so a week can take a new
/// monthly goal as a suggestion; and the week's goals come before planning,
/// so they're in the backlog's sections.
nonisolated enum SessionPage: Int, Comparable, CaseIterable, Sendable {
    case intro, review, closeGoals, monthGoals, weekGoals, plan, result

    static func < (lhs: SessionPage, rhs: SessionPage) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Which pages a session has, which Back and Next walk. Intro, Plan and Your
/// plan are always there; the rest depend on what waits.
nonisolated struct SessionPages: Equatable, Sendable {
    let pages: [SessionPage]

    /// - `reviews`: a day waits for review, or this session reviewed one (so
    ///   Back still finds the page).
    /// - `closesGoals`: the weekly session is due and a goal from an earlier
    ///   week is open, or this session closed some.
    /// - `setsMonthGoals`: the week's month has no plan yet, or this session
    ///   planned it.
    /// - `setsWeekGoals`: the weekly session is due, or this session did it.
    init(reviews: Bool, closesGoals: Bool, setsMonthGoals: Bool = false, setsWeekGoals: Bool) {
        var pages: [SessionPage] = [.intro]
        if reviews { pages.append(.review) }
        if closesGoals { pages.append(.closeGoals) }
        if setsMonthGoals { pages.append(.monthGoals) }
        if setsWeekGoals { pages.append(.weekGoals) }
        pages += [.plan, .result]
        self.pages = pages
    }

    /// The page Next goes to; nil on the last. By order rather than position,
    /// so a page that left the session while it was shown (its goals were
    /// closed elsewhere) still has a way on.
    func next(after page: SessionPage) -> SessionPage? {
        pages.first { $0 > page }
    }

    /// The page Back goes to; nil on the intro.
    func previous(before page: SessionPage) -> SessionPage? {
        pages.last { $0 < page }
    }
}
