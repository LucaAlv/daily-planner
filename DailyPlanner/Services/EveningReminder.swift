@preconcurrency import UserNotifications
import AppIntents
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

extension NotificationDelivery {
    /// An unknown future setting reads as not supported, and an unknown alert
    /// style as none: neither makes the reminder look visible or summarised.
    nonisolated init(_ settings: UNNotificationSettings) {
        func setting(_ value: UNNotificationSetting) -> Setting {
            switch value {
            case .enabled: .enabled
            case .disabled: .disabled
            case .notSupported: .notSupported
            @unknown default: .notSupported
            }
        }
        let style: Style = switch settings.alertStyle {
        case .none: .none
        case .banner: .banner
        case .alert: .alert
        @unknown default: .none
        }
        self.init(
            alert: setting(settings.alertSetting), lockScreen: setting(settings.lockScreenSetting),
            notificationCenter: setting(settings.notificationCenterSetting), style: style,
            scheduledDelivery: setting(settings.scheduledDeliverySetting),
            timeSensitive: setting(settings.timeSensitiveSetting)
        )
    }
}

/// What the Mac's safety net found when the evening session was opened with
/// nobody to take it.
enum MainWindowOutcome {
    /// A main window is open: it takes the session itself.
    case present
    /// No main window has attached since launch: the open launched the app,
    /// and SwiftUI opens or restores the launch window, which takes it.
    case notYet
    /// None was open, and one has been.
    case opened
    case failed
}

/// The evening reminder: permission, scheduling, and opening the evening
/// session, from the reminder's tap, the Open Evening Session intent or
/// the Evening Session control (`openSession(from:)`, one path for all
/// three). App-lifetime like `CalendarEventStore`.
///
/// The decisions live in `EveningReminderMachine` (a pure reducer, tested
/// hostless); this class runs its effects against the notification center
/// and feeds the results back as events. Settings reads `access`, `request`
/// and `schedule` through `EveningReminderStatus`.
///
/// One repeating request per chosen weekday (`UNCalendarNotificationTrigger`
/// on a weekday, an hour and a minute; every day unless you chose fewer) fires
/// on the device's wall clock, whether or not the app is running, and follows
/// DST and time zone changes. On a chosen day it never skips: it fires on days
/// the session is already done too.
///
/// Every reminder offers one action, "Remind Me in 30 Minutes": a one-off
/// request (`EveningReminderRequest.snoozeIdentifier`) half an hour later,
/// replaced if snoozed again. Plan in front cancels it, as does turning the
/// reminder off.
@Observable
final class EveningReminder {
    /// `.checking` until the first read, which `init` starts.
    private(set) var access: NotificationAccess = .checking
    private(set) var request: EveningReminderMachine.RequestState = .idle
    private(set) var schedule: EveningReminderMachine.ScheduleState = .ok
    /// How the system would show the reminder: every style off, or held for
    /// Scheduled Summary. Settings' line says so.
    private(set) var delivery: NotificationDelivery = .normal
    /// Goes up when a reminder arrives while Plan is up and is suppressed,
    /// so Plan redraws: the arrival is the evening start, and `DayClock`
    /// isn't observed.
    private(set) var arrivals = 0
    /// Every open of the evening session, from a reminder tap, the intent or
    /// the control:
    /// what's pending and how many there have been.
    private(set) var session = EveningSessionRequest()

    /// Goes up on every open of the evening session (a reminder tap, the
    /// intent or the control); the Backlog's Recently Completed sheet closes when it changes.
    var sessionOpens: Int { session.opens }
    /// Set by every open; the `RootView` the rules pick takes it once.
    /// Cleared when the app resigns active, so an open nobody took never pulls
    /// you to Plan hours later.
    var pendingEveningSession: Bool { session.isPending }

    @ObservationIgnored private var machine: EveningReminderMachine
    @ObservationIgnored private let center: UNUserNotificationCenter?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var nextReadID = 0
    /// The `RootView`s where Plan is selected and the window is frontmost,
    /// keyed on their `HostWindow` (one per `RootView`, so the key exists
    /// before the window does and is never reused while the view lives), and
    /// what Plan coming to the front means for a snooze.
    @ObservationIgnored private var presence = EveningReminderPlanPresence(
        launchOpensWindow: EveningReminder.launchOpensWindow, launchedAt: ProcessInfo.processInfo.systemUptime
    )
    @ObservationIgnored private var loggedCorruptStart = false
    /// The center holds its delegate weakly, so this is the strong reference.
    @ObservationIgnored private(set) var forwarder: EveningReminderDelegate?
    /// The Mac's safety net for an open with no window to take it (E4). Set by
    /// the App; the service never touches views.
    @ObservationIgnored var openMainWindowIfNone: () -> MainWindowOutcome = { .present }
    #if DEBUG
    @ObservationIgnored private var testReminderSeconds: Int?
    #endif

    private nonisolated static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Reminder")

    /// The Mac has no background-only launch: a quit app launched for the
    /// Snooze action opens a window.
    private nonisolated static var launchOpensWindow: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }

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
        #if os(iOS)
        // An open that arrives while the app is already inactive (Siri over
        // the app) gets no resign-active after it; going to the background
        // drops it instead. App-level too: it posts once no scene is left.
        _ = notificationCenter.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.dropUntakenSession(.enterBackground) }
        }
        #endif
        refresh()
        // Before any intent can perform: this runs in `DailyPlannerApp.init`.
        AppDependencyManager.shared.add(dependency: self)
    }

    #if DEBUG
    /// Preview stub: no notification center and no observers. Settings'
    /// toggle does nothing; each D6 preview builds its state from this.
    init(
        fixedAccess: NotificationAccess, request: EveningReminderMachine.RequestState = .idle,
        schedule: EveningReminderMachine.ScheduleState = .ok, delivery: NotificationDelivery = .normal
    ) {
        center = nil
        defaults = UserDefaults(suiteName: "EveningReminderPreview")!
        machine = EveningReminderMachine(access: fixedAccess, request: request, schedule: schedule, delivery: delivery)
        access = fixedAccess
        self.request = request
        self.schedule = schedule
        self.delivery = delivery
    }
    #endif

    /// Makes the forwarder the center's delegate and registers the reminder's
    /// category with its Snooze action. Call it from `DailyPlannerApp.init`,
    /// before launch finishes, so a tap or an action that launches the app is
    /// delivered.
    func installAsDelegate() {
        center?.delegate = forwarder
        center?.setNotificationCategories([Self.category])
    }

    /// The reminders' category: one background action (no `.foreground`), so
    /// choosing it opens nothing while the app runs.
    private static var category: UNNotificationCategory {
        let snooze = UNNotificationAction(
            identifier: EveningReminderRequest.snoozeActionIdentifier,
            title: EveningReminderRequest.snoozeActionTitle,
            options: [],
            icon: UNNotificationActionIcon(systemImageName: "clock")
        )
        return UNNotificationCategory(
            identifier: EveningReminderRequest.category, actions: [snooze], intentIdentifiers: [], options: []
        )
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
            let delivery = NotificationDelivery(settings)
            Task { @MainActor in self.send(.statusRead(id: id, access: read, delivery: delivery)) }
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
        if delivery != machine.delivery { delivery = machine.delivery }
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
    /// runs, so a rerun sees what changed meanwhile. What to remove, add and
    /// keep is `EveningReminderPlan`'s call.
    private func reconcileOnce() async {
        guard let center else {
            send(.reconcileFinished(error: nil))
            return
        }
        let isOn = defaults.bool(forKey: EveningReminderRequest.isOnKey)
        let evening = EveningTime.stored(in: defaults)
        let weekdays = EveningReminderWeekdays.stored(in: defaults)
        logIfStartIsCorrupt(evening)
        // Read once, before the await: the days and the snooze are decided
        // on the same access.
        let access = machine.access
        let wanted = EveningReminderRequest.wanted(
            isOn: isOn, access: access, evening: evening, weekdays: weekdays
        )
        let pending = await center.pendingNotificationRequests().map(Self.pendingReminder)
        let plan = EveningReminderPlan(
            wanted: wanted, pending: pending,
            keepsSnooze: EveningReminderRequest.keepsSnooze(isOn: isOn, access: access)
        )

        if !plan.remove.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: plan.remove)
            Self.logger.notice("reminder.reconcile removed \(plan.remove.joined(separator: ","), privacy: .public)")
        }
        if !plan.kept.isEmpty {
            Self.logger.notice("reminder.reconcile kept \(Self.label(plan.kept), privacy: .public)")
        }
        // Every day is tried, so one failure doesn't cost the others.
        var failed = Set<String>()
        var firstError: NSError?
        for request in plan.add {
            do {
                try await center.add(Self.notificationRequest(request))
            } catch {
                let nsError = error as NSError
                failed.insert(request.identifier)
                firstError = firstError ?? nsError
                Self.logger.error("reminder.add failed weekday=\(request.weekday, privacy: .public) domain=\(nsError.domain, privacy: .public) code=\(nsError.code, privacy: .public)")
            }
        }
        let added = plan.add.filter { !failed.contains($0.identifier) }
        if !added.isEmpty {
            Self.logger.notice("reminder.reconcile added \(Self.label(added), privacy: .public)")
        }
        let outcome = plan.outcome(failed: failed)
        if !outcome.remove.isEmpty {
            // A failed day's old request may still be pending: remove it, so
            // the state is known (none that day).
            center.removePendingNotificationRequests(withIdentifiers: outcome.remove)
        }
        send(.reconcileFinished(error: firstError.map { .init(domain: $0.domain, code: $0.code) }))
    }

    private func logIfStartIsCorrupt(_ evening: EveningTime) {
        guard !loggedCorruptStart, defaults.object(forKey: EveningTime.key) != nil,
              defaults.integer(forKey: EveningTime.key) != evening.minuteOfDay else { return }
        loggedCorruptStart = true
        Self.logger.error("reminder.start corrupt, using 18:00")
    }

    private static func content() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = EveningReminderRequest.title
        content.body = EveningReminderRequest.body
        content.sound = .default
        content.categoryIdentifier = EveningReminderRequest.category
        return content
    }

    private static func notificationRequest(_ wanted: EveningReminderRequest) -> UNNotificationRequest {
        let trigger = UNCalendarNotificationTrigger(dateMatching: wanted.dateComponents, repeats: true)
        return UNNotificationRequest(identifier: wanted.identifier, content: content(), trigger: trigger)
    }

    private nonisolated static func pendingReminder(_ request: UNNotificationRequest) -> PendingEveningReminder {
        let trigger = request.trigger as? UNCalendarNotificationTrigger
        let components = trigger?.dateComponents
        return PendingEveningReminder(
            identifier: request.identifier, repeats: trigger?.repeats ?? false,
            weekday: components?.weekday, hour: components?.hour, minute: components?.minute,
            title: request.content.title, body: request.content.body, category: request.content.categoryIdentifier,
            isTimeSensitive: request.content.interruptionLevel == .timeSensitive
        )
    }

    /// "18:00 on 2,3,4,5,6" (weekday numbers, Sunday = 1), for the log.
    private static func label(_ requests: [EveningReminderRequest]) -> String {
        guard let first = requests.first else { return "none" }
        let days = requests.map { String($0.weekday) }.joined(separator: ",")
        return String(format: "%02d:%02d", first.hour, first.minute) + " on " + days
    }

    // MARK: Delivered reminders and Plan

    /// Plan is selected in a frontmost window of `host`'s `RootView`, or isn't
    /// any more. While any is, a reminder isn't shown (you're in the session),
    /// and delivered ones are removed: the session has been entered. Plan
    /// coming to the front also removes a pending snooze, unless it's the
    /// window a Mac launch for the snooze opened (`EveningReminderPlanPresence`).
    func planIsFrontmost(_ frontmost: Bool, host: ObjectIdentifier) {
        let cancelsSnooze = presence.update(frontmost: frontmost, host: host, at: ProcessInfo.processInfo.systemUptime)
        if frontmost { removeDelivered() }
        if cancelsSnooze {
            // Idempotent, and it runs on every Plan entry, snooze or not, so
            // it isn't logged.
            center?.removePendingNotificationRequests(withIdentifiers: [EveningReminderRequest.snoozeIdentifier])
        }
    }

    func removeDelivered() {
        center?.removeDeliveredNotifications(withIdentifiers: EveningReminderRequest.allIdentifiers)
    }

    // MARK: Delegate

    /// For `willPresent`: nothing while Plan is up in a frontmost window
    /// (removing the reminder), else a banner in the list without sound, since
    /// you're already in the app.
    func presentationOptions(category: String) -> UNNotificationPresentationOptions {
        guard category == EveningReminderRequest.category else { return [.banner, .list] }
        guard !presence.isUp else {
            Self.logger.notice("reminder.suppressed plan up")
            removeDelivered()
            // The arrival is the evening start: Plan redraws and recomputes
            // its step, since `DayClock` isn't observed.
            arrivals += 1
            return []
        }
        return [.banner, .list]
    }

    /// A response to a delivered reminder: a tap or the Snooze action.
    /// Returns once its work is done, so the delegate calls the system's
    /// completion handler only then.
    func received(category: String, action: String) async {
        switch EveningReminderResponse(category: category, action: action, defaultAction: UNNotificationDefaultActionIdentifier) {
        case .openSession: openSession(from: .reminder)
        case .snooze: await snooze()
        case .ignore: return
        }
    }

    /// Opens the evening session: a tap on the reminder (its default action)
    /// the Open Evening Session intent or the Evening Session control, one path
    /// for all three. The session
    /// opens in the window the rules pick, taken by
    /// `takePendingEveningSession()`. The log keeps its `reminder.tap` prefix
    /// for every source, so searches for it still find every open.
    func openSession(from source: EveningSessionRequest.Source) {
        Self.logger.notice("reminder.tap received source=\(source.rawValue, privacy: .public) main=\(Thread.isMainThread, privacy: .public)")
        session.open(from: source)
        #if os(macOS)
        // One turn later, so a window that appears for the tap (or already
        // exists) has taken it; otherwise open one.
        DispatchQueue.main.async { [weak self] in self?.openWindowForUntakenTap() }
        #endif
    }

    /// "Remind Me in 30 Minutes": one request half an hour from now, with the
    /// weekday ones' text and category, replacing a pending one. Added
    /// whatever `access` says (you just acted on a delivered reminder, and at
    /// a background launch the first read isn't in), but only while the
    /// reminder is on: a delivered one can outlive turning it off.
    ///
    /// DEBUG: `-eveningReminderSnoozeSeconds N` (or a persisted
    /// `defaults write <bundle id> eveningReminderSnoozeSeconds -int N`,
    /// which survives the system's background relaunch, unlike an argument)
    /// makes the snooze N seconds for manual checks. N must be > 0. The
    /// action still says 30 Minutes.
    private func snooze() async {
        guard let center else { return }
        guard defaults.bool(forKey: EveningReminderRequest.isOnKey) else {
            Self.logger.notice("reminder.snooze skipped off")
            return
        }
        let seconds = snoozeLength()
        let mark = presence.snoozeChosen(at: ProcessInfo.processInfo.systemUptime)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        let request = UNNotificationRequest(identifier: EveningReminderRequest.snoozeIdentifier, content: Self.content(), trigger: trigger)
        do {
            try await center.add(request)
        } catch {
            let nsError = error as NSError
            Self.logger.error("reminder.snooze failed domain=\(nsError.domain, privacy: .public) code=\(nsError.code, privacy: .public)")
            return
        }
        Self.logger.notice("reminder.snooze scheduled in \(Int(seconds), privacy: .public) s")
        // Plan came to the front, or the reminder went off, while the add was
        // in flight: the cancel rule applies to this one too.
        switch presence.afterAdd(mark, isOn: defaults.bool(forKey: EveningReminderRequest.isOnKey)) {
        case .keep:
            break
        case .cancelPlanUp:
            center.removePendingNotificationRequests(withIdentifiers: [EveningReminderRequest.snoozeIdentifier])
            Self.logger.notice("reminder.snooze cancelled plan up")
        case .cancelOff:
            center.removePendingNotificationRequests(withIdentifiers: [EveningReminderRequest.snoozeIdentifier])
            Self.logger.notice("reminder.snooze cancelled off")
        }
    }

    private func snoozeLength() -> TimeInterval {
        #if DEBUG
        let key = "eveningReminderSnoozeSeconds"
        if defaults.object(forKey: key) != nil {
            let seconds = defaults.integer(forKey: key)
            guard seconds > 0 else {
                // A time interval trigger raises for 0 or less.
                Self.logger.notice("reminder.snooze-test ignored: N=\(seconds, privacy: .public) must be > 0")
                return EveningReminderRequest.snoozeSeconds
            }
            return TimeInterval(seconds)
        }
        #endif
        return EveningReminderRequest.snoozeSeconds
    }

    /// Whether an open is waiting, clearing it: the `RootView` that takes it
    /// opens the session.
    func takePendingEveningSession() -> Bool {
        // Only when one is waiting: a mutating call on `session` notifies
        // every view reading it, even when nothing changes.
        guard session.isPending else { return false }
        return session.take()
    }

    /// For the log: which window took the open.
    func logTapTaken(by window: String) {
        Self.logger.notice("reminder.tap taken by window \(window, privacy: .public)")
    }

    /// For the log: an open is waiting and nothing can take it yet.
    func logTapWaiting(reason: String) {
        Self.logger.notice("reminder.tap waiting reason=\(reason, privacy: .public)")
    }

    #if os(macOS)
    private func openWindowForUntakenTap() {
        guard session.isPending else { return }
        switch openMainWindowIfNone() {
        case .present, .opened:
            break
        case .notYet:
            Self.logger.notice("reminder.tap waiting reason=no-attached-window")
        case .failed:
            _ = session.drop()
            Self.logger.error("reminder.tap dropped reason=no-window windows=0")
        }
    }
    #endif

    private func appWillResignActive() {
        // An app switch with Plan still selected must put its window back
        // when the app returns (`RootView` does, on activation).
        presence.appResigned()
        dropUntakenSession(.resignActive)
    }

    private func dropUntakenSession(_ departure: EveningSessionRequest.Departure) {
        // The Evening Session control's request waits in `ScreenRequest` until
        // a `RootView` passes it on; one the intent left before any
        // `RootView` existed (a cold launch sent back before it became
        // active) is dropped here too.
        if ScreenRequest.shared.appLeft() {
            Self.logger.error("reminder.tap dropped reason=\(departure.rawValue, privacy: .public) source=control unforwarded")
        }
        // Resigning active is frequent: drop only when one is waiting, since
        // a mutating call notifies every view reading `session`.
        guard session.isPending else { return }
        _ = session.appLeft(departure)
        Self.logger.error("reminder.tap dropped reason=\(departure.rawValue, privacy: .public) windows=0")
    }

    // MARK: DEBUG arguments

    #if DEBUG
    /// `-eveningReminderTest N`: one extra, one-off reminder N seconds after
    /// launch, under its own identifier with the weekday ones' category and
    /// text, so it never replaces a weekday request and `reconcile()` never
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
            Self.logger.notice("reminder.test skipped: notifications \(String(describing: self.access), privacy: .public); turn on Evening reminder first")
            return
        }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false)
        let request = UNNotificationRequest(identifier: EveningReminderRequest.testIdentifier, content: Self.content(), trigger: trigger)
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
    /// every identifier, since reinstalling doesn't reset a Mac.
    func removeAllRequests() {
        let identifiers = EveningReminderRequest.allIdentifiers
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
/// finishes, so a tap that launches the app is delivered. A notification
/// response can't run an App Intent, so the tap reaches the intent's path
/// through `openSession(from: .reminder)` instead.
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
            // After the work: a background launch for the Snooze action stays
            // alive until the request is added.
            await service?.received(category: category, action: action)
            handler()
        }
    }
}
