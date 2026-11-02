import CoreTransferable
import Foundation

/// What a backlog row drags onto the Plan tab's timeline: the todo's id.
///
/// A UUID behind a `String` proxy that only this process sees, so there's no
/// custom `UTType` to declare in the Info.plist. A drop resolves the id
/// against the backlog; foreign text from another app fails to parse, or
/// names no backlog todo, and is ignored.
nonisolated struct PlanDragItem: Transferable, Equatable, Sendable {
    let todoID: UUID

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: \.todoID.uuidString) { (string: String) in
            guard let item = PlanDragItem(string: string) else { throw CocoaError(.coderReadCorrupt) }
            return item
        }
        .visibility(.ownProcess)
    }
}

extension PlanDragItem {
    /// Parses a dragged string; nil unless it's a UUID. In an extension, so
    /// the memberwise `init(todoID:)` stays.
    init?(string: String) {
        guard let id = UUID(uuidString: string) else { return nil }
        self.init(todoID: id)
    }
}
