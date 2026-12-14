import Foundation
import Testing

@Suite("Plan drop")
struct PlanDropTests {
    let shown = CalendarDay(year: 2026, month: 3, day: 28)
    let todoID = UUID()

    func landing(item: PlanDragItem?, day: CalendarDay? = nil, minute: Double? = nil) -> Landing {
        Landing(item: item, minute: minute, day: day ?? shown)
    }

    let blockID = UUID()

    func route(
        _ landing: Landing, backlog: Set<UUID>? = nil, anytime: Set<UUID>? = nil,
        accepts: Set<PlanDragKind> = [.task, .anytimeBlock]
    ) -> PlanDrop.Route {
        PlanDrop.route(
            landing, shown: shown, backlogIDs: backlog ?? [todoID], anytimeIDs: anytime ?? [blockID], accepts: accepts
        )
    }

    @Test func aBacklogTaskOnTheShownDayIsPlanned() {
        #expect(route(landing(item: PlanDragItem(todoID: todoID))) == .plan(todoID))
        #expect(route(landing(item: PlanDragItem(todoID: todoID), minute: 600)) == .plan(todoID))
    }

    @Test func eachRefusalSaysWhy() {
        let item = PlanDragItem(todoID: todoID)
        #expect(route(landing(item: item, day: shown.next)) == .ignore(.otherDay))
        #expect(route(landing(item: item), backlog: [UUID()]) == .ignore(.staleID))
        #expect(route(landing(item: item), accepts: []) == .ignore(.notAccepted))
        #expect(route(landing(item: item), accepts: [.anytimeBlock]) == .ignore(.notAccepted))
        #expect(route(landing(item: nil)) == .ignore(.undecodable))
    }

    // Value: protects=a strip row dropped on the grid gives that anytime block a time (anytime-blocks D3); fails_when=the route plans a todo for it or drops it; why_new=only backlog tasks were routed; seam=none; no_claim=where on the grid it lands
    @Test func anAnytimeBlockOnTheShownDayIsGivenATime() {
        let item = PlanDragItem(source: .anytimeBlock(blockID))
        #expect(route(landing(item: item, minute: 600)) == .makeTimed(blockID))
    }

    // Value: protects=a strip row is refused where its block can't go: back onto the strip, onto another day after midnight, or once it's no longer an open anytime block; fails_when=any of the checks is skipped for blocks; why_new=blocks are a new payload; seam=none; no_claim=the drop delegate's forbidden cursor
    @Test func anAnytimeBlockIsRefusedWhereItCantGo() {
        let item = PlanDragItem(source: .anytimeBlock(blockID))
        #expect(route(landing(item: item), accepts: [.task]) == .ignore(.notAccepted))
        #expect(route(landing(item: item, day: shown.next)) == .ignore(.otherDay))
        #expect(route(landing(item: item), anytime: [UUID()]) == .ignore(.staleID))
        // A block's id is never taken for a backlog todo's, nor the reverse.
        #expect(route(landing(item: item), backlog: [blockID], anytime: []) == .ignore(.staleID))
        #expect(route(landing(item: PlanDragItem(todoID: blockID)), backlog: [], anytime: [blockID]) == .ignore(.staleID))
    }

    let hours = TimelineHours.day(startingAt: 6)

    // Value: protects=a backlog task lands where it's dropped, before now too (plan-today D7), while an anytime block dropped above now lands on the first line after it and is refused when it can't fit before the day ends (anytime-blocks D4); fails_when=the two kinds share one placement rule; why_new=only tasks were dropped on the grid; seam=none; no_claim=the hover ghost's drawing
    @Test func eachKindIsPlacedByItsOwnRule() {
        let earliest = 14 * 60
        #expect(PlanDrop.start(of: .task, atMinute: 9 * 60, minutes: 30, hours: hours, earliest: earliest) == 9 * 60)
        #expect(PlanDrop.start(of: .anytimeBlock, atMinute: 9 * 60, minutes: 30, hours: hours, earliest: earliest) == earliest)
        #expect(PlanDrop.start(of: .anytimeBlock, atMinute: 16 * 60, minutes: 30, hours: hours, earliest: earliest) == 16 * 60)
        // A later day has no earliest: the block lands where it's dropped.
        #expect(PlanDrop.start(of: .anytimeBlock, atMinute: 9 * 60, minutes: 30, hours: hours, earliest: nil) == 9 * 60)
        // Too late on today to fit before the day's end.
        let late = (6 + 24) * 60 - 15
        #expect(PlanDrop.start(of: .anytimeBlock, atMinute: 9 * 60, minutes: 60, hours: hours, earliest: late) == nil)
        #expect(PlanDrop.start(of: .task, atMinute: 9 * 60, minutes: 60, hours: hours, earliest: late) == 9 * 60)
    }

    // Value: protects=a strip row's drop decoded just after midnight doesn't write a time onto the day that has just ended; fails_when=giveTime places a block on a past day once isToday turns false and the earliest-start rule drops; why_new=review finding (outside voice); seam=PlanDrop; no_claim=the drop delegate's async decode
    @Test func aTimedDropNeedsItsDayNotToHavePassed() {
        let calendar = Calendar.localGregorian
        let noon = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 12))!
        let twoDaysOn = calendar.date(from: DateComponents(year: 2026, month: 3, day: 30, hour: 0, minute: 1))!
        #expect(PlanDrop.takesTimedDrop(on: shown, today: shown, liveToday: shown, now: noon, calendar: calendar))
        #expect(PlanDrop.takesTimedDrop(on: shown.next, today: shown, liveToday: shown, now: noon, calendar: calendar))
        // Midnight passed while the drop decoded: yesterday's page.
        #expect(!PlanDrop.takesTimedDrop(on: shown, today: shown.next, liveToday: shown.next, now: noon, calendar: calendar))
        // Today, with a clock that hasn't caught up (E22).
        #expect(!PlanDrop.takesTimedDrop(on: shown, today: shown, liveToday: shown, now: twoDaysOn, calendar: calendar))
    }

    // Value: protects=on Plan, which turns at midnight, a strip row's drop in the moment before the app hears of the new day (the notice can lag, as after sleep) doesn't give the day that has just ended a time after midnight; fails_when=the drop is judged by the observed today alone; why_new=run-2 review blocker (outside voice): the night after still passed as today; seam=PlanDrop; no_claim=how the page works out today from now
    @Test func aTimedDropNeedsItsDayNotToHavePassedByTheClockEither() {
        let calendar = Calendar.localGregorian
        let justAfterMidnight = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 0, minute: 1))!
        // Plan: by now, today is the next day, whatever the clock last heard.
        #expect(!PlanDrop.takesTimedDrop(
            on: shown, today: shown, liveToday: shown.next, now: justAfterMidnight, calendar: calendar
        ))
        // The Timeline: before its day start the night still belongs to the shown day.
        #expect(PlanDrop.takesTimedDrop(on: shown, today: shown, liveToday: shown, now: justAfterMidnight, calendar: calendar))
    }

    // Value: protects=a strip row dropped on the day that has just become today, in the moment before the app hears of it, starts no earlier than now's next grid line (D4), not at a time already past; fails_when=the earliest start follows the observed today alone; why_new=run-2 pass-3 review blocker (outside voice): the next day's page took a drop at 00:00 at 00:01; seam=PlanDrop; no_claim=how the page works out today from now
    @Test func aTimedDropStartsNoEarlierThanNowOnTheClocksToday() {
        let calendar = Calendar.localGregorian
        let justAfterMidnight = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 0, minute: 1))!
        // Plan's next-day page, today by the clock though the page still
        // has the day before: 00:15, the first line after 00:01.
        #expect(PlanDrop.earliestStart(
            on: shown.next, today: shown, liveToday: shown.next, now: justAfterMidnight, calendar: calendar
        ) == 15)
        // The Timeline's day in its night after: 24:15.
        #expect(PlanDrop.earliestStart(
            on: shown, today: shown, liveToday: shown, now: justAfterMidnight, calendar: calendar
        ) == 1455)
        // A later day has no such limit.
        #expect(PlanDrop.earliestStart(
            on: shown.next.next, today: shown, liveToday: shown.next, now: justAfterMidnight, calendar: calendar
        ) == nil)
    }
}
