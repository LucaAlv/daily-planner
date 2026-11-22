import CoreData
import Foundation
import SwiftData

/// Brings a store older than `SchemaV1` up to it, before `AppMigrationPlan`
/// opens the store.
///
/// A staged migration only opens a store that matches one of its versions.
/// Every build before the plan let SwiftData migrate the store to whatever the
/// models were, lightweight and unversioned, so a device that last ran an
/// older build (one before `Block.copyID`, say) has a store that matches no
/// version, and the container would fail to open. Opening such a store once
/// with the V1 models, unversioned, does what those builds did: it adds the
/// fields since, and then it is V1.
///
/// A store that already matches V1, V2 or V3 is left alone: opening a V2 or V3
/// store with the V1 models would migrate it backwards and drop its days.
enum StoreUpgrade {
    /// Does nothing when there's no store at `url` yet.
    static func bringToV1IfOlder(storeAt url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(
            ofType: NSSQLiteStoreType, at: url, options: nil
        )
        guard !matchesAVersion(metadata) else { return }
        _ = try ModelContainer(
            for: Schema(SchemaV1.models), configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
        )
    }

    /// Whether the store's metadata matches one of the plan's versions.
    static func matchesAVersion(_ metadata: [String: Any]) -> Bool {
        AppMigrationPlan.schemas.contains { version in
            guard let model = NSManagedObjectModel.makeManagedObjectModel(for: version.models) else { return false }
            return model.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata)
        }
    }
}
