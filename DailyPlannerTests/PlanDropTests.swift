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
}
