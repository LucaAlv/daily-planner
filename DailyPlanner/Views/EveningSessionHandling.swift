import SwiftUI
#if os(macOS)
import AppKit
import Combine
#endif

extension Notification.Name {
    /// Posted when Settings closes: the iOS sheet disappearing, or the Mac
    /// Settings window about to close. Every `RootView` receives it, as it does
    /// ⌘N's `.newTask`, since each window keeps its own Plan state.
    static let settingsClosed = Notification.Name("de.lucaveh.DailyPlanner.settingsClosed")
}

/// What `RootView` does about the evening session beyond what it does on
/// activation, kept in one modifier so `RootView`, which the parallel batches
/// also touch, gains a single line:
///
/// - **A new evening start or planning day** from Settings applies when
///   Settings closes (or at the next activation), all at once: P and review eligibility change
///   together, and a review open behind the iOS sheet isn't pulled away while
///   the time moves.
/// - **Opening the evening session**, from a reminder tap or the Open Evening
///   Session intent, opens Plan on its standard day, review first. It works
///   like the morning gate: there's no window routing. The service holds a
///   pending flag, and one `RootView` takes it at the places below.
/// - **Plan in front** keeps the service's `planWindows` current, so a reminder
///   isn't shown while you're in the session, and delivered ones are removed
///   once Plan is shown.
///
/// Its body reads only `reminder?.pendingEveningSession` from the service,
/// never `request`, `schedule` or `access`, so a Settings change doesn't
/// redraw the `TabView`.
struct EveningSessionHandling: ViewModifier {
    @Binding var selection: RootView.Section
    @Binding var plan: PlanActivation
    let host: HostWindow

    @Environment(DayClock.self) private var clock
    @Environment(EveningReminder.self) private var reminder: EveningReminder?
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .settingsClosed)) { _ in
                applyEveningStart()
            }
            // The take points for an open (a reminder tap, the intent or the
            // control). One
            // that launches the app or brings it forward is an activation; one
            // while the app is in front changes the flag; a window that
            // appears after the open takes it as it appears (a flag set with
            // no window waits for one).
            .onChange(of: reminder?.pendingEveningSession) { _, pending in
                if pending == true { takeSessionIfMine() }
            }
            .onChange(of: scenePhase, initial: true) { _, _ in
                takeSessionIfMine()
                updatePlanPresence()
            }
            .onAppear {
                takeSessionIfMine()
                updatePlanPresence()
            }
            .onChange(of: selection) { updatePlanPresence() }
            .onDisappear { reminder?.planIsFrontmost(false, host: ObjectIdentifier(host)) }
            #if os(macOS)
            // The Mac's scene phase doesn't change on an app switch.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                takeSessionIfMine()
                updatePlanPresence()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                updatePlanPresence()
            }
            // An open that launched the app can land before any window has
            // attached, after the last activation: the reader reports
            // attaching, and the window becoming key is the last take point.
            .onReceive(NotificationCenter.default.publisher(for: .hostWindowAttached, object: host)) { _ in
                takeSessionIfMine()
                updatePlanPresence()
            }
            .onReceive(windowChanges) { note in
                guard let window = host.window, note.object as AnyObject? === window else { return }
                if note.name == NSWindow.didBecomeKeyNotification { takeSessionIfMine() }
                updatePlanPresence()
            }
            #endif
    }

    // MARK: The evening start

    /// Copies the stored start and Weekly Goals setting into `plan` and lets
    /// P follow the standard day by the normal rule. Never `activate()`, which would also run the
    /// morning gate and use up `openedForNewTask`. It does nothing when the
    /// start is the one already applied (`PlanActivation`), so opening
    /// Settings at 17:55 and closing it at 18:05 doesn't flip P mid-use.
    /// The start is read from `UserDefaults` here rather than through
    /// `@AppStorage`, so typing a time into the Mac's field redraws neither
    /// `RootView` nor Plan per segment.
    private func applyEveningStart() {
        let result = plan.applying(
            .settingsClosed, stored: EveningTime.stored(), weekly: .stored(), now: clock.currentDate
        )
        if result != plan { plan = result }
    }

    // MARK: Opening the session

    /// Takes a pending open (a reminder tap, the intent or the control) if
    /// this is the
    /// window the rules pick: on iOS the first whose own scene is active (a
    /// retained iPad scene in the background never takes it), on the Mac the
    /// key main window, else the frontmost one, raised.
    private func takeSessionIfMine() {
        guard let reminder, reminder.pendingEveningSession else { return }
        #if os(macOS)
        guard let window = host.window else {
            reminder.logTapWaiting(reason: "no-attached-window")
            return
        }
        let picked = TapWindow.pick(key: NSApp.keyWindow, mainWindows: NewTaskCommands.mainWindows)
        guard picked == window, reminder.takePendingEveningSession() else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        if !window.isKeyWindow { window.makeKeyAndOrderFront(nil) }
        reminder.logTapTaken(by: "\(window.windowNumber)")
        #else
        guard scenePhase == .active, reminder.takePendingEveningSession() else { return }
        reminder.logTapTaken(by: "scene")
        #endif
        openEveningSession()
    }

    /// Selects Plan and applies `.tap` (any open of the session: the intent's
    /// and the control's too): P on the standard day for this moment
    /// (even over a side picked by hand), and the instant recorded
    /// (`sessionOpenedAt`), which sends a Plan session that has ended back to
    /// its intro. It goes through `PlanActivation` like
    /// activation and Settings closing, so the three commute.
    private func openEveningSession() {
        clock.refresh()
        selection = .plan
        plan = plan.applying(.tap, stored: EveningTime.stored(), weekly: .stored(), now: clock.currentDate)
    }

    // MARK: Plan in front

    /// Whether Plan is selected in a frontmost window: on iOS its scene is
    /// active; on the Mac the window is key, or main in an active app, and not
    /// minimised. A window left on Plan in the background doesn't count. No
    /// time gate: before today's start any delivered reminder is from an
    /// earlier evening, and Plan's morning flow answers what it asked for.
    private func updatePlanPresence() {
        guard let reminder else { return }
        reminder.planIsFrontmost(selection == .plan && isFrontmost, host: ObjectIdentifier(host))
    }

    private var isFrontmost: Bool {
        #if os(macOS)
        guard let window = host.window, !window.isMiniaturized else { return false }
        return window.isKeyWindow || (window.isMainWindow && NSApp.isActive)
        #else
        return scenePhase == .active
        #endif
    }

    #if os(macOS)
    private var windowChanges: AnyPublisher<Notification, Never> {
        let names: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
            NSWindow.didBecomeMainNotification, NSWindow.didResignMainNotification,
            NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
        ]
        return Publishers.MergeMany(names.map { NotificationCenter.default.publisher(for: $0) }).eraseToAnyPublisher()
    }
    #endif
}

extension View {
    func eveningSessionHandling(
        selection: Binding<RootView.Section>, plan: Binding<PlanActivation>, host: HostWindow
    ) -> some View {
        modifier(EveningSessionHandling(selection: selection, plan: plan, host: host))
    }
}
