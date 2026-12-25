import AppIntents
import CoreData
import Foundation
import SwiftData

/// Keeps the task names Siri hears in the App Shortcuts' phrases ("Complete
/// *task* in Daily Planner") current: they come from `TodoEntity`'s
/// suggested entities, which Siri reads only when
/// `updateAppShortcutParameters()` asks it to. Refreshes once at launch,
/// then after each save of the main context and each change CloudKit
/// imports into the app's store, at most once per `interval`
/// (`RefreshThrottle`, which has the timing and its tests). A day turn
/// changes only the list's order, never its names, so it needs none.
@MainActor
final class ShortcutParametersUpdater {
    static let interval: Duration = .seconds(2)

    private let container: ModelContainer
    private let storeURL: URL?
    private let throttle = RefreshThrottle(interval: interval) {
        DailyPlannerShortcuts.updateAppShortcutParameters()
    }

    init(container: ModelContainer) {
        self.container = container
        storeURL = container.configurations.first?.url.standardizedFileURL.resolvingSymlinksInPath()
    }

    /// Refreshes now and starts the observers. Call once, at launch.
    func start() {
        throttle.refresh()
        // Posted for any store in the process (TipKit's too), so only the
        // app's own store counts, as in `SyncRepairRunner`.
        NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) {
            [self] note in
            let url = (note.userInfo?[NSPersistentStoreURLKey] as? URL)?.standardizedFileURL.resolvingSymlinksInPath()
            MainActor.assumeIsolated {
                guard url == nil || url == storeURL else { return }
                throttle.changed()
            }
        }
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: container.mainContext, queue: .main) {
            [self] _ in
            MainActor.assumeIsolated { throttle.changed() }
        }
    }
}
