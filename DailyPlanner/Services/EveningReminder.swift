@preconcurrency import UserNotifications
import Foundation
import Observation
import os
#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension NotificationAccess {
    /// Provisional counts as granted, as does `.ephemeral` (iOS only: App
    /// Clips). An unknown future status reads as denied, as `CalendarAccess`
    /// does.
    nonisolated init(_ status: UNAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .authorized, .provisional: self = .granted
        case .denied: self = .denied
        #if os(iOS)
        case .ephemeral: self = .granted
        #endif
        @unknown default: self = .denied
        }
    }
}

/// What the Mac's safety net found when a tap arrived with nobody to take it.
enum MainWindowOutcome {
    /// A main window is open: it takes the tap itself.
    case present
    /// No main window has attached since launch: the tap launched the app,
    /// and SwiftUI opens or restores the launch window, which takes it.
    case notYet
    /// None was open, and one has been.
    case opened
    case failed
}

/// The daily evening reminder: permission, scheduling, and the tap that opens
/// the evening session. App-lifetime like `CalendarEventStore`.
///
/// The decisions live in `EveningReminderMachine` (a pure reducer, tested
/// hostless); this class runs its effects against the notification center
/// and feeds the results back as events. Settings reads `access`, `request`
/// and `schedule` through `EveningReminderStatus`.
///
/// One repeating request (`UNCalendarNotificationTrigger` on an hour and a
/// minute) fires every day on the device's wall clock, whether or not the app
/// is running, and follows DST and time zone changes. It never skips: it fires
/// on days the session is already done too.
@Observable
final class EveningReminder {
    /// `.checking` until the first read, which `init` starts.
    private(set) var access: NotificationAccess = .checking
    private(set) var request: EveningReminderMachine.RequestState = .idle
    private(set) var schedule: EveningReminderMachine.ScheduleState = .ok
    /// Goes up on every reminder tap; the iOS Settings sheet dismisses itself
    /// when it changes.
    private(set) var tapCount = 0
    /// Goes up when a reminder arrives while Plan is up and is suppressed,
    /// so Plan redraws: the arrival is the evening start, and `DayClock`
    /// isn't observed.
    private(set) var arrivals = 0
    /// Set by every tap; the `RootView` the rules pick takes it once. Cleared
    /// when the app resigns active, so a tap nobody took never pulls you to
    /// Plan hours later.
    private(set) var pendingEveningSession = false

    @ObservationIgnored private var machine: EveningReminderMachine
    @ObservationIgnored private let center: UNUserNotificationCenter?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var nextReadID = 0
    /// The `RootView`s where Plan is selected and the window is frontmost,
    /// keyed on their `HostWindow`: one per `RootView`, so the key exists
    /// before the window does and is never reused while the view lives.
    @ObservationIgnored private var planWindows: Set<ObjectIdentifier> = []
    @ObservationIgnored private var loggedCorruptStart = false
    /// The center holds its delegate weakly, so this is the strong reference.
    @ObservationIgnored private(set) var forwarder: EveningReminderDelegate?
    /// The Mac's safety net for a tap with no window to take it (E4). Set by
    /// the App; the service never touches views.
    @ObservationIgnored var openMainWindowIfNone: () -> MainWindowOutcome = { .present }
    #if DEBUG
    @ObservationIgnored private var testReminderSeconds: Int?
    #endif

    private nonisolated static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Reminder")

    init(
        center: UNUserNotificationCenter = .current(), defaults: UserDefaults = .standard,
        notificationCenter: NotificationCenter = .default
    ) {
        self.center = center
        self.defaults = defaults
        machine = EveningReminderMachine()
        forwarder = EveningReminderDelegate(service: self)
        // The service lives as long as the app, so the observers are never removed.
        #if os(macOS)
        let resign = NSApplication.willResignActiveNotification
        // The Mac's `scenePhase` doesn't change on an app switch, so the
        // service watches activation itself, as `CalendarEventStore` does.
        _ = notificationCenter.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            // `queue: .main` guarantees the main thread, whoever posted.
            MainActor.assumeIsolated { self?.refresh() }
        }
        #else
        let resign = UIApplication.willResignActiveNotification
        #endif
        // The app-level notification, not a scene's phase: on iPad one scene
        // going inactive mustn't drop a tap the other window should take.
        _ = notificationCenter.addObserver(forName: resign, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.appWillResignActive() }
        }
        refresh()
    }

    #if DEBUG
    /// Preview stub: no notification center and no observers. Settings'
    /// toggle does nothing; each D6 preview builds its state from this.
    init(
        fixedAccess: NotificationAccess, request: EveningReminderMachine.RequestState = .idle,
        schedule: EveningReminderMachine.ScheduleState = .ok
    ) {
        center = nil
        defaults = UserDefaults(suiteName: "EveningReminderPreview")!
        machine = EveningReminderMachine(access: fixedAccess, request: request, schedule: schedule)
        access = fixedAccess
        self.request = request
        self.schedule = schedule
    }
    #endif

    /// Makes the forwarder the center's delegate. Call it from
    /// `DailyPlannerApp.init`, before launch finishes, so a tap that launches
    /// the app is delivered.
    func installAsDelegate() {
        center?.delegate = forwarder
    }

    // MARK: Permission

    /// Reads the system's settings into `access`, then reconciles. Runs at
    /// launch and on each activation.
    func refresh() {
        guard let center else { return }
        nextReadID += 1
        let id = nextReadID
        send(.readStarted(id: id))
        // The settings are mapped inside the callback: they aren't Sendable.
        center.getNotificationSettings { settings in
            let read = NotificationAccess(settings.authorizationStatus)
            Task { @MainActor in self.send(.statusRead(id: id, access: read)) }
        }
    }

    /// The reminder toggle, the one writer of the stored choice. Turning on
    /// when not asked yet asks the system; the choice is stored after a grant.
    /// Turning off while the Mac's prompt is up abandons the request.
    func setOn(_ isOn: Bool) {
        send(isOn ? .turnOnTapped : .turnOffTapped)
    }

    /// The evening start changed, or something else about what should be
    /// scheduled.
    func reconcile() {
        send(.reconcileWanted)
    }

    // MARK: The machine

    private func send(_ event: EveningReminderMachine.Event) {
        let effects = machine.handle(event)
        // Assigned only on change: Observation notifies on every assignment.
        if access != machine.access { access = machine.access }
        if request != machine.request { request = machine.request }
        if schedule != machine.schedule { schedule = machine.schedule }
        for effect in effects { run(effect) }
        #if DEBUG
        scheduleTestReminderIfReady()
        #endif
    }

    private func run(_ effect: EveningReminderMachine.Effect) {
        switch effect {
        case .request(let generation):
            Task { await requestAuthorization(generation: generation) }
        case .store(let isOn):
            defaults.set(isOn, forKey: EveningReminderRequest.isOnKey)
        case .reconcile:
            Task { await reconcileOnce() }
        case .log(let message):
            Self.logger.notice("\(message, privacy: .public)")
        }
    }

    private func requestAuthorization(generation: Int) async {
        guard let center else { return }
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            send(.requestFinished(generation: generation, result: granted ? .granted : .denied))
        } catch {
            let failure: EveningReminderMachine.TurnOnFailure
            let nsError = error as NSError
            if (error as? UNError)?.code == .notificationsNotAllowed {
                failure = .notAllowedForBuild
            } else {
                failure = .other(domain: nsError.domain, code: nsError.code)
            }
            // Everything a later bug report needs: the unified log keeps it.
            let bundle = Bundle.main.bundleIdentifier ?? "none"
            let os = ProcessInfo.processInfo.operatingSystemVersionString
            Self.logger.error("reminder.request failed domain=\(nsError.domain, privacy: .public) code=\(nsError.code, privacy: .public) bundle=\(bundle, privacy: .public) os=\(os, privacy: .public)")
            send(.requestFinished(generation: generation, result: .failed(failure)))
            // Re-read what the system allows, which clears a stale error.
            refresh()
        }
    }

    // MARK: Scheduling

    /// One scheduling pass. Reads the stored keys and the access when it
    /// runs, so a rerun sees what changed meanwhile.
    private func reconcileOnce() async {
        guard let center else {
            send(.reconcileFinished(error: nil))
            return
        }
        let isOn = defaults.bool(forKey: EveningReminderRequest.isOnKey)
        let evening = EveningTime.stored(in: defaults)
        logIfStartIsCorrupt(evening)
        let wanted = EveningReminderRequest.wanted(isOn: isOn, access: machine.access, evening: evening)
        let pending = await center.pendingNotificationRequests()
        let existing = pending.first { $0.identifier == EveningReminderRequest.dailyIdentifier }

        guard let wanted else {
            if existing != nil {
                center.removePendingNotificationRequests(withIdentifiers: [EveningReminderRequest.dailyIdentifier])
                Self.logger.notice("reminder.reconcile removed")
            }
            send(.reconcileFinished(error: nil))
            return
        }
        // An identical request already pending: an activation in the trigger's
        // second mustn't race its delivery, and "Scheduled daily." means a
        // request really is pending.
        if let existing, Self.matches(existing, wanted) {
            Self.logger.notice("reminder.reconcile kept \(Self.label(wanted), privacy: .public)")
            send(.reconcileFinished(error: nil))
            return
        }
        do {
            try await center.add(Self.notificationRequest(wanted, identifier: EveningReminderRequest.dailyIdentifier, repeats: true))
            Self.logger.notice("reminder.reconcile added \(Self.label(wanted), privacy: .public)")
            send(.reconcileFinished(error: nil))
        } catch {
            // Remove whatever was pending too, so the state is known: none.
            center.removePendingNotificationRequests(withIdentifiers: [EveningReminderRequest.dailyIdentifier])
            let nsError = error as NSError
            Self.logger.error("reminder.add failed domain=\(nsError.domain, privacy: .public) code=\(nsError.code, privacy: .public)")
            send(.reconcileFinished(error: .init(domain: nsError.domain, code: nsError.code)))
        }
    }

    private func logIfStartIsCorrupt(_ evening: EveningTime) {
        guard !loggedCorruptStart, defaults.object(forKey: EveningTime.key) != nil,
              defaults.integer(forKey: EveningTime.key) != evening.minuteOfDay else { return }
        loggedCorruptStart = true
        Self.logger.error("reminder.start corrupt, using 18:00")
    }

    private static func notificationRequest(
        _ wanted: EveningReminderRequest, identifier: String, repeats: Bool
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = EveningReminderRequest.title
        content.body = EveningReminderRequest.body
        content.sound = .default
        content.categoryIdentifier = EveningReminderRequest.category
        let trigger = UNCalendarNotificationTrigger(dateMatching: wanted.dateComponents, repeats: repeats)
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }

    /// Whether `existing` already is `wanted`: the same repeating hour and
    /// minute, with the same text.
    private static func matches(_ existing: UNNotificationRequest, _ wanted: EveningReminderRequest) -> Bool {
        guard let trigger = existing.trigger as? UNCalendarNotificationTrigger, trigger.repeats else { return false }
        let components = trigger.dateComponents
        return components.hour == wanted.hour && components.minute == wanted.minute
            && existing.content.title == EveningReminderRequest.title
            && existing.content.body == EveningReminderRequest.body
            && existing.content.categoryIdentifier == EveningReminderRequest.category
    }

    private static func label(_ request: EveningReminderRequest) -> String {
        String(format: "%02d:%02d", request.hour, request.minute)
    }

    // MARK: Delivered reminders and Plan

    /// Plan is selected in a frontmost window of `host`'s `RootView`, or isn't
    /// any more. While any is, a reminder isn't shown (you're in the session),
    /// and delivered ones are removed: the session has been entered.
    func planIsFrontmost(_ frontmost: Bool, host: ObjectIdentifier) {
        if frontmost {
            planWindows.insert(host)
            removeDelivered()
        } else {
            planWindows.remove(host)
        }
    }

    func removeDelivered() {
        center?.removeDeliveredNotifications(
            withIdentifiers: [EveningReminderRequest.dailyIdentifier, EveningReminderRequest.testIdentifier]
        )
    }

    // MARK: Delegate

    /// For `willPresent`: nothing while Plan is up in a frontmost window
    /// (removing the reminder), else a banner in the list without sound, since
    /// you're already in the app.
    func presentationOptions(category: String) -> UNNotificationPresentationOptions {
        guard category == EveningReminderRequest.category else { return [.banner, .list] }
        guard planWindows.isEmpty else {
            Self.logger.notice("reminder.suppressed plan up")
            removeDelivered()
            // The arrival is the evening start: Plan redraws and recomputes
            // its step, since `DayClock` isn't observed.
            arrivals += 1
            return []
        }
        return [.banner, .list]
    }

    /// A tap on the reminder (its default action): the session opens in the
    /// window the rules pick, taken by `takePendingEveningSession()`.
    func receivedTap(category: String, action: String) {
        guard category == EveningReminderRequest.category, action == UNNotificationDefaultActionIdentifier else { return }
        Self.logger.notice("reminder.tap received main=\(Thread.isMainThread, privacy: .public)")
        tapCount += 1
        pendingEveningSession = true
        #if os(macOS)
        // One turn later, so a window that appears for the tap (or already
        // exists) has taken it; otherwise open one.
        DispatchQueue.main.async { [weak self] in self?.openWindowForUntakenTap() }
        #endif
    }

    /// Whether a tap is waiting, clearing it: the `RootView` that takes it opens the session.
    func takePendingEveningSession() -> Bool {
        let was = pendingEveningSession
        pendingEveningSession = false
        return was
    }

    /// For the log: which window took the tap.
    func logTapTaken(by window: String) {
        Self.logger.notice("reminder.tap taken by window \(window, privacy: .public)")
    }

    /// For the log: a tap is waiting and nothing can take it yet.
    func logTapWaiting(reason: String) {
        Self.logger.notice("reminder.tap waiting reason=\(reason, privacy: .public)")
    }

    #if os(macOS)
    private func openWindowForUntakenTap() {
        guard pendingEveningSession else { return }
        switch openMainWindowIfNone() {
        case .present, .opened:
            break
        case .notYet:
            Self.logger.notice("reminder.tap waiting reason=no-attached-window")
        case .failed:
            pendingEveningSession = false
            Self.logger.error("reminder.tap dropped reason=no-window windows=0")
        }
    }
    #endif

    private func appWillResignActive() {
        // An app switch with Plan still selected must put its window back
        // when the app returns (`RootView` does, on activation).
        planWindows.removeAll()
        if pendingEveningSession {
            pendingEveningSession = false
            Self.logger.error("reminder.tap dropped reason=resign-active windows=0")
        }
    }

    // MARK: DEBUG arguments

    #if DEBUG
    /// `-eveningReminderTest N`: one extra, one-off reminder N seconds after
    /// launch, under its own identifier with the daily one's category and
    /// text, so it never replaces the daily request and `reconcile()` never
    /// removes it. It needs notifications allowed, so it waits for the first
    /// read.
    func scheduleTestReminder(inSeconds seconds: Int) {
        testReminderSeconds = seconds
        scheduleTestReminderIfReady()
    }

    private func scheduleTestReminderIfReady() {
        guard let seconds = testReminderSeconds, access != .checking else { return }
        testReminderSeconds = nil
        guard seconds > 0 else {
            // A time interval trigger raises for 0 or less.
            Self.logger.notice("reminder.test skipped: N=\(seconds, privacy: .public) must be > 0")
            return
        }
        guard access == .granted, let center else {
            Self.logger.notice("reminder.test skipped: notifications \(String(describing: self.access), privacy: .public); turn on Daily reminder first")
            return
        }
        let content = UNMutableNotificationContent()
        content.title = EveningReminderRequest.title
        content.body = EveningReminderRequest.body
        content.sound = .default
        content.categoryIdentifier = EveningReminderRequest.category
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false)
        let request = UNNotificationRequest(identifier: EveningReminderRequest.testIdentifier, content: content, trigger: trigger)
        center.add(request) { error in
            if let error {
                let nsError = error as NSError
                Self.logger.error("reminder.test failed domain=\(nsError.domain, privacy: .public) code=\(nsError.code, privacy: .public)")
            } else {
                Self.logger.notice("reminder.test scheduled in \(seconds, privacy: .public) s")
            }
        }
    }

    /// `-eveningReminderReset`: removes pending and delivered requests for
    /// both identifiers, since reinstalling doesn't reset a Mac.
    func removeAllRequests() {
        let identifiers = [EveningReminderRequest.dailyIdentifier, EveningReminderRequest.testIdentifier]
        center?.removePendingNotificationRequests(withIdentifiers: identifiers)
        center?.removeDeliveredNotifications(withIdentifiers: identifiers)
        Self.logger.notice("reminder.reset removed pending and delivered requests")
    }
    #endif
}

/// The notification center's delegate, forwarding to `EveningReminder`.
///
/// `nonisolated` so the project's MainActor default stays off the conformance:
/// the center calls these methods off the main actor. It reads only the
/// category and action identifiers (`String`s), then hops to the main actor to
/// call the service and the handler, so no main-actor value crosses. The
/// completion handler isn't imported as `@Sendable`, so it travels in a
/// `nonisolated(unsafe)` copy; it's called exactly once.
///
/// Set as the center's delegate in `DailyPlannerApp.init`, before launch
/// finishes, so a tap that launches the app is delivered.
nonisolated final class EveningReminderDelegate: NSObject, UNUserNotificationCenterDelegate {
    private weak var service: EveningReminder?

    @MainActor init(service: EveningReminder) {
        self.service = service
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let category = notification.request.content.categoryIdentifier
        let service = service
        nonisolated(unsafe) let handler = completionHandler
        Task { @MainActor in
            handler(service?.presentationOptions(category: category) ?? [.banner, .list])
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let category = response.notification.request.content.categoryIdentifier
        let action = response.actionIdentifier
        let service = service
        nonisolated(unsafe) let handler = completionHandler
        Task { @MainActor in
            service?.receivedTap(category: category, action: action)
            handler()
        }
    }
}
