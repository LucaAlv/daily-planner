import Foundation
import Testing

@Suite("Plan drop")
struct PlanDropTests {
    let calendar = Calendar.current
    /// Not at midnight, as `shown` and a landing's day needn't be.
    let shown = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 9, minute: 30))!
    let todoID = UUID()

    func landing(item: PlanDragItem?, day: Date? = nil, minute: Double? = nil) -> Landing {
        Landing(item: item, minute: minute, day: day ?? calendar.date(byAdding: .hour, value: 8, to: shown)!)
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
        let nextDay = calendar.date(byAdding: .day, value: 1, to: shown)!
        #expect(route(landing(item: item, day: nextDay)) == .ignore(.otherDay))
        #expect(route(landing(item: item), backlog: [UUID()]) == .ignore(.staleID))
        #expect(route(landing(item: item), accepts: []) == .ignore(.notAccepted))
        #expect(route(landing(item: nil)) == .ignore(.undecodable))
    }
}
