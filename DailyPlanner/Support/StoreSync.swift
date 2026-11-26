import Foundation
import SwiftData
#if os(macOS)
import Security
#endif

/// Whether the store syncs through CloudKit's private database.
///
/// Not every build may:
/// - **A simulator and a Debug Mac app never do.** They are for trying things,
///   with sample data and a shifted clock (`-sampleBlocks`,
///   `-clockOffsetDays`), and it would end up in the owner's data on every
///   device. A Debug iPhone or iPad app is the one in use, so it syncs.
/// - **A build without the entitlement can't.** CloudKit traps when it's asked
///   for a container the app isn't entitled to, so an unsigned Mac build
///   (`CODE_SIGNING_ALLOWED=NO`) would crash at launch. On a device every
///   build is signed.
nonisolated enum StoreSync {
    /// Also in `DailyPlanner.entitlements`. Never change it: the data stays
    /// in the container it was synced to.
    static let containerID = "iCloud.de.lucaveh.DailyPlanner"

    static var database: ModelConfiguration.CloudKitDatabase {
        syncs ? .private(containerID) : .none
    }

    static var syncs: Bool {
        #if targetEnvironment(simulator)
        false
        #elseif os(macOS) && DEBUG
        false
        #elseif os(macOS)
        isEntitled
        #else
        true
        #endif
    }

    #if os(macOS)
    /// Whether this process is signed for the container.
    static var isEntitled: Bool {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let containers = SecTaskCopyValueForEntitlement(
            task, "com.apple.developer.icloud-container-identifiers" as CFString, nil
        )
        return (containers as? [String])?.contains(containerID) == true
    }
    #endif
}
