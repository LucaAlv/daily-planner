import Foundation
import Testing
import UniformTypeIdentifiers

struct PlanDragItemTests {
    @Test func parsesAUUIDString() {
        let id = UUID()
        #expect(PlanDragItem(string: id.uuidString) == PlanDragItem(todoID: id))
        #expect(PlanDragItem(string: id.uuidString.lowercased())?.source == .task(id))
        #expect(PlanDragItem(todoID: id).kind == .task)
    }

    // Value: protects=a strip row's drag names its block, not a backlog todo, so a drop gives that block a time instead of planning a task; fails_when=the block prefix is dropped or parsed as a todo id; why_new=the payload only carried todos before; seam=none; no_claim=which block an id resolves to
    @Test func parsesAnAnytimeBlock() {
        let id = UUID()
        let item = PlanDragItem(string: "block:\(id.uuidString)")
        #expect(item == PlanDragItem(source: .anytimeBlock(id)))
        #expect(item?.kind == .anytimeBlock)
        #expect(PlanDragItem(source: .anytimeBlock(id)).string == "block:\(id.uuidString)")
        #expect(PlanDragItem(todoID: id).string == id.uuidString)
    }

    @Test(arguments: [
        "", "hello", "Buy milk", "12345678-1234-1234-1234", " \(UUID().uuidString)",
        "block:", "block:Buy milk", "block: \(UUID().uuidString)", "Block:\(UUID().uuidString)", "task:\(UUID().uuidString)",
    ])
    func rejectsOtherText(_ text: String) {
        #expect(PlanDragItem(string: text) == nil)
    }

    // Value: protects=a backlog row's drag payload survives the real Transferable path (todo id out, same id in); fails_when=exporting/importing proxy is changed so a drop can't resolve the todo; why_new=existing tests only call init(string:), never the representation; seam=none; no_claim=the SwiftUI draggable/dropDestination wiring
    @available(macOS 15.2, iOS 18.2, *)
    @Test func roundTripsThroughItsTransferRepresentation() async throws {
        for item in [PlanDragItem(todoID: UUID()), PlanDragItem(source: .anytimeBlock(UUID()))] {
            let data = try await item.exported(as: .planDragItem)
            #expect(String(decoding: data, as: UTF8.self) == item.string)
            #expect(try await PlanDragItem(importing: data, contentType: .planDragItem) == item)
        }
    }

    // Value: protects=bytes that aren't a UUID are refused by the importer, not turned into an item; fails_when=importer stops throwing on non-UUID text; why_new=only init(string:) was covered, not the importer's throw; seam=none; no_claim=which todo a valid UUID resolves to
    @available(macOS 15.2, iOS 18.2, *)
    @Test func importingForeignTextThrows() async {
        await #expect(throws: (any Error).self) {
            try await PlanDragItem(importing: Data("Buy milk".utf8), contentType: .planDragItem)
        }
    }

    // Value: protects=the payload is offered to this process only, never to other apps; fails_when=.visibility(.ownProcess) is dropped; why_new=nothing asserts the visibility; seam=none; no_claim=the actual cross-app drag behavior on screen
    @available(macOS 15.2, iOS 18.2, *)
    @Test func isOnlyOfferedWithinTheProcess() {
        #expect(PlanDragItem.exportedContentTypes(visibility: .all).isEmpty)
        #expect(!PlanDragItem.exportedContentTypes(visibility: .ownProcess).isEmpty)
    }

    // Value: protects=a row dragged onto a text field inserts nothing (plan-tomorrow R13); fails_when=the payload goes back to a String proxy, which exports .utf8PlainText; why_new=nothing asserted the payload's type; seam=none; no_claim=what a given text field does with a non-text drop on screen
    @available(macOS 15.2, iOS 18.2, *)
    @Test func isOfferedOnlyAsItsPrivateTypeNeverAsText() {
        let types = PlanDragItem.exportedContentTypes(visibility: .ownProcess)
        #expect(types == [.planDragItem])
        #expect(!types.contains { $0.conforms(to: .text) })
    }
}
