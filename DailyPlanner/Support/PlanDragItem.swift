import CoreTransferable
import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// A backlog row on its way to the Plan tab's timeline. Declared in
    /// `UTExportedTypeDeclarations` (`project.yml`). Not text, so no text
    /// field accepts it.
    nonisolated static let planDragItem = UTType(exportedAs: "de.lucaveh.DailyPlanner.plan-drag-item", conformingTo: .data)
}

/// What a backlog row drags onto the Plan tab's timeline: the todo's id.
///
/// The UUID string's UTF-8 bytes under a private type that only this process
/// sees. It used to be plain text, which a text field dropped in as the raw
/// UUID (plan-tomorrow R13). A drop resolves the id against the backlog;
/// bytes that don't parse throw, and an id that names no backlog todo is
/// ignored.
nonisolated struct PlanDragItem: Transferable, Equatable, Sendable {
    let todoID: UUID

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(contentType: .planDragItem) { item in
            Data(item.todoID.uuidString.utf8)
        } importing: { data in
            guard let item = PlanDragItem(string: String(decoding: data, as: UTF8.self)) else {
                throw CocoaError(.coderReadCorrupt)
            }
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
