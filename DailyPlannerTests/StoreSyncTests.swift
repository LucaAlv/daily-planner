import CoreData
import Foundation
import SwiftData
import Testing

/// What CloudKit sync needs of the schema and the project: breaking one of
/// these fails at launch on a device or leaves a build silently local.
@Suite("Store sync")
struct StoreSyncTests {
    /// CloudKit refuses to open a store that breaks these, with a crash at
    /// launch in the builds that sync, which tests and simulators never are.
    @Test func theSchemaFollowsCloudKitsRules() throws {
        let model = try #require(NSManagedObjectModel.makeManagedObjectModel(for: AppSchema.models))
        #expect(model.entities.count == AppSchema.models.count)
        for entity in model.entities {
            let name = entity.name ?? "?"
            #expect(entity.uniquenessConstraints.isEmpty, "\(name) has a unique constraint")
            for (key, attribute) in entity.attributesByName {
                #expect(attribute.isOptional || attribute.defaultValue != nil, "\(name).\(key) needs a default")
            }
            for (key, relationship) in entity.relationshipsByName {
                #expect(relationship.isOptional, "\(name).\(key) must be optional")
                #expect(relationship.inverseRelationship != nil, "\(name).\(key) needs an inverse")
                #expect(relationship.deleteRule != .denyDeleteRule, "\(name).\(key) must not deny deletes")
                #expect(!relationship.isOrdered, "\(name).\(key) must not be ordered")
            }
        }
    }

    /// The test process has no entitlements, as an unsigned build has none:
    /// CloudKit would trap.
    @Test func aBuildWithoutTheEntitlementStaysLocal() {
        #if os(macOS)
        #expect(!StoreSync.isEntitled)
        #endif
        #if os(macOS) || targetEnvironment(simulator)
        #expect(!StoreSync.syncs)
        // The one way the app gets a container, so nothing asks CloudKit for one.
        #expect(StoreSync.cloudKitContainer == nil)
        #endif
    }

    /// A Debug iPhone or iPad app syncs, so sample data and a shifted clock
    /// would reach the owner's other devices.
    @Test func testDataStaysOutOfABuildThatSyncs() {
        let arguments = ["-sampleBacklog", "20", "-clockTime", "21:00", "-seedEvents", "-eveningReminderTest", "5"]
        #expect(StoreSync.ignoredTestArguments(arguments, syncs: true) == ["-sampleBacklog", "-clockTime"])
        #expect(StoreSync.ignoredTestArguments(arguments, syncs: false).isEmpty)
    }

    /// A sample added later must be listed too, or it would sync.
    // Value (extended: -sampleTemplates): protects=the checklist templates' sample, which
    // writes the store, is one of the test data arguments a build that syncs ignores and
    // names; fails_when=a new store-writing sample is left out of `testDataArguments`;
    // why_new=the list was checked only for the samples before templates; seam=none;
    // no_claim=that the seed reaches iCloud (the app also gates it on `allowsTestData`)
    @Test func everySampleThatWritesTheStoreIsListed() {
        #expect(StoreSync.testDataArguments.isSuperset(of: [
            SampleBacklog.launchArgument, SampleBlocks.launchArgument, SampleGoals.launchArgument,
            SampleTemplates.launchArgument,
        ]))
        #expect(!StoreSync.testDataArguments.contains(SampleEvents.launchArgument))
    }

    #if os(macOS) || targetEnvironment(simulator)
    /// A container the code asks for and the app isn't signed for traps on a
    /// device and leaves the Mac local.
    @Test func theEntitlementsNameTheContainer() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "DailyPlanner/DailyPlanner.entitlements")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil)
        let entitlements = try #require(plist as? [String: Any])
        #expect(
            entitlements["com.apple.developer.icloud-container-identifiers"] as? [String] == [StoreSync.containerID]
        )
        #expect(entitlements["com.apple.developer.icloud-services"] as? [String] == ["CloudKit"])
    }
    #endif
}
