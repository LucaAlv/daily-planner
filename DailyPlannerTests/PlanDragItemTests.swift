import Foundation
import Testing

struct PlanDragItemTests {
    @Test func parsesAUUIDString() {
        let id = UUID()
        #expect(PlanDragItem(string: id.uuidString) == PlanDragItem(todoID: id))
        #expect(PlanDragItem(string: id.uuidString.lowercased())?.todoID == id)
    }

    @Test(arguments: ["", "hello", "Buy milk", "12345678-1234-1234-1234", " \(UUID().uuidString)"])
    func rejectsOtherText(_ text: String) {
        #expect(PlanDragItem(string: text) == nil)
    }
}
