import AppIntents
import CoreData
import os
import SwiftData
import SwiftUI

@main
struct DailyPlannerApp: App {
    /// No default value, as `reminder`: `init` opens the one store.
    @State private var store: AppStore
    /// No default value, as `reminder`: `init` makes the one clock from a
    /// local, so the DEBUG offset doesn't build a second.
    @State private var clock: DayClock
    /// No default value: `init` makes it from a local, which `PlannerActions`
    /// shares.
    @State private var calendarEvents: CalendarEventStore
    /// No default value: a default would build a second instance whose `init`
    /// task and Mac observer would run too. `init` makes it from a local.
    @State private var reminder: EveningReminder
    /// Made from a local in `init`, as `reminder`, and started there.
    @State private var syncStatus: SyncStatusMonitor
    @Environment(\.scenePhase) private var scenePhase
    /// Asks CloudKit for changes while the app is on screen, in builds that
    /// sync; nil in the others. Held here: its observer and timer don't.
    private let syncRefresher: StoreSyncRefresher?
    #if os(macOS)
    /// Local agents' way to the actions, off until Settings turns it on.
    private let mcpServer: MCPServerController
    #endif

    init() {
        let schema = AppSchema.schema
        #if os(macOS)
        // The Mac app is unsandboxed, so the default URLs are in the shared
        // ~/Library/Application Support that other apps use too: the store's
        // would be its default.store, and TipKit's its own.
        //
        // Debug builds get their own folder (the store and the Tips folder
        // beside it move together): Debug runs, launch arguments like
        // `-clockOffsetDays` and `-sampleBlocks`, and parallel built copies
        // would otherwise write real Moved/DayReview rows into the owner's data.
        #if DEBUG
        let folderName = "de.lucaveh.DailyPlanner.debug"
        #else
        let folderName = "de.lucaveh.DailyPlanner"
        #endif
        let directory = URL.applicationSupportDirectory
            .appending(path: folderName, directoryHint: .isDirectory)
        let tipsDirectory: URL? = directory.appending(path: "Tips", directoryHint: .isDirectory)
        #else
        let tipsDirectory: URL? = nil
        #endif
        // Synced through CloudKit's private database in the builds that may
        // (`StoreSync`), local-only in the others.
        #if os(macOS)
        let config = ModelConfiguration(
            schema: schema,
            url: directory.appending(path: "DailyPlanner.store"),
            cloudKitDatabase: StoreSync.database
        )
        #else
        let config = ModelConfiguration(schema: schema, cloudKitDatabase: StoreSync.database)
        #endif
        // A silent push can launch the iPhone or iPad app after a restart,
        // before the first unlock, while its files are still locked. Quit
        // quietly, before anything reads or writes the settings or tries the
        // store: the next launch opens normally.
        #if os(iOS)
        let isLocked = AppStore.isLockedByDevice(config.url)
        #else
        let isLocked = false
        #endif
        guard LaunchSettings.migrate(isLocked: isLocked, in: .standard) else { exit(0) }
        // Before the container, whose first sync event comes as it opens.
        StoreSyncLog.start()
        let syncMonitor = SyncStatusMonitor()
        syncMonitor.start()
        _syncStatus = State(initialValue: syncMonitor)
        // Hears the container's first import; holds the weekly session once
        // the container has opened, below.
        LaunchImportWatch.shared.start(account: { [weak syncMonitor] in
            LaunchImport.AccountAnswer(
                account: syncMonitor?.state.account ?? .checking, readAt: syncMonitor?.state.accountReadAt
            )
        })
        // A store that won't open leaves the app running with the reason on
        // screen (`StoreGate`); a retry runs this closure again.
        let store = AppStore(storeURL: config.url) {
            #if os(macOS)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            #endif
            let container = try AppStore.openContainer(configuration: config)
            LaunchImportWatch.shared.arm(at: .now)
            return container
        }
        _store = State(initialValue: store)
        // The notification center's delegate is set here, before launch
        // finishes, so a tap that launches the app is delivered.
        let service = EveningReminder()
        service.installAsDelegate()
        #if os(macOS)
        service.openMainWindowIfNone = { NewTaskCommands.openMainWindowIfNone() }
        #endif
        _reminder = State(initialValue: service)
        let calendarEvents = Self.makeCalendarEvents()
        let clock: DayClock
        #if DEBUG
        // `-eveningReminderTest N` schedules one extra, one-off reminder N
        // seconds after launch (it needs notifications allowed, so turn
        // Evening reminder on first), with the weekday ones' category and text,
        // so delivery and taps can be checked without moving the evening
        // start. `-eveningReminderReset` removes pending and delivered
        // requests at launch: reinstalling doesn't reset a Mac.
        if ProcessInfo.processInfo.arguments.contains("-eveningReminderReset") {
            service.removeAllRequests()
        }
        let reminderTestSeconds = UserDefaults.standard.integer(forKey: "eveningReminderTest")
        if ProcessInfo.processInfo.arguments.contains("-eveningReminderTest") {
            service.scheduleTestReminder(inSeconds: reminderTestSeconds)
        }
        // `-clockOffsetDays N` shifts the app's clock by N days, so a planned
        // day can become yesterday for testing the morning gate;
        // `-clockOffsetMinutes M` shifts it by minutes too, so the evening
        // start can be checked in the morning. `-clockTime HH:mm` sets the
        // time of day at launch and lets it run on from there, with or
        // without the day offset (not for midnight checks: the shifted
        // midnight posts no day change, so relaunch with the offset). One
        // clock for all three.
        //
        // They and the samples below are ignored in a build that syncs
        // (`StoreSync.testDataArguments`), and the samples also when the store
        // didn't open at launch.
        let allowsTestData = !StoreSync.syncs
        let ignoredTestArguments = StoreSync.ignoredTestArguments(
            ProcessInfo.processInfo.arguments, syncs: !allowsTestData
        )
        if !ignoredTestArguments.isEmpty {
            print("Ignored in a build that syncs through iCloud: \(ignoredTestArguments.joined(separator: " "))")
        }
        let offsetDays = allowsTestData ? UserDefaults.standard.integer(forKey: "clockOffsetDays") : 0
        var offsetMinutes = allowsTestData ? UserDefaults.standard.integer(forKey: "clockOffsetMinutes") : 0
        let clockTime = allowsTestData
            ? UserDefaults.standard.string(forKey: "clockTime").flatMap(DayClock.clockTime(parsing:)) : nil
        if let clockTime {
            let launch = DayClock.shifted(.now, days: offsetDays, minutes: 0, calendar: .current)
            offsetMinutes = DayClock.minutes(toClockTime: clockTime, from: launch, calendar: .current)
        }
        if offsetDays != 0 || offsetMinutes != 0 {
            clock = DayClock(now: { [offsetMinutes] in
                DayClock.shifted(.now, days: offsetDays, minutes: offsetMinutes, calendar: .current)
            })
        } else {
            clock = DayClock()
        }
        // `-sampleBacklog N`: on a store without tasks, N backlog tasks with
        // mixed estimates. Before the blocks, whose tasks would count.
        if allowsTestData, let container = store.container,
           ProcessInfo.processInfo.arguments.contains(SampleBacklog.launchArgument) {
            let count = UserDefaults.standard.integer(forKey: String(SampleBacklog.launchArgument.dropFirst()))
            do {
                try SampleBacklog.insert(count: count, into: container.mainContext)
            } catch {
                print("Inserting the sample backlog failed: \(error)")
            }
        }
        // `-sampleBlocks N`: on a store without blocks, N reviewed days of
        // history and open blocks today and tomorrow, by the clock above.
        if allowsTestData, let container = store.container,
           ProcessInfo.processInfo.arguments.contains(SampleBlocks.launchArgument) {
            let now = DayClock.shifted(.now, days: offsetDays, minutes: offsetMinutes, calendar: .current)
            let days = UserDefaults.standard.integer(forKey: String(SampleBlocks.launchArgument.dropFirst()))
            do {
                try SampleBlocks.insert(historyDays: days, now: now, into: container.mainContext)
            } catch {
                print("Inserting sample blocks failed: \(error)")
            }
        }
        // `-sampleGoals`: on a store without goals, goals three levels deep
        // with their own tasks, by the clock above.
        if allowsTestData, let container = store.container,
           ProcessInfo.processInfo.arguments.contains(SampleGoals.launchArgument) {
            let now = DayClock.shifted(.now, days: offsetDays, minutes: offsetMinutes, calendar: .current)
            do {
                try SampleGoals.insert(now: now, planningDay: .stored(), into: container.mainContext)
            } catch {
                print("Inserting sample goals failed: \(error)")
            }
        }
        // `-sampleTemplates`: on a store without templates, two of them.
        if allowsTestData, let container = store.container,
           ProcessInfo.processInfo.arguments.contains(SampleTemplates.launchArgument) {
            do {
                try SampleTemplates.insert(into: container.mainContext)
            } catch {
                print("Inserting sample templates failed: \(error)")
            }
        }
        #else
        clock = DayClock()
        #endif
        _clock = State(initialValue: clock)
        _calendarEvents = State(initialValue: calendarEvents)
        // For App Intents, before any can perform, as `EveningReminder`
        // registers itself. On the main context, whose saves run `SyncRepair`;
        // registered once, whether or not the store is open: a missing
        // dependency would trap, and these throw until a retry opens it.
        AppDependencyManager.shared.add(dependency: clock)
        let syncRefresher = StoreSync.syncs ? StoreSyncRefresher(account: { [weak syncMonitor] in
            (syncMonitor?.state.account ?? .checking).orRemembered(in: .standard)
        }) : nil
        self.syncRefresher = syncRefresher
        // Calendar access is read live on each call (`refresh()`), so a grant
        // made while the app was in the background counts; it never asks.
        let actions = PlannerActions(
            context: store.container?.mainContext, clock: clock,
            isImportHolding: { LaunchImportWatch.shared.isHolding || syncRefresher?.isHolding == true },
            calendar: PlannerCalendar(
                access: { [calendarEvents] in
                    calendarEvents.refresh()
                    return calendarEvents.access
                },
                events: { [calendarEvents] in calendarEvents.events(on: $0, hours: $1) }
            ),
            sync: PlannerSync(syncRefresher)
        )
        AppDependencyManager.shared.add(dependency: actions)
        // After the DEBUG arguments: `-resetTips` and `-showAllTips` (see
        // `TipsSetup`) must run before it.
        TipsSetup.configure(datastoreDirectory: tipsDirectory)
        #if os(macOS)
        let mcpServer = MCPServerController(tools: MCPTools(actions: actions, clock: clock, settings: { .stored() }))
        self.mcpServer = mcpServer
        #endif
        // Now, or when a retry opens the store. The first two live as long as
        // the app: their observers hold them.
        store.whenOpen { container in
            SyncRepairRunner(container: container).start()
            ShortcutParametersUpdater(container: container).start()
            syncRefresher?.start()
            #if os(macOS)
            mcpServer.storeOpened()
            #endif
        }
        // A Debug Mac app has its own store but shares iCloud's key-value store
        // with the Release one, so a planning day set to test something would
        // move the goal weeks on the owner's devices. `-syncSettings` syncs
        // anyway. A Debug iPhone app is the one in use, so it syncs.
        #if os(macOS) && DEBUG
        let syncsSettings = ProcessInfo.processInfo.arguments.contains("-syncSettings")
        #else
        let syncsSettings = true
        #endif
        if syncsSettings {
            // Debug only: a Mac run with `-syncSettings` syncs the settings
            // while Settings' Status says "Off" (`StoreSync.syncs`).
            SettingsSync.start(onReason: { syncMonitor.keyValueStoreChanged(reason: $0) }, onPull: { keys in
                if keys.contains(EveningTime.key) { service.reconcile() }
            })
        }
    }

    /// The app's one calendar store; in DEBUG, `-seedEvents` gives the stub
    /// with sample events instead.
    private static func makeCalendarEvents() -> CalendarEventStore {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(SampleEvents.launchArgument) {
            let defaults = UserDefaults.standard
            let allDay = defaults.object(forKey: SampleEvents.allDayCountKey) == nil
                ? nil : defaults.integer(forKey: SampleEvents.allDayCountKey)
            return CalendarEventStore(fixedEvents: SampleEvents.events(now: .now, allDayCount: allDay))
        }
        #endif
        return CalendarEventStore()
    }

    var body: some Scene {
        WindowGroup {
            StoreGate(store: store) { RootView() }
                #if os(macOS)
                .background { if store.failure != nil { StoreFailureWindowReader() } }
                #endif
                .tint(Palette.accent)
                .onOpenURL { url in
                    guard url.scheme == "dailyplanner", url.host == "backlog" else { return }
                    ScreenRequest.shared.open(.backlog)
                }
                .environment(clock)
                .environment(calendarEvents)
                .environment(reminder)
                .environment(syncStatus)
        }
        .commands { NewTaskCommands(store: store) }
        .onChange(of: scenePhase) { _, phase in
            // A suspended app misses the day-changed notification, so re-check
            // the date whenever it comes back (e.g. the next morning).
            if phase == .active {
                clock.refresh()
                #if !os(macOS)
                // The Mac's store and reminder refresh themselves on activation.
                calendarEvents.refresh()
                reminder.refresh()
                syncStatus.refresh()
                #endif
            }
        }
        #if os(macOS)
        // iPhone and iPad have a Settings tab instead.
        Settings {
            SettingsView()
                .frame(width: 460)
                .environment(calendarEvents)
                .environment(reminder)
                .environment(syncStatus)
                .environment(mcpServer)
                // A scene of its own: the Templates tab gets the store's
                // container from it.
                .environment(store)
                // Tells the main windows when it closes, so a new evening
                // start applies.
                .background(SettingsCloseReader())
        }
        #endif
    }
}

/// Logs how CloudKit sync goes, which nothing in the app shows: each import
/// and export that failed, with its error's codes (never its records), and a
/// setup that worked.
enum StoreSyncLog {
    private nonisolated static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "StoreSync")

    /// For the app's lifetime. Call once, at launch.
    static func start() {
        logger.info("Store syncs through CloudKit: \(StoreSync.syncs, privacy: .public)")
        NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: nil
        ) { note in
            let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            guard let event = note.userInfo?[key] as? NSPersistentCloudKitContainer.Event, event.endDate != nil
            else { return }
            let type = switch event.type {
            case .setup: "setup"
            case .import: "import"
            case .export: "export"
            @unknown default: "event"
            }
            if let error = event.error as? NSError {
                // The innermost error and what Settings makes of it, so a
                // code read in Settings can be found here.
                var inner = error
                while let next = inner.userInfo[NSUnderlyingErrorKey] as? NSError { inner = next }
                let problem = String(describing: SyncProblem.classify(error))
                logger.error("CloudKit \(type, privacy: .public) failed: \(error.domain, privacy: .public) \(error.code, privacy: .public), innermost \(inner.domain, privacy: .public) \(inner.code, privacy: .public), Settings: \(problem, privacy: .public)")
            } else if event.type == .setup {
                logger.info("CloudKit setup done")
            }
        }
    }
}

/// Runs `SyncRepair` on the main context at launch, after imports from
/// iCloud (`StoreSync`), and, when a run was skipped for unsaved
/// changes, after the next save. Bursts of notifications run it once, after
/// a short pause; a failure is logged and tried again at the next one.
final class SyncRepairRunner {
    private let container: ModelContainer
    private let storeURL: URL?
    private var pending: Task<Void, Never>?
    private var retryAfterSave = false
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "SyncRepair")

    init(container: ModelContainer) {
        self.container = container
        storeURL = container.configurations.first?.url.standardizedFileURL.resolvingSymlinksInPath()
    }

    /// Runs now and starts the observers. Call once, at launch.
    func start() {
        run()
        // Posted for any store in the process (TipKit's too), so only the
        // app's own store counts.
        NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) {
            [self] note in
            let url = (note.userInfo?[NSPersistentStoreURLKey] as? URL)?.standardizedFileURL.resolvingSymlinksInPath()
            MainActor.assumeIsolated {
                guard url == nil || url == storeURL else { return }
                schedule()
            }
        }
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: container.mainContext, queue: .main) {
            [self] _ in
            MainActor.assumeIsolated {
                guard retryAfterSave else { return }
                schedule()
            }
        }
    }

    private func schedule() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.run()
        }
    }

    private func run() {
        do {
            let result = try SyncRepair.run(in: container.mainContext)
            retryAfterSave = result.skipped
        } catch {
            retryAfterSave = false
            Self.logger.error("Sync repair failed: \(error, privacy: .public)")
        }
    }
}
