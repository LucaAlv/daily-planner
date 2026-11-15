import CoreTransferable
import Foundation
import os

/// What a Plan drag carries: a backlog task. PR 3 of the anytime plan adds
/// anytime blocks dragged from the strip. A drop target declares the kinds
/// it takes, and refuses the rest.
nonisolated enum PlanDragKind: Hashable, Sendable {
    case task
}

/// A drop as its target saw it: the decoded payload, where it landed and the
/// day shown, both captured when the drop was performed, before the payload
/// decodes.
nonisolated struct Landing: Sendable {
    /// Nil when the payload didn't decode.
    let item: PlanDragItem?
    /// The unsnapped minute on the timeline; nil on the Anytime strip.
    let minute: Double?
    let day: Date
}

/// The drop rules Plan's timeline and its Anytime strip share, apart from
/// the views so hostless tests reach them.
nonisolated enum PlanDrop {
    nonisolated enum Route: Equatable, Sendable {
        /// Plan this backlog todo.
        case plan(UUID)
        case ignore(Reason)
    }

    /// Why a drop did nothing, for the handlers' debug log.
    nonisolated enum Reason: Equatable, Sendable {
        /// The payload didn't decode (foreign bytes).
        case undecodable
        /// The day shown changed between the drop and its decode (midnight).
        case otherDay
        /// The target doesn't take this kind of payload.
        case notAccepted
        /// The id names nothing the drop could act on any more: the task was
        /// planned or closed meanwhile.
        case staleID
    }

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Plan")

    /// What a drop should do. Days compare by their start, so neither needs
    /// to be at midnight. Every payload is a backlog task's id so far.
    static func route(
        _ landing: Landing, shown: Date, backlogIDs: Set<UUID>, accepts: Set<PlanDragKind>,
        calendar: Calendar = .current
    ) -> Route {
        guard let item = landing.item else { return .ignore(.undecodable) }
        guard calendar.startOfDay(for: landing.day) == calendar.startOfDay(for: shown) else {
            return .ignore(.otherDay)
        }
        guard accepts.contains(.task) else { return .ignore(.notAccepted) }
        guard backlogIDs.contains(item.todoID) else { return .ignore(.staleID) }
        return .plan(item.todoID)
    }

    /// The one decode path both drop delegates use. `perform` gets a
    /// `Landing` on the main actor in every case, its item nil when the bytes
    /// didn't decode (logged with the error's domain and code), so the
    /// handler can still clean up after a drop it can't act on.
    static func load(
        _ provider: NSItemProvider, minute: Double?, day: Date, perform: @escaping @MainActor (Landing) -> Void
    ) {
        _ = provider.loadTransferable(type: PlanDragItem.self) { result in
            var item: PlanDragItem?
            switch result {
            case .success(let decoded):
                item = decoded
            case .failure(let error):
                let error = error as NSError
                logger.error("""
                    A plan drop's payload didn't decode: \(error.domain, privacy: .public) \
                    \(error.code, privacy: .public)
                    """)
            }
            let landing = Landing(item: item, minute: minute, day: day)
            Task { @MainActor in perform(landing) }
        }
    }
}
