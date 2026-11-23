import CoreData
import Foundation
import SwiftData

/// Brings a store older than `SchemaV1` up to it, before `AppMigrationPlan`
/// opens the store, and refuses a store from a schema this build doesn't know.
///
/// A staged migration only opens a store that matches one of its versions.
/// Every build before the plan let SwiftData migrate the store to whatever the
/// models were, lightweight and unversioned, so a device that last ran an
/// older build (one before `Block.copyID`, say) has a store that matches no
/// version, and the container would fail to open. Opening such a store once
/// with the V1 models, unversioned, does what those builds did: it adds the
/// fields since, and then it is V1.
///
/// "Matches no version" alone doesn't mean older, though: a store a later
/// build wrote (after a rollback, or a Debug build from another branch on the
/// Mac's debug store) matches none either, and opening it with the V1 models
/// would drop every field V1 lacks, the day numbers among them, without an
/// error. So every store this build opens gets `versionedKey` in its
/// metadata. Builds before the plan never wrote it: a store without it is
/// older than V1, and one with it that matches no version is newer, and is
/// refused (`Refusal`) with the store left as it was.
///
/// A store that already matches V1, V2 or V3 is left alone: opening a V2 or V3
/// store with the V1 models would migrate it backwards and drop its days.
enum StoreUpgrade {
    /// In the store's metadata once a build with the plan has opened it.
    static let versionedKey = "DailyPlannerVersionedSchema"

    /// A store this build can't open without losing data.
    struct Refusal: Error, CustomStringConvertible {
        let url: URL

        var description: String {
            "The store at \(url.path(percentEncoded: false)) was written by a newer build "
                + "(it matches none of this build's schema versions). It was left as it was."
        }
    }

    /// With no store at `url` yet, creates it with the live models and marks
    /// it, so a store this build made is marked from its first launch and is
    /// never taken for one older than V1. Throws `Refusal` for a store from a
    /// newer schema, and changes nothing then.
    static func bringToV1IfOlder(storeAt url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            do {
                _ = try ModelContainer(
                    for: Schema(versionedSchema: SchemaV3.self),
                    configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
                )
            }
            try markVersioned(url, metadata: try metadata(url))
            return
        }
        let metadata = try metadata(url)
        if matchesAVersion(metadata) {
            try markVersioned(url, metadata: metadata)
            return
        }
        guard !isVersioned(metadata) else { throw Refusal(url: url) }
        do {
            _ = try ModelContainer(
                for: Schema(SchemaV1.models), configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
            )
        }
        try markVersioned(url, metadata: try self.metadata(url))
    }

    /// Whether the store's metadata matches one of the plan's versions.
    static func matchesAVersion(_ metadata: [String: Any]) -> Bool {
        AppMigrationPlan.schemas.contains { version in
            guard let model = NSManagedObjectModel.makeManagedObjectModel(for: version.models) else { return false }
            return model.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata)
        }
    }

    /// Whether a build with the plan has opened the store.
    static func isVersioned(_ metadata: [String: Any]) -> Bool {
        metadata[versionedKey] != nil
    }

    private static func metadata(_ url: URL) throws -> [String: Any] {
        try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: url, options: nil)
    }

    /// Writes `versionedKey` unless it's there already, so a launch on a
    /// marked store writes nothing.
    private static func markVersioned(_ url: URL, metadata: [String: Any]) throws {
        guard !isVersioned(metadata) else { return }
        var marked = metadata
        marked[versionedKey] = true
        try NSPersistentStoreCoordinator.setMetadata(
            marked, forPersistentStoreOfType: NSSQLiteStoreType, at: url, options: nil
        )
    }
}
