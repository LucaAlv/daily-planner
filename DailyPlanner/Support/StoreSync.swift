import CloudKit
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

    /// The one container the app asks CloudKit about (the account status),
    /// made once, on first use; nil in a build that doesn't sync, where
    /// `CKContainer(identifier:)` would trap. Never make one anywhere else.
    static let cloudKitContainer: CKContainer? = syncs ? CKContainer(identifier: containerID) : nil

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

    /// The DEBUG launch arguments that write sample data or shift the clock,
    /// which writes days under the wrong date. A Debug iPhone or iPad app
    /// syncs, so they would reach the owner's data on every device: a fresh
    /// install's store is empty until the first import, so even the samples
    /// that need an empty store would go in. The calendar's sample events
    /// (`-seedEvents`) never reach the store.
    static let testDataArguments: Set<String> = [
        "-sampleBacklog", "-sampleBlocks", "-sampleGoals", "-sampleTemplates",
        "-clockOffsetDays", "-clockOffsetMinutes", "-clockTime",
    ]

    /// The test data arguments to ignore: all of them in a build that
    /// syncs, none in one that stays local.
    static func ignoredTestArguments(_ arguments: [String], syncs: Bool) -> [String] {
        syncs ? arguments.filter(testDataArguments.contains) : []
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
