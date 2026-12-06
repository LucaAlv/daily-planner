import SwiftData

/// Every model in the store, in one place: the app, its previews and the
/// tests build their containers from this list, so a new model can't be left
/// out of one of them. A store written by an older schema converts through
/// `AppMigrationPlan` when the app opens it.
enum AppSchema {
    /// The live models: the latest schema version's (`SchemaV4`).
    static var models: [any PersistentModel.Type] { SchemaV4.models }

    static var schema: Schema { Schema(versionedSchema: SchemaV4.self) }

    /// An empty in-memory store, for previews and tests. Never synced: left
    /// out, the database is the one the app is entitled to.
    static func inMemoryContainer() throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }
}
