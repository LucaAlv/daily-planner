import AppIntents
import CoreData
import Foundation
import SwiftData

/// Keeps the task names Siri hears in the App Shortcuts' phrases ("Complete
/// *task* in Daily Planner") current: they come from `TodoEntity`'s
/// suggested entities, which Siri reads only when
/// `updateAppShortcutParameters()` asks it to. Refreshes once at launch,
/// then after each save of the main context and each change CloudKit
/// imports into the app's store: at once, unless one ran in the last
/// `interval`; what arrives within it shares one refresh at its end. A day
/// turn changes only the list's order, never its names, so it needs none.
@MainActor
final class ShortcutParametersUpdater {
    static let interval: Duration = .seconds(2)

    private let container: ModelContainer
    private let storeURL: URL?
    private var lastRefresh: ContinuousClock.Instant?
    private var trailing: Task<Void, Never>?

    init(container: ModelContainer) {
        self.container = container
        storeURL = container.configurations.first?.url.standardizedFileURL.resolvingSymlinksInPath()
    }

    /// Refreshes now and starts the observers. Call once, at launch.
    func start() {
        refresh()
        // Posted for any store in the process (TipKit's too), so only the
        // app's own store counts, as in `SyncRepairRunner`.
        NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) {
            [self] note in
            let url = (note.userInfo?[NSPersistentStoreURLKey] as? URL)?.standardizedFileURL.resolvingSymlinksInPath()
            MainActor.assumeIsolated {
                guard url == nil || url == storeURL else { return }
                changed()
            }
        }
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: container.mainContext, queue: .main) {
            [self] _ in
            MainActor.assumeIsolated { changed() }
        }
    }

    private func changed() {
        guard trailing == nil else { return }
        guard let lastRefresh, ContinuousClock.now < lastRefresh + Self.interval else {
            refresh()
            return
        }
        trailing = Task { [weak self] in
            try? await Task.sleep(until: lastRefresh + Self.interval, clock: .continuous)
            self?.trailing = nil
            self?.refresh()
        }
    }

    private func refresh() {
        lastRefresh = .now
        DailyPlannerShortcuts.updateAppShortcutParameters()
    }
}
