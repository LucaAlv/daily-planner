import SwiftData

/// Every model in the store, in one place: the app, its previews and the
/// tests build their containers from this list, so a new model can't be left
/// out of one of them.
enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        Todo.self, ChecklistItem.self, Block.self, DayReview.self, Goal.self, PeriodPlan.self,
    ]

    static var schema: Schema { Schema(models) }

    /// An empty in-memory store, for previews and tests.
    static func inMemoryContainer() throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }
}
