import Foundation
import SwiftData
import Testing

/// The evening session's page and the weekly periods it keeps past the
/// intro (`SessionProgress`), over an in-memory store. As in
/// `WeeklySessionTests`, the planning day is Sunday and the session plans
/// Saturday 28 November 2026: the goal week from Monday 23 is due, and with
/// it November.
@Suite("Session progress")
struct SessionProgressTests {
    typealias Periods = WeeklySession.SessionPeriods

    let store: Store
    let planningDay = PlanningDay.default

    init() throws { store = try Store() }

    var context: ModelContext { store.context }

    func day(_ day: Int, month: Int = 11) -> CalendarDay {
        CalendarDay(year: 2026, month: month, day: day)
    }

    var week: Range<CalendarDay> { GoalPeriod.week(containing: day(28), planningDay: planningDay) }
    var month: Range<CalendarDay> { GoalPeriod.month(ofWeek: week) }

    /// What's due now, as Plan works it out on each render.
    func due(importReady: Bool = true) throws -> Periods {
        WeeklySession.duePeriods(
            plannedDay: day(28), plans: try context.fetch(FetchDescriptor<PeriodPlan>()).map(\.planned),
            weekly: .default, importReady: importReady
        )
    }

    /// Started: past the intro with what was due then.
    func started() throws -> SessionProgress {
        var progress = SessionProgress()
        progress.go(to: .review, due: try due())
        return progress
    }

    // Value: protects=the intro offering the weekly pages only once the store has heard from iCloud (PR 107's hold, through the new duePeriods); fails_when=duePeriods ignores importReady or drops the month; why_new=duePeriods and SessionProgress are new; seam=WeeklySession.duePeriods, SessionProgress; no_claim=when the import is ready (LaunchImportTests)
    /// On the intro what's due is live: nothing until the import is ready,
    /// then the week and its month.
    @Test func onTheIntroNothingIsDueUntilTheImportIsReady() throws {
        let progress = SessionProgress()
        #expect(progress.periods(due: try due(importReady: false)) == Periods())
        #expect(progress.periods(due: try due()) == Periods(week: week, month: month))
    }

    // Value: protects=a session started over (Back to the intro, Done, a new planned day) working out what's due afresh; fails_when=go keeps the pins on entering the intro, or pins on a move between later pages; why_new=the pins are new; seam=SessionProgress; no_claim=that PlanView routes each page change through go (read in the diff)
    /// Leaving the intro pins what was due; moving between later pages
    /// keeps it; Back to the intro, Done and a restart (each a `go(to:
    /// .intro)`) clear it.
    @Test func leavingTheIntroPinsTheDuePeriodsAndReturningClearsThem() throws {
        var progress = try started()
        #expect(progress.pinned == Periods(week: week, month: month))
        progress.go(to: .monthGoals, due: Periods())
        #expect(progress.page == .monthGoals)
        #expect(progress.periods(due: Periods()) == Periods(week: week, month: month))

        progress.go(to: .intro, due: Periods(week: week, month: month))
        #expect(progress.page == .intro)
        #expect(progress.pinned == nil)
        #expect(progress.periods(due: Periods()) == Periods())
    }

    // Value: protects=the weekly pages staying while a return from the background holds the import again mid-session (the old page != .intro rule in PlanView.weekState, untested there); fails_when=periods(due:) follows what's due past the intro; why_new=the rule moved out of the view; seam=SessionProgress; no_claim=that the hold comes back on a return (LaunchImportTests)
    /// Back from the background the import holds again and nothing reads as
    /// due, but the pages the session started with stay.
    @Test func pastTheIntroAReturnsHoldKeepsThePages() throws {
        let progress = try started()
        let held = try due(importReady: false)
        #expect(held == Periods())
        #expect(progress.periods(due: held) == Periods(week: week, month: month))
    }

    // Value: protects=a weekly page not going blank when another device's plan for the week or month lands mid-session, after a hold the cap ended (TODOS "Import hold, smaller follow-ups": PlanView.weekState recomputed dueWeek live, so the plan made it nil and .weekGoals rendered nothing); fails_when=periods(due:) follows what's due past the intro; why_new=no test covered a plan arriving mid-session; seam=SessionProgress; no_claim=that the import brings the plan mid-session in practice, or how PlanView draws the page
    /// The cap ended the hold, the session started, and then the import
    /// brought this week's and month's plans from the Mac: nothing reads as
    /// due any more, and Goals for the Month and for the Week still show.
    @Test func pastTheIntroAPlanFromAnotherDeviceKeepsThePages() throws {
        let progress = try started()
        context.insert(PeriodPlan(horizon: .month, periodStart: day(1)))
        context.insert(PeriodPlan(horizon: .week, periodStart: day(23)))
        let planned = try due()
        #expect(planned == Periods())
        #expect(progress.periods(due: planned) == Periods(week: week, month: month))
    }

    // Value: protects=the session's words naming the goals the pinned pages set (eng review D5); fails_when=the words follow what's due rather than the pages past the intro; why_new=new rule; seam=SessionProgress, EveningWords; no_claim=which views show the goals phrase past the intro
    /// Past the intro the words follow the pages shown, not what's due.
    @Test func pastTheIntroTheWordsFollowThePinnedPages() throws {
        let progress = try started()
        context.insert(PeriodPlan(horizon: .week, periodStart: day(23)))
        let shown = progress.periods(due: try due())
        let words = EveningWords(
            reviewDays: [], planDay: day(28), today: day(27), setsWeekGoals: shown.week != nil,
            setsMonthGoals: shown.month != nil
        )
        #expect(words.goalsPhrase == "the month's and week's goals")
    }
}
