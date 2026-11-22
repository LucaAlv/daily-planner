import Testing

/// Which pages an evening session has, and where Back and Next go.
@Suite("Session pages")
struct SessionPagesTests {
    @Test(arguments: [
        (false, false, false, [SessionPage.intro, .plan, .result]),
        (true, false, false, [.intro, .review, .plan, .result]),
        (false, false, true, [.intro, .weekGoals, .plan, .result]),
        (true, false, true, [.intro, .review, .weekGoals, .plan, .result]),
        (false, true, true, [.intro, .closeGoals, .weekGoals, .plan, .result]),
        (true, true, true, [.intro, .review, .closeGoals, .weekGoals, .plan, .result]),
        // Not built by Plan (closing belongs to a week with its goals page),
        // but the order holds for them too.
        (false, true, false, [.intro, .closeGoals, .plan, .result]),
        (true, true, false, [.intro, .review, .closeGoals, .plan, .result]),
    ] as [(Bool, Bool, Bool, [SessionPage])])
    func everyCombinationKeepsTheOrder(
        reviews: Bool, closesGoals: Bool, setsWeekGoals: Bool, expected: [SessionPage]
    ) {
        let pages = SessionPages(reviews: reviews, closesGoals: closesGoals, setsWeekGoals: setsWeekGoals)
        #expect(pages.pages == expected)
    }

    /// A month's first planned week: its goals come between closing and the
    /// week's own.
    @Test(arguments: [
        (false, false, [SessionPage.intro, .monthGoals, .weekGoals, .plan, .result]),
        (true, true, [.intro, .review, .closeGoals, .monthGoals, .weekGoals, .plan, .result]),
    ] as [(Bool, Bool, [SessionPage])])
    func theMonthsGoalsComeBeforeTheWeeks(reviews: Bool, closesGoals: Bool, expected: [SessionPage]) {
        let pages = SessionPages(
            reviews: reviews, closesGoals: closesGoals, setsMonthGoals: true, setsWeekGoals: true
        )
        #expect(pages.pages == expected)
    }

    @Test func nextAndBackWalkTheList() {
        let pages = SessionPages(reviews: true, closesGoals: true, setsMonthGoals: true, setsWeekGoals: true)
        var walked: [SessionPage] = [.intro]
        while let next = pages.next(after: walked[walked.count - 1]) { walked.append(next) }
        #expect(walked == SessionPage.allCases)
        #expect(pages.next(after: .result) == nil)
        #expect(pages.previous(before: .intro) == nil)
        #expect(pages.previous(before: .weekGoals) == .monthGoals)
        #expect(pages.previous(before: .monthGoals) == .closeGoals)
        #expect(pages.next(after: .closeGoals) == .monthGoals)
    }

    /// Without the month's page, closing goes straight to the week's goals.
    @Test func closingGoesToTheWeekWithoutTheMonth() {
        let pages = SessionPages(reviews: false, closesGoals: true, setsWeekGoals: true)
        #expect(pages.next(after: .closeGoals) == .weekGoals)
        #expect(pages.previous(before: .weekGoals) == .closeGoals)
    }

    @Test func aSessionWithoutWeeklyPagesGoesFromReviewToPlan() {
        let pages = SessionPages(reviews: true, closesGoals: false, setsWeekGoals: false)
        #expect(pages.next(after: .review) == .plan)
        #expect(pages.previous(before: .plan) == .review)
        let bare = SessionPages(reviews: false, closesGoals: false, setsWeekGoals: false)
        #expect(bare.next(after: .intro) == .plan)
        #expect(bare.previous(before: .plan) == .intro)
    }

    /// A page shown when it leaves the session (its goals were closed
    /// elsewhere) still has a way back and on.
    @Test func aPageThatLeftTheSessionStillMoves() {
        let pages = SessionPages(reviews: true, closesGoals: false, setsWeekGoals: true)
        #expect(pages.next(after: .closeGoals) == .weekGoals)
        #expect(pages.previous(before: .closeGoals) == .review)
    }
}
