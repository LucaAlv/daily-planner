import SwiftData
import SwiftUI

/// Tab bar on iPhone, sidebar on iPad and Mac.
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
        case backlog, today, plan
    }

    @Environment(DayClock.self) private var clock
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @State private var selection: Section = Self.launchSection
    /// The Plan tab's day, P, with the standard day and evening start last
    /// applied to it. Replaced on the first activation; assigned only from
    /// `PlanActivation`, here and in `EveningSessionHandling`.
    @State private var plan = PlanActivation(planDay: Calendar.current.startOfDay(for: .now))
    /// The day the morning gate last fired, as reference-date seconds (0:
    /// never). Shared by every window, so it fires in one only.
    @AppStorage("morningGateDay") private var morningGateDay: Double = 0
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Today, or in Debug builds the tab `-openTab backlog|today|plan` names.
    private static var launchSection: Section {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "openTab") {
        case "backlog": return .backlog
        case "plan": return .plan
        default: return .today
        }
        #else
        return .today
        #endif
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab("Backlog", systemImage: "tray", value: .backlog) {
                NavigationStack(path: $backlogPath) { BacklogView(focusQuickEntry: $focusQuickEntry) }
            }
            Tab("Today", systemImage: "calendar.day.timeline.left", value: .today) {
                NavigationStack { TodayView() }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if evening.showsCue {
                            EveningCue(status: evening) { selection = .plan }
                                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .animation(Motion.settle(reduceMotion: reduceMotion), value: evening.showsCue)
            }
            Tab("Plan", systemImage: "moon.stars", value: .plan) {
                // Before the first activation nothing is applied, so the stored start reads.
                NavigationStack {
                    PlanView(
                        planDay: $plan.planDay, evening: plan.appliedEvening ?? .stored(),
                        sessionOpenedAt: plan.sessionOpenedAt
                    )
                }
            }
            .badge(evening.badge)
        }
        .tabViewStyle(.sidebarAdaptable)
        .background(
            EveningStatusReader(planDay: plan.planDay, evening: plan.appliedEvening ?? .stored(), status: $evening)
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
        plan = plan.applying(.activate, stored: .stored(), now: clock.currentDate)
        openPlanIfGateIsDue()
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
        let lastGateDay = morningGateDay == 0 ? nil : Date(timeIntervalSinceReferenceDate: morningGateDay)
        if let lastGateDay, Calendar.current.isDate(lastGateDay, inSameDayAs: clock.today) { return }
        guard let reviews = try? modelContext.fetch(FetchDescriptor<DayReview>()),
              let blocks = try? Block.reviewCandidates(before: clock.today, reviews: reviews).flatMap({
                  try modelContext.fetch(FetchDescriptor(predicate: $0))
              }),
              DayReview.gateIsDue(blocks: blocks, reviews: reviews, today: clock.today, lastGateDay: lastGateDay)
        else { return }
        selection = .plan
        morningGateDay = clock.today.timeIntervalSinceReferenceDate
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
        .modelContainer(for: [Todo.self, ChecklistItem.self, Block.self, DayReview.self], inMemory: true)
}
