import Foundation
import os
import SwiftData

/// Keeps a save that follows a failed one from storing the failed one's new
/// models a second time.
///
/// A failed save leaves its changes pending, and the next save writes them:
/// the app counts on that (`SaveFailureHost`). But SwiftData's store also
/// keeps the failed save's inserts, and writes those too, as further rows with
/// the same `id`: two after one failure, three after two, and still one after
/// the model was deleted or rolled back. Seen on iOS 27.2 and macOS 26.7,
/// where the further ones lack their relationships. A fetch, of anything,
/// clears them. Lists on screen usually fetch in between; Siri, an agent and
/// autosave may not.
///
/// So this fetches when a save starts and the one before it never finished.
/// It watches the context, not the callers, since autosave has none.
final class SaveRetryGuard {
    private weak var context: ModelContext?
    /// A save started and hasn't finished; at the next one's start, it failed.
    private var isSaving = false
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Save")

    /// Watches `context` for as long as this is kept.
    init(_ context: ModelContext) {
        self.context = context
        // No queue: both are posted during `save()`, and a turn later would
        // be after it.
        let center = NotificationCenter.default
        center.addObserver(forName: ModelContext.willSave, object: context, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveStarts() }
        }
        center.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.isSaving = false }
        }
    }

    private func saveStarts() {
        if isSaving {
            Self.logger.notice("Clearing what a failed save left in the store")
            // Any fetch does; there are few templates.
            _ = try? context?.fetchCount(FetchDescriptor<ChecklistTemplate>())
        }
        isSaving = true
    }
}
