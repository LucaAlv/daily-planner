import SwiftUI

extension Notification.Name {
    /// Posted when Settings closes: the iOS sheet disappearing, or the Mac
    /// Settings window about to close. Every `RootView` receives it, as it does
    /// ⌘N's `.newTask`, since each window keeps its own Plan state.
    static let settingsClosed = Notification.Name("de.lucaveh.DailyPlanner.settingsClosed")
}

/// What `RootView` does about the evening start beyond what it does on
/// activation, kept in one modifier so `RootView`, which the parallel batches
/// also touch, gains a single line.
///
/// A new start from Settings applies when Settings closes (or at the next
/// activation), all at once: P and review eligibility change together, and a
/// review open behind the iOS sheet isn't pulled away while the time moves.
struct EveningSessionHandling: ViewModifier {
    @Binding var plan: PlanActivation

    @Environment(DayClock.self) private var clock

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .settingsClosed)) { _ in
                applyEveningStart()
            }
    }

    /// Copies the stored start into `plan` and lets P follow the standard day
    /// by the normal rule. Never `activate()`, which would also run the
    /// morning gate and use up `openedForNewTask`. It does nothing when the
    /// start is the one already applied (`PlanActivation`), so opening
    /// Settings at 17:55 and closing it at 18:05 doesn't flip P mid-use.
    /// The start is read from `UserDefaults` here rather than through
    /// `@AppStorage`, so typing a time into the Mac's field redraws neither
    /// `RootView` nor Plan per segment.
    private func applyEveningStart() {
        let result = plan.applying(.settingsClosed, stored: EveningTime.stored(), now: clock.currentDate)
        if result != plan { plan = result }
    }
}

extension View {
    func eveningSessionHandling(plan: Binding<PlanActivation>) -> some View {
        modifier(EveningSessionHandling(plan: plan))
    }
}
