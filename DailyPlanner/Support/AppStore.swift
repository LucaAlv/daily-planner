import Foundation
import Observation
import os
import SwiftData
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Why the app's store didn't open, and what the screen then says
/// (`StoreFailureView`). Never offers to reset or delete anything: the store
/// is still on disk, and a later try or an update can open it.
nonisolated struct StoreFailure: Error, Equatable {
    enum Kind {
        /// A newer build wrote it (`StoreUpgrade.Refusal`): only an update
        /// opens it.
        case newerVersion
        case cannotOpen
    }

    /// Under the button after a tap on Try Again that didn't help.
    static let stillFailed = "Still couldn't open it."

    let kind: Kind
    /// The innermost error's domain and code, as `StoreSyncLog` logs a
    /// sync's: "NSCocoaErrorDomain 259".
    let code: String

    init(_ error: any Error) {
        kind = error is StoreUpgrade.Refusal ? .newerVersion : .cannotOpen
        var inner = error as NSError
        while let next = inner.userInfo[NSUnderlyingErrorKey] as? NSError { inner = next }
        code = "\(inner.domain) \(inner.code)"
    }

    /// Whether the screen offers Try Again: an update relaunches the app.
    var canRetry: Bool { kind == .cannotOpen }

    var title: String {
        switch kind {
        case .newerVersion: "Update Daily Planner"
        case .cannotOpen: "Couldn't Open Your Data"
        }
    }

    func message(on platform: SyncStatus.Platform) -> String {
        let message = switch kind {
        case .newerVersion:
            "Your data was saved by a newer version of the app. Daily Planner didn't delete anything. Update it to open your data."
        case .cannotOpen:
            "Daily Planner couldn't open your tasks and plans. It didn't delete anything. Try again. If it keeps happening, check that your device has free storage, then restart it."
        }
        // On the Mac the store isn't in the app, so deleting the app keeps it.
        return platform == .iOS ? message + " Don't delete the app: that deletes the data on this device." : message
    }
}

/// The app's store: open, or why it isn't. Tried once at launch; after a
/// failure again on Try Again, and quietly each time the app comes to the
/// front, unless only an update opens it (`StoreFailure.canRetry`). Never
/// goes from open back to failed.
@MainActor @Observable
final class AppStore {
    enum State {
        case open(ModelContainer)
        case failed(StoreFailure)
    }

    private(set) var state: State
    @ObservationIgnored private let storeURL: URL
    @ObservationIgnored private let open: () throws -> ModelContainer
    @ObservationIgnored private let center: NotificationCenter
    @ObservationIgnored private var activationObserver: NSObjectProtocol?
    @ObservationIgnored private var waiting: [(ModelContainer) -> Void] = []
    /// From the moment the store is open.
    @ObservationIgnored private var saveRetries: SaveRetryGuard?
    /// Whether there was a store file before or after a failed try, so a
    /// retry that finds none knows it was moved away, even during the try.
    /// In memory only: a launch that finds no file starts afresh, as a first
    /// install does, so nothing can keep the app on the error screen.
    @ObservationIgnored private var hadStoreFile = false
    private nonisolated static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "AppStore")

    #if os(macOS)
    nonisolated static let activation = NSApplication.didBecomeActiveNotification
    #else
    /// `StoreSyncRefresher` posts this one too, but only starts once the
    /// store is open.
    nonisolated static let activation = UIApplication.didBecomeActiveNotification
    #endif

    /// Tries to open the store. `center` and `activation` are for tests.
    init(
        storeURL: URL, center: NotificationCenter = .default, activation: Notification.Name = AppStore.activation,
        open: @escaping () throws -> ModelContainer
    ) {
        self.storeURL = storeURL
        self.center = center
        self.open = open
        let hadFileBefore = FileManager.default.fileExists(atPath: storeURL.path(percentEncoded: false))
        state = Self.attempt(open)
        saveRetries = container.map { SaveRetryGuard($0.mainContext) }
        guard let failure, failure.canRetry else { return }
        hadStoreFile = hadFileBefore || storeFileExists
        // One for the app, so several windows don't each try.
        activationObserver = center.addObserver(forName: activation, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.retry() }
        }
    }

    /// Nil while the store isn't open.
    var container: ModelContainer? {
        if case .open(let container) = state { container } else { nil }
    }

    var failure: StoreFailure? {
        if case .failed(let failure) = state { failure } else { nil }
    }

    /// Tries a failed store again. Stays failed while a file an earlier try
    /// in this launch saw is gone: `StoreUpgrade` makes an empty store where
    /// there is none, which would stand in the way of a backup being moved
    /// back while the app is running.
    func retry() {
        guard let failure, failure.canRetry else { return }
        let hasFile = storeFileExists
        guard !hadStoreFile || hasFile else {
            Self.logger.error("The store file is gone since the last try; not making a new one")
            return
        }
        let next = Self.attempt(open)
        switch next {
        case .open(let container):
            state = next
            saveRetries = SaveRetryGuard(container.mainContext)
            activationObserver.map(center.removeObserver)
            activationObserver = nil
            let bodies = waiting
            waiting = []
            for body in bodies { body(container) }
        case .failed(let newFailure):
            hadStoreFile = hasFile || storeFileExists
            // A write would redraw the screen, even with the same failure.
            if newFailure != failure { state = next }
        }
    }

    /// Runs `body` once: now if the store is open, else when a retry opens it.
    func whenOpen(_ body: @escaping (ModelContainer) -> Void) {
        if let container { body(container) } else { waiting.append(body) }
    }

    private var storeFileExists: Bool {
        FileManager.default.fileExists(atPath: storeURL.path(percentEncoded: false))
    }

    private static func attempt(_ open: () throws -> ModelContainer) -> State {
        do {
            return .open(try open())
        } catch {
            let failure = StoreFailure(error)
            // The description can name a path, so it stays private.
            logger.error("Opening the store failed: \(failure.code, privacy: .public): \(String(describing: error), privacy: .private)")
            return .failed(failure)
        }
    }

    /// Opens the store as every launch does. One written by an older schema
    /// converts here, once (`AppMigrationPlan`), before any view reads it;
    /// one older than the plan's first version is brought up to it first.
    static func openContainer(configuration: ModelConfiguration) throws -> ModelContainer {
        try StoreUpgrade.bringToV1IfOlder(storeAt: configuration.url)
        return try ModelContainer(
            for: AppSchema.schema, migrationPlan: AppMigrationPlan.self, configurations: configuration
        )
    }

    /// Whether data protection refuses to read the file (`EPERM`), as before
    /// the first unlock after a restart. A missing file, and one whose
    /// permissions refuse (`EACCES`), aren't that.
    nonisolated static func isLockedByDevice(_ url: URL) -> Bool {
        let file = Darwin.open(url.path(percentEncoded: false), O_RDONLY)
        guard file >= 0 else { return errno == EPERM }
        close(file)
        return false
    }
}
