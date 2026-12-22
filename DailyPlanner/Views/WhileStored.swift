import SwiftData
import SwiftUI

/// A screen showing `model`, until it's deleted: here, in another window, by
/// `SyncRepair`'s merge or by another device. Then it shows nothing and
/// closes, so a detail never stays open on a model that's gone. A screen
/// under another one closes when it's back in front, so the one on top isn't
/// pulled away with it. Everything that pushes a detail on a goal, task or
/// block wraps it in this, also its own Delete, which must not pop a second
/// time.
///
/// A model's `persistentModelID` changes at its first save, which can come
/// long after its screen opened, when the save that made it failed. The screen
/// stays then, with what's typed in it. So content that must start afresh for
/// another model is keyed by `ObjectIdentifier`, not by that ID; the screen
/// holds the model, so no other one can take over its identity.
struct WhileStored<Model: PersistentModel, Content: View>: View {
    private let model: Model
    private let onGone: (() -> Void)?
    private let content: () -> Content

    /// The ID the first save gave the model. Read in `body` only to run it
    /// again then: a view can't change its own `@Query`, so this one makes
    /// `StoredScreen` a new one, on the new ID.
    @State private var savedID: PersistentIdentifier?

    /// `onGone` closes the screen in place of `dismiss`, for one shown from
    /// a binding.
    init(_ model: Model, onGone: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.model = model
        self.onGone = onGone
        self.content = content
    }

    var body: some View {
        let _ = savedID
        StoredScreen(model: model, onGone: onGone, onNewID: { savedID = $0 }, content: content)
    }
}

private struct StoredScreen<Model: PersistentModel, Content: View>: View {
    private let model: Model
    private let onGone: (() -> Void)?
    private let onNewID: (PersistentIdentifier) -> Void
    private let content: () -> Content

    @Environment(\.dismiss) private var dismiss
    /// Set where another screen can cover this one (`goalDestinations`).
    @Environment(ScreenOrder.self) private var screens: ScreenOrder?
    /// Follows deletions by any context, which the model itself doesn't show.
    @Query private var stored: [Model]
    @State private var screen = UUID()
    @State private var isShown = false
    @State private var isClosing = false

    init(
        model: Model, onGone: (() -> Void)?, onNewID: @escaping (PersistentIdentifier) -> Void,
        content: @escaping () -> Content
    ) {
        self.model = model
        self.onGone = onGone
        self.onNewID = onNewID
        self.content = content
        let id = model.persistentModelID
        _stored = Query(filter: #Predicate { $0.persistentModelID == id })
    }

    var body: some View {
        // `isDeleted` for a deletion whose save failed, still pending. An
        // empty query can also be one on the ID from before the first save.
        let isGone = model.isDeleted || (stored.isEmpty && model.isGone)
        ZStack {
            // Not built once it's gone: its first unread value would trap.
            if isGone { Color.clear } else { content() }
        }
        .onAppear {
            isShown = true
            screens?.appeared(screen)
        }
        .onDisappear {
            isShown = false
            screens?.disappeared(screen)
        }
        .onChange(of: isGone && isShown && screens?.isInFront(screen) != false) { _, closes in
            if closes { close() }
        }
        .onChange(of: model.persistentModelID) { _, id in onNewID(id) }
    }

    private func close() {
        guard !isClosing else { return }
        isClosing = true
        if let onGone { onGone() } else { dismiss() }
    }
}

extension View {
    /// For a screen that can cover a `WhileStored` one without being one.
    func countsAsScreen() -> some View { modifier(CountedScreen()) }
}

private struct CountedScreen: ViewModifier {
    @Environment(ScreenOrder.self) private var screens: ScreenOrder?
    @State private var screen = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { screens?.appeared(screen) }
            .onDisappear { screens?.disappeared(screen) }
    }
}

/// The task a tapped block opened, on the Timeline and on Plan. A view of its
/// own, so reading the block here is observed: the detail's block actions
/// follow the block as it changes (Move to Anytime goes once it's anytime).
struct OpenedBlockDetail: View {
    let block: Block
    let actions: (Block) -> [TodoDetailView.BlockAction]
    /// The footer under those actions (Plan's leftover note), read here too
    /// so it follows the block.
    var footnote: (Block) -> String? = { _ in nil }
    /// See `TodoDetailView`: the Timeline's Delete Task.
    var deletesPlannedTask = false
    /// Lets go of the block, which closes the screen.
    let close: () -> Void

    var body: some View {
        WhileStored(block, onGone: close) {
            if let todo = block.todo {
                WhileStored(todo, onGone: close) {
                    // Keyed by the todo, so a second open never reuses the first's drafts.
                    TodoDetailView(
                        todo: todo, blockActions: actions(block), blockFootnote: footnote(block),
                        deletesPlannedTask: deletesPlannedTask
                    )
                    .id(ObjectIdentifier(todo))
                }
            }
        }
    }
}
