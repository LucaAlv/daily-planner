import Foundation
import Observation

/// The backlog task or Anytime row being dragged onto a day, shared by every
/// window, so a drag begun in one Mac window can be dropped in another. Each
/// window keeps a `WindowDrag` for the one it began itself. One app process
/// drags one thing at a time, so there's only ever one.
///
/// Every end names its drag: a late one (a cancel reported after a delay, a
/// prompt that waited, another window's page turn) never clears a drag begun
/// since.
@Observable
final class PlanDragSession {
    nonisolated struct Drag: Equatable, Sendable {
        var id = UUID()
        let title: String
        /// Nil for a task with no estimate yet.
        let minutes: Int?
        let kind: PlanDragKind
        /// An Anytime row's own day; nil for a backlog task.
        let day: CalendarDay?
        /// The task dragged, or the one the row's block belongs to.
        let todoID: UUID
    }

    static let shared = PlanDragSession()

    /// How long a reported end waits before it clears its drag: a drop's own
    /// handler runs only after its payload decodes.
    static let endDelay: Duration = .milliseconds(400)

    private(set) var current: Drag?

    /// A drag began: it replaces whatever was there, which can only be a
    /// leftover whose end was never reported.
    func begin(_ drag: Drag) {
        current = drag
    }

    /// Clears the drag `id` names; nil or an older drag's id does nothing.
    func end(_ id: UUID?) {
        // Compared first: a write notifies every window's day, even when
        // nothing changes.
        guard let id, current?.id == id else { return }
        current = nil
    }

    /// Clears a leftover whoever began it: for a click, which proves no drag
    /// is running. Before iOS 27 and macOS 26 a cancelled drag never says it
    /// ended (`DragEndReader`).
    func endAny() {
        end(current?.id)
    }
}

extension PlanDragSession.Drag {
    /// A backlog row's drag.
    @MainActor init(task todo: Todo) {
        self.init(title: todo.title, minutes: todo.estimateMinutes, kind: .task, day: nil, todoID: todo.id)
    }

    /// An Anytime row's drag; nil for a block without a task, which no strip
    /// shows.
    @MainActor init?(row block: Block) {
        guard let todo = block.todo else { return nil }
        self.init(
            title: todo.title, minutes: block.plannedMinutes, kind: .anytimeBlock, day: block.day, todoID: todo.id
        )
    }
}

/// The drag one window began, if it's still that window's to tidy up after.
struct WindowDrag {
    let session: PlanDragSession
    private(set) var id: UUID?

    init(session: PlanDragSession = .shared) {
        self.session = session
    }

    /// A row's drag began here. Can run twice for one drag (iPad does): the
    /// second takes the first's place.
    mutating func begin(_ drag: PlanDragSession.Drag) {
        session.begin(drag)
        id = drag.id
    }

    // Each of these that returns a Bool says whether this window had the
    // drag, and so has its bubble or drawer to put back.

    /// A drop was handled here, `dragID` the one it was made with: over for
    /// every window. An add passes nil, which ends nothing.
    mutating func handled(_ dragID: UUID?) -> Bool {
        ended(dragID)
    }

    /// The system reported the end of the drag `ended`, which the window
    /// kept when it was told: this comes a moment later.
    mutating func ended(_ ended: UUID?) -> Bool {
        session.end(ended)
        guard let ended, id == ended else { return false }
        id = nil
        return true
    }

    /// The page turned, the view went away or an add was chosen: this
    /// window's drag, if any, is a leftover or has nowhere to go back to.
    mutating func letGo() {
        session.end(id)
        id = nil
    }

    /// A click, which proves no drag is running in any window.
    mutating func clicked() {
        session.endAny()
        id = nil
    }

    /// A strip row's drag ended: no longer this window's to tidy up after,
    /// but still current until the returned id is ended, since its drop may
    /// yet be handled.
    mutating func release() -> UUID? {
        defer { id = nil }
        return id
    }

    /// `session.current` changed: true once when this window's drag is gone,
    /// dropped in another window or replaced by a drag begun there.
    mutating func lost() -> Bool {
        guard let id, session.current?.id != id else { return false }
        self.id = nil
        return true
    }
}
