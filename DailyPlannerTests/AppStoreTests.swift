import CoreData
import Foundation
import SwiftData
import Testing

/// Opening the app's store (`AppStore`): what a store that won't open leaves
/// behind, when it's tried again, and what the screen then says.
@Suite("App store")
struct AppStoreTests {
    private static let activation = Notification.Name("AppStoreTests.activation")
    private let center = NotificationCenter()

    /// A store in a folder of its own, gone when the test ends.
    private func withStoreURL(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "AppStore-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory.appending(path: "DailyPlanner.store"))
    }

    /// The app's store at `url`, opened as the app opens it.
    private func appStore(at url: URL) -> AppStore {
        AppStore(storeURL: url, center: center, activation: Self.activation) {
            try AppStore.openContainer(configuration: configuration(url))
        }
    }

    private func configuration(_ url: URL) -> ModelConfiguration {
        ModelConfiguration(schema: AppSchema.schema, url: url, cloudKitDatabase: .none)
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    private static let garbage = Data("This is not a database. ".utf8) + Data(repeating: 0x5A, count: 8192)

    // MARK: Opening

    @Test func aGoodStoreOpensAndRunsWhatWaitedOnce() throws {
        try withStoreURL { url in
            let store = appStore(at: url)
            let container = try #require(store.container)
            #expect(store.failure == nil)
            var opened: [ModelContainer] = []
            store.whenOpen { opened.append($0) }
            #expect(opened.count == 1)
            #expect(opened.first === container)

            // Open already: neither a retry nor an activation opens it again.
            store.retry()
            center.post(name: Self.activation, object: nil)
            #expect(store.container === container)
            #expect(opened.count == 1)
        }
    }

    @Test func aGarbageFileFailsWithACodeAndKeepsItsBytes() throws {
        try withStoreURL { url in
            try Self.garbage.write(to: url)
            let store = appStore(at: url)
            var runs = 0
            store.whenOpen { _ in runs += 1 }
            store.retry()

            let failure = try #require(store.failure)
            #expect(store.container == nil)
            #expect(failure.kind == .cannotOpen)
            #expect(failure.canRetry)
            #expect(failure.code == "NSCocoaErrorDomain 259")
            #expect(runs == 0)
            #expect(try Data(contentsOf: url) == Self.garbage)
        }
    }

    /// As `DayMigrationTests.aStoreFromANewerSchemaIsRefused`, through the
    /// way the app opens its store.
    @Test func aStoreFromALaterSchemaAsksForAnUpdateAndIsLeftAsItWas() throws {
        try withStoreURL { url in
            do {
                let container = try AppStore.openContainer(configuration: configuration(url))
                container.mainContext.insert(Todo(title: "Task"))
                try container.mainContext.save()
            }
            do {
                _ = try ModelContainer(
                    for: Schema(SchemaLater.models), configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
                )
            }
            let bytes = try Data(contentsOf: url)
            let before = try metadata(url)

            let store = appStore(at: url)
            store.retry()

            let failure = try #require(store.failure)
            #expect(failure.kind == .newerVersion)
            #expect(!failure.canRetry)
            #expect(try Data(contentsOf: url) == bytes)
            #expect(try metadata(url) == before)
        }
    }

    /// Only an update opens it, and an update relaunches the app: another try
    /// would only log the same refusal.
    @Test func aStoreFromALaterSchemaIsNotTriedAgain() throws {
        try withStoreURL { url in
            var tries = 0
            let store = AppStore(storeURL: url, center: center, activation: Self.activation) {
                tries += 1
                throw StoreUpgrade.Refusal(url: url)
            }

            store.retry()
            center.post(name: Self.activation, object: nil)

            #expect(tries == 1)
            #expect(store.failure?.kind == .newerVersion)
        }
    }

    private func metadata(_ url: URL) throws -> NSDictionary {
        try NSPersistentStoreCoordinator.metadataForPersistentStore(
            ofType: NSSQLiteStoreType, at: url, options: nil
        ) as NSDictionary
    }

    /// The code is the innermost error's, as `StoreSyncLog` logs a sync's.
    @Test func theCodeNamesTheInnermostError() {
        let inner = NSError(domain: NSPOSIXErrorDomain, code: 28)
        let middle = NSError(domain: NSCocoaErrorDomain, code: 640, userInfo: [NSUnderlyingErrorKey: inner])
        let outer = NSError(domain: "Outer", code: 1, userInfo: [NSUnderlyingErrorKey: middle])
        #expect(StoreFailure(outer).code == "NSPOSIXErrorDomain 28")
        #expect(StoreFailure(outer).kind == .cannotOpen)
    }

    // MARK: Trying again

    /// A good store takes the garbage's place, as a restored backup would.
    private func replaceWithAGoodStore(_ url: URL) throws {
        let good = url.deletingLastPathComponent().appending(path: "Good.store")
        do {
            let container = try AppStore.openContainer(configuration: configuration(good))
            container.mainContext.insert(Todo(title: "Restored"))
            try container.mainContext.save()
        }
        for suffix in ["", "-wal", "-shm"] {
            let target = URL(filePath: url.path(percentEncoded: false) + suffix)
            let source = URL(filePath: good.path(percentEncoded: false) + suffix)
            try? FileManager.default.removeItem(at: target)
            if exists(source) { try FileManager.default.copyItem(at: source, to: target) }
        }
    }

    @Test func aRetryOnceTheCauseIsGoneOpensTheStore() throws {
        try withStoreURL { url in
            try Self.garbage.write(to: url)
            let store = appStore(at: url)
            var opened: [ModelContainer] = []
            store.whenOpen { opened.append($0) }
            try replaceWithAGoodStore(url)

            store.retry()

            let container = try #require(store.container)
            #expect(try container.mainContext.fetch(FetchDescriptor<Todo>()).map(\.title) == ["Restored"])
            #expect(opened.count == 1)
            #expect(opened.first === container)
            store.retry()
            #expect(store.container === container)
            #expect(opened.count == 1)
        }
    }

    /// `StoreUpgrade` makes an empty store where there is none: tried while
    /// someone is moving a backup into place, that would stand in its way.
    /// For this launch only: the next one starts afresh.
    @Test func aRetryWhileTheFileIsMovedAwayStaysFailedAndCreatesNone() throws {
        try withStoreURL { url in
            try Self.garbage.write(to: url)
            let store = appStore(at: url)
            let failure = try #require(store.failure)
            try FileManager.default.removeItem(at: url)

            store.retry()
            store.retry()

            #expect(store.failure == failure)
            #expect(!exists(url))

            try replaceWithAGoodStore(url)
            store.retry()
            #expect(store.container != nil)
        }
    }

    /// A backup tool can take the file while a try is under way: it was there
    /// as the try began, so no later one makes an empty store in its place.
    @Test func aFileTakenDuringTheFirstTryIsNotReplaced() throws {
        try withStoreURL { url in
            try Self.garbage.write(to: url)
            var tries = 0
            let store = AppStore(storeURL: url, center: center, activation: Self.activation) {
                tries += 1
                if tries == 1 {
                    try FileManager.default.removeItem(at: url)
                    throw CocoaError(.fileReadNoSuchFile)
                }
                return try AppStore.openContainer(configuration: configuration(url))
            }

            store.retry()

            #expect(store.container == nil)
            #expect(tries == 1)
            #expect(!exists(url))
        }
    }

    /// As above, for a file that only turned up after the first try.
    @Test func aFileTakenDuringARetryIsNotReplaced() throws {
        try withStoreURL { url in
            var tries = 0
            let store = AppStore(storeURL: url, center: center, activation: Self.activation) {
                tries += 1
                if tries == 1 { throw CocoaError(.fileWriteOutOfSpace) }
                if tries == 2 {
                    try FileManager.default.removeItem(at: url)
                    throw CocoaError(.fileReadNoSuchFile)
                }
                return try AppStore.openContainer(configuration: configuration(url))
            }
            try Self.garbage.write(to: url)

            store.retry()
            store.retry()

            #expect(store.container == nil)
            #expect(tries == 2)
            #expect(!exists(url))
        }
    }

    /// A failure before there was ever a file (a full disk on the first
    /// launch) has nothing to wait for.
    @Test func aRetryCreatesTheStoreWhenThereNeverWasOne() throws {
        try withStoreURL { url in
            var isFull = true
            let store = AppStore(storeURL: url, center: center, activation: Self.activation) {
                if isFull { throw CocoaError(.fileWriteOutOfSpace) }
                return try AppStore.openContainer(configuration: configuration(url))
            }
            #expect(store.failure?.code == "NSCocoaErrorDomain 640")
            isFull = false
            store.retry()
            #expect(store.container != nil)
        }
    }

    @Test func comingBackToTheAppTriesAFailedStoreAgain() throws {
        try withStoreURL { url in
            try Self.garbage.write(to: url)
            let store = appStore(at: url)
            center.post(name: Self.activation, object: nil)
            #expect(store.failure != nil)

            try replaceWithAGoodStore(url)
            center.post(name: Self.activation, object: nil)
            #expect(store.container != nil)
        }
    }

    // MARK: A locked device

    /// Only data protection's refusal (`EPERM`) counts, which nothing here
    /// can set up: the simulator and the Mac don't lock files.
    @Test func onlyDataProtectionReadsAsLocked() throws {
        try withStoreURL { url in
            #expect(!AppStore.isLockedByDevice(url))
            try Self.garbage.write(to: url)
            #expect(!AppStore.isLockedByDevice(url))
            try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: url.path(percentEncoded: false))
            #expect(!AppStore.isLockedByDevice(url))
        }
    }

    // MARK: Wording

    private nonisolated static let failures = [
        StoreFailure(CocoaError(.fileReadCorruptFile)),
        StoreFailure(StoreUpgrade.Refusal(url: URL(filePath: "/DailyPlanner.store"))),
    ]

    @Test func theWordingFollowsTheApprovedTable() {
        let cannotOpen = Self.failures[0], newer = Self.failures[1]
        #expect(cannotOpen.title == "Couldn't Open Your Data")
        #expect(cannotOpen.message(on: .macOS) == "Daily Planner couldn't open your tasks and plans. It didn't delete anything. Try again. If it keeps happening, check that your device has free storage, then restart it.")
        #expect(newer.title == "Update Daily Planner")
        #expect(newer.message(on: .macOS) == "Your data was saved by a newer version of the app. Daily Planner didn't delete anything. Update it to open your data.")
    }

    /// Deleting the app deletes the store on iPhone and iPad, not on the Mac.
    @Test(arguments: failures)
    func onlyIPhoneAndIPadWarnAgainstDeletingTheApp(failure: StoreFailure) {
        let warning = " Don't delete the app: that deletes the data on this device."
        #expect(failure.message(on: .iOS) == failure.message(on: .macOS) + warning)
        #expect(!failure.message(on: .macOS).contains("delete the app"))
    }

    @Test(arguments: failures, [SyncStatus.Platform.iOS, .macOS])
    func nothingOffersAReset(failure: StoreFailure, platform: SyncStatus.Platform) {
        let text = "\(failure.title) \(failure.message(on: platform))".lowercased()
        for word in ["reset", "erase", "start over", "reinstall"] { #expect(!text.contains(word)) }
    }
}
