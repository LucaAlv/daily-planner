import CoreTransferable
import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// A backlog row or an Anytime strip row on its way to a timeline.
    /// Declared in `UTExportedTypeDeclarations` (`project.yml`). Not text, so
    /// no text field accepts it.
    nonisolated static let planDragItem = UTType(exportedAs: "de.lucaveh.DailyPlanner.plan-drag-item", conformingTo: .data)
}

/// What a drag onto a timeline carries: a backlog row's todo id, or an
/// Anytime strip row's block id.
///
/// UTF-8 bytes under a private type that only this process sees: the bare
/// UUID string for a task, `block:` and the UUID for an anytime block. It
/// used to be plain text, which a text field dropped in as the raw UUID
/// (plan-tomorrow R13). A drop resolves the id against the backlog, the
/// day's open anytime blocks or one of another day; bytes that don't parse
/// throw, and an id that names none is ignored.
nonisolated struct PlanDragItem: Transferable, Equatable, Sendable {
    /// What was dragged.
    enum Source: Equatable, Sendable {
        /// A backlog task, by its todo's id.
        case task(UUID)
        /// An open anytime block on the strip, by its block's id.
        case anytimeBlock(UUID)
    }

    let source: Source

    /// The drag kind a drop target checks against what it takes.
    var kind: PlanDragKind {
        switch source {
        case .task: .task
        case .anytimeBlock: .anytimeBlock
        }
    }

    /// The payload's text, which `init?(string:)` reads back.
    var string: String {
        switch source {
        case .task(let id): id.uuidString
        case .anytimeBlock(let id): Self.blockPrefix + id.uuidString
        }
    }

    fileprivate static let blockPrefix = "block:"

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(contentType: .planDragItem) { item in
            Data(item.string.utf8)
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
    /// A backlog task's drag. In an extension, so the memberwise
    /// `init(source:)` stays.
    init(todoID: UUID) {
        self.init(source: .task(todoID))
    }

    /// Parses a dragged string; nil unless it's a UUID, or `block:` and a UUID.
    init?(string: String) {
        if string.hasPrefix(Self.blockPrefix) {
            guard let id = UUID(uuidString: String(string.dropFirst(Self.blockPrefix.count))) else { return nil }
            self.init(source: .anytimeBlock(id))
        } else {
            guard let id = UUID(uuidString: string) else { return nil }
            self.init(source: .task(id))
        }
    }
}
