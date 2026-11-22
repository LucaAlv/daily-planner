import Foundation
import Testing

@Suite("Plan drop")
struct PlanDropTests {
    let shown = CalendarDay(year: 2026, month: 3, day: 28)
    let todoID = UUID()

    func landing(item: PlanDragItem?, day: CalendarDay? = nil, minute: Double? = nil) -> Landing {
        Landing(item: item, minute: minute, day: day ?? shown)
    }

    func route(_ landing: Landing, backlog: Set<UUID>? = nil, accepts: Set<PlanDragKind> = [.task]) -> PlanDrop.Route {
        PlanDrop.route(landing, shown: shown, backlogIDs: backlog ?? [todoID], accepts: accepts)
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
        #expect(route(landing(item: nil)) == .ignore(.undecodable))
    }
}
