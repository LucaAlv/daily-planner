import SwiftData
import SwiftUI

/// What needs the store, or why it isn't open in its place: the main
/// window's `RootView`, and the Templates tab of the Mac's Settings, whose
/// other tabs work without it.
struct StoreGate<Content: View>: View {
    let store: AppStore
    @ViewBuilder let content: () -> Content

    var body: some View {
        switch store.state {
        case .open(let container):
            content().modelContainer(container)
        case .failed(let failure):
            StoreFailureView(failure: failure) {
                store.retry()
                return store.failure == nil
            }
        }
    }
}

/// The store couldn't be opened: what happened, that nothing was deleted, and
/// Try Again. Never offers to reset or delete anything (`StoreFailure`).
///
/// The quiet retries when the app comes to the front (`AppStore`) show and
/// announce nothing here: either the app opens, or the screen stays.
private struct StoreFailureView: View {
    let failure: StoreFailure
    /// Returns whether the store is open now.
    let retry: () -> Bool
    @State private var isRetrying = false
    @State private var stillFailed = false

    var body: some View {
        CenteredScroll {
            ContentUnavailableView {
                Label(failure.title, systemImage: "exclamationmark.triangle")
            } description: {
                Text(failure.message(on: .current))
            } actions: {
                // The Mac puts actions side by side.
                VStack(spacing: Spacing.m) {
                    if failure.canRetry {
                        Button("Try Again", action: tryAgain)
                            .buttonStyle(.borderedProminent)
                            .tint(Palette.accentFill)
                            // iOS draws this view's actions small, under 44 pt.
                            .controlSize(.large)
                            .disabled(isRetrying)
                            #if os(macOS)
                            .keyboardShortcut(.defaultAction)
                            #endif
                        if stillFailed {
                            Text(StoreFailure.stillFailed)
                                .font(TypeScale.subhead)
                        }
                    }
                    // For a bug report; the whole error is in the system log.
                    Text("Error \(failure.code)")
                        .font(TypeScale.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private func tryAgain() {
        isRetrying = true
        stillFailed = false
        Task {
            // Opening blocks the main thread: the disabled button and the
            // line's going show first, so a second failure reads as an answer.
            try? await Task.sleep(for: .milliseconds(150))
            if retry() {
                AccessibilityNotification.ScreenChanged().post()
            } else {
                isRetrying = false
                stillFailed = true
                // High priority, as `QuickCapture`'s failure message.
                var announcement = AttributedString(StoreFailure.stillFailed)
                announcement.accessibilitySpeechAnnouncementPriority = .high
                AccessibilityNotification.Announcement(announcement).post()
            }
        }
    }
}

#Preview("Can't open") {
    StoreFailureView(failure: StoreFailure(CocoaError(.fileReadCorruptFile))) { false }
}

#Preview("Newer version") {
    StoreFailureView(failure: StoreFailure(StoreUpgrade.Refusal(url: URL(filePath: "/Preview.store")))) { false }
}
