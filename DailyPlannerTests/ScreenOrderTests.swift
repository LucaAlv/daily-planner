import Foundation
import Testing

@Suite("Screen order")
struct ScreenOrderTests {
    let goal = UUID()
    let task = UUID()

    /// The Mac: a covered screen isn't told, only a popped one.
    @Test func theMacCoversAScreenSilently() {
        let order = ScreenOrder()
        order.appeared(goal)
        #expect(order.isInFront(goal))
        order.appeared(task)
        #expect(order.isInFront(task) && !order.isInFront(goal))
        order.disappeared(task)
        #expect(order.isInFront(goal))
    }

    /// iOS: the covered screen disappears, and appears again before the one
    /// on top is gone.
    @Test func iOSHidesACoveredScreen() {
        let order = ScreenOrder()
        order.appeared(goal)
        order.appeared(task)
        order.disappeared(goal)
        #expect(order.isInFront(task) && !order.isInFront(goal))
        order.appeared(goal)
        #expect(order.isInFront(goal))
        order.disappeared(task)
        #expect(order.isInFront(goal))
        order.disappeared(goal)
        #expect(!order.isInFront(goal))
    }

    @Test func appearingAgainCountsOnce() {
        let order = ScreenOrder()
        order.appeared(goal)
        order.appeared(goal)
        order.disappeared(goal)
        #expect(!order.isInFront(goal))
    }
}
