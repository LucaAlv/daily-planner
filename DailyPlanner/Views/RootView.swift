import SwiftData
import SwiftUI

/// Tab bar on iPhone, sidebar on iPad and Mac: Backlog · Goals · Timeline ·
/// Plan, and on iPhone and iPad Settings (the Mac has its Settings window).
///
/// Also owns the Plan tab's planned day and the morning gate, since only this
/// view knows both the tab selection and the scene phase. Each activation
/// re-reads the clock and the evening start from Settings, lets the planned
/// day follow the standard day if that changed (`PlanActivation`), and, the
/// first time on a calendar day with a past day unreviewed, opens the Plan tab
/// (`DayReview.gateIsDue`). `EveningSessionHandling` adds what the evening
/// reminder's tap and Settings closing do to the same state.
struct RootView: View {
    enum Section: Hashable {
        case backlog, goals, timeline, plan, settings
    }

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    /// Read only when the Evening Session control's request is taken, never
    /// in `body`, so it adds no redraws.
    @Environment(EveningReminder.self) private var reminder: EveningReminder?

    @State private var selection: Section = Self.launchSection
    /// The Plan tab's day, P, with the standard day and evening start last
    /// applied to it. Replaced on the first activation; assigned only from
    /// `PlanActivation`, here and in `EveningSessionHandling`.
    @State private var plan = PlanActivation(planDay: CalendarDay(.now))
    /// The day the morning gate last fired, as a `CalendarDay` number
    /// (`StoredDay.none`: never). Shared by every window, so it fires in one
    /// only.
    @AppStorage(StoredDay.morningGateKey) private var morningGateDay = StoredDay.none
    /// Set when ⌘N opened this window, so the gate doesn't take it away from
    /// the Backlog's quick entry. The next activation can still fire it.
    @State private var openedForNewTask = false
    @State private var backlogPath: [Todo] = []
    /// Set by ⌘N; the quick-entry field takes focus and clears it.
    @State private var focusQuickEntry = false
    /// This view's window, which File > New Task posts to.
    @State private var host = HostWindow()
    /// Plan's badge and Today's evening cue (`EveningStatusReader`).
    @State private var evening = EveningStatus()
    /// The Backlog and Evening Session controls ask for a screen here.
    private let screenRequest = ScreenRequest.shared
    /// The window's alert for a failed save in a task's detail, a checklist
    /// template or an undo.
    @State private var saveFailures = SaveFailureHost()

    /// Timeline, or in Debug builds the tab `-openTab backlog|goals|timeline|plan|settings`
    /// names ("today" still opens Timeline). The Mac has no Settings tab, so
    /// "settings" opens Timeline there.
    private static var launchSection: Section {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "openTab") {
        case "backlog": return .backlog
        case "goals": return .goals
        case "plan": return .plan
        #if os(iOS)
        case "settings": return .settings
        #endif
        default: return .timeline
        }
        #else
        return .timeline
        #endif
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab("Backlog", systemImage: "tray", value: .backlog) {
                NavigationStack(path: $backlogPath) { BacklogView(focusQuickEntry: $focusQuickEntry) }
            }
            Tab("Goals", systemImage: "target", value: .goals) {
                NavigationStack { GoalsView() }
            }
            Tab("Timeline", systemImage: "calendar.day.timeline.left", value: .timeline) {
                // The Timeline places the Evening card itself, inside the
                // stack: an inset around the stack never reaches the day pages,
                // so their last hours ran on under the card. A block detail
                // pushed from here shows no card.
                NavigationStack {
                    TimelineTab(evening: evening) { selection = .plan }
                }
            }
            Tab("Plan", systemImage: "moon.stars", value: .plan) {
                // Before the first activation nothing is applied, so the stored start reads.
                NavigationStack {
                    PlanView(
                        planDay: plan.planDay, evening: plan.appliedEvening ?? .stored(),
                        weekly: plan.appliedWeekly ?? .stored(), sessionOpenedAt: plan.sessionOpenedAt
                    )
                }
            }
            .badge(evening.badge)
            #if os(iOS)
            Tab("Settings", systemImage: "gearshape", value: .settings) {
                NavigationStack { SettingsView().navigationTitle("Settings") }
            }
            #endif
        }
        .tabViewStyle(.sidebarAdaptable)
        // Outside the tabs, so switching one or closing a screen leaves it up.
        .hostsSaveFailures(saveFailures)
        // Leaving Settings is what closing its sheet was: a new evening start
        // applies now (`EveningSessionHandling`).
        .onChange(of: selection) { old, _ in
            if old == .settings { NotificationCenter.default.post(name: .settingsClosed, object: nil) }
        }
        .background(
            EveningStatusReader(
                planDay: plan.planDay, evening: plan.appliedEvening ?? .stored(),
                weekly: plan.appliedWeekly ?? .stored(), status: $evening
            )
        )
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { activate() }
        }
        #if os(macOS)
        // The Mac's scene phase doesn't change on an app switch, only on
        // minimise and new windows, so an app left open overnight would
        // never activate.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            activate()
        }
        #endif
        // A control's intent can run after the activation.
        .onChange(of: screenRequest.pending) { _, pending in
            if pending != nil { openRequestedScreen() }
        }
        .eveningSessionHandling(selection: $selection, plan: $plan, host: host)
        .background(HostWindowReader(host: host))
        // Every window hears the post; it names the one to act in.
        .onReceive(NotificationCenter.default.publisher(for: .newTask)) { note in
            if let window = host.window, note.object as AnyObject? === window { newTask() }
        }
        #if os(macOS)
        .onAppear {
            // ⌘N opened this window because none was open.
            if NewTaskCommands.newTaskInNextWindow {
                NewTaskCommands.newTaskInNextWindow = false
                openedForNewTask = true
                newTask()
            }
        }
        #endif
    }

    /// A launch or a return from the background. Refreshes the clock first,
    /// since the app's own refresh may run after this.
    private func activate() {
        clock.refresh()
        plan = plan.applying(.activate, stored: .stored(), weekly: .stored(), now: clock.currentDate)
        // A screen asked for wins over the gate, which stays due for the
        // next activation.
        if openRequestedScreen() { return }
        openPlanIfGateIsDue()
    }

    /// Opens the screen a control asked for, if any. The evening session goes
    /// through `EveningReminder.openSession`, like the Open Evening Session
    /// intent: `EveningSessionHandling` takes it once the scene is active and
    /// picks the window, so this takes it whatever the scene phase.
    @discardableResult
    private func openRequestedScreen() -> Bool {
        switch screenRequest.take() {
        case .backlog:
            selection = .backlog
            backlogPath.removeAll()
            return true
        case .eveningSession:
            // Every scene injects the reminder; without one nothing opens,
            // so the morning gate still runs.
            guard let reminder else { return false }
            reminder.openSession(from: .control)
            return true
        case nil:
            return false
        }
    }

    /// The morning gate: selects the Plan tab and nothing more. Fetched here
    /// rather than through `@Query`, which would redraw every tab on every
    /// block change, and only when the gate hasn't fired today. Every review,
    /// but only the past blocks that can make a day unreviewed
    /// (`Block.reviewCandidates`), not all of history.
    private func openPlanIfGateIsDue() {
        if openedForNewTask {
            openedForNewTask = false
            return
        }
        let lastGateDay = StoredDay.day(morningGateDay)
        if lastGateDay == clock.today { return }
        guard let reviews = try? modelContext.fetch(FetchDescriptor<DayReview>()),
              let blocks = try? Block.reviewCandidates(before: clock.today, reviews: reviews).flatMap({
                  try modelContext.fetch(FetchDescriptor(predicate: $0))
              }),
              DayReview.gateIsDue(blocks: blocks, reviews: reviews, today: clock.today, lastGateDay: lastGateDay)
        else { return }
        selection = .plan
        morningGateDay = StoredDay.number(clock.today)
    }

    /// ⌘N: back to the Backlog's list, where the quick-entry field lives.
    private func newTask() {
        selection = .backlog
        backlogPath.removeAll()
        focusQuickEntry = true
    }
}

#Preview {
    RootView()
        .environment(DayClock())
        .modelContainer(for: AppSchema.models, inMemory: true)
}
