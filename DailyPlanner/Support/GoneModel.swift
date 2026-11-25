import Foundation
import SwiftData

extension PersistentModel {
    /// Deleted while something still holds it: in this context, or in the
    /// store by another one, as a deletion from another device arrives.
    /// Asks the store, because a model deleted there still reads as neither
    /// `isDeleted` nor without a context here, and its first unread value
    /// traps. Check it before any other read or write of a model a view,
    /// an undo or a delayed action has kept.
    ///
    /// True for a model that was never inserted; false for an inserted one
    /// that isn't saved yet.
    nonisolated var isGone: Bool {
        guard !isDeleted, let modelContext else { return true }
        let own = persistentModelID
        let descriptor = FetchDescriptor<Self>(predicate: #Predicate { $0.persistentModelID == own })
        // A failed fetch says nothing about the model.
        return (try? modelContext.fetchCount(descriptor)) == 0
    }
}
