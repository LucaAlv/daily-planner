import SwiftData
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The app's rhythm in three steps, one per tab, each with that tab's symbol:
/// capture any time, plan in the evening, work from Today. Today's empty day
/// shows it until anything is planned (the first-run orientation, chosen over
/// a welcome sheet: nothing to dismiss, nothing between launch and capture).
/// The evening step names the start set in Settings.
struct RhythmSteps: View {
    @AppStorage(EveningTime.key) private var eveningMinute = EveningTime.defaultMinute
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

    private var eveningStart: String {
        EveningTime(minuteOfDay: eveningMinute).date(on: .now).formatted(date: .omitted, time: .shortened)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            step(
                "tray", "Capture any time",
                "Type tasks into the Backlog as they come up. An estimate is optional."
            )
            step(
                "moon.stars", "Plan in the evening",
                "From \(eveningStart), look back at today, then drag tasks onto tomorrow."
            )
            step(
                "calendar.day.timeline.left", "Work from the Timeline",
                "Your plan beside your calendar. Tick blocks off as you finish them."
            )
        }
    }

    private func step(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.m) {
            Image(systemName: symbol)
                .font(TypeScale.body)
                .foregroundStyle(.secondary)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.half) {
                Text(title)
                    .font(TypeScale.heading)
                Text(detail)
                    .font(TypeScale.subhead)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Add a Task": the Backlog's quick entry, focused, as File > New Task (⌘N)
/// does.
struct NewTaskButton: View {
    var title = "Add a Task"

    @State private var trigger = NewTaskTrigger()

    var body: some View {
        Button(title, action: trigger.post)
            .background(trigger.reader)
    }
}

/// Opens the Backlog's quick entry in the window `reader` sits in, by
/// posting File > New Task's notification to it; that window's `RootView`
/// acts on it.
@MainActor
final class NewTaskTrigger {
    private let box = WindowBox()

    /// Put it in the view's background.
    var reader: some View {
        WindowBoxReader(box: box).frame(width: 0, height: 0).accessibilityHidden(true)
    }

    func post() {
        guard let window = box.window else { return }
        NotificationCenter.default.post(name: .newTask, object: window)
    }
}

/// The window a view sits in, held weakly. Unlike `HostWindowReader` it
/// doesn't count its window as a main window for File > New Task's routing.
private final class WindowBox {
    weak var view: PlatformViewBox?
    var window: PlatformWindow? { view?.window }
}

#if os(macOS)
private final class PlatformViewBox: NSView {}

private struct WindowBoxReader: NSViewRepresentable {
    let box: WindowBox

    func makeNSView(context: Context) -> PlatformViewBox {
        let view = PlatformViewBox()
        box.view = view
        return view
    }

    func updateNSView(_ view: PlatformViewBox, context: Context) {
        box.view = view
    }
}
#else
private final class PlatformViewBox: UIView {}

private struct WindowBoxReader: UIViewRepresentable {
    let box: WindowBox

    func makeUIView(context: Context) -> PlatformViewBox {
        let view = PlatformViewBox()
        view.isUserInteractionEnabled = false
        box.view = view
        return view
    }

    func updateUIView(_ view: PlatformViewBox, context: Context) {
        box.view = view
    }
}
#endif

// MARK: - First run

enum FirstRun {
    /// Whether the store holds any block: none means nothing was planned yet.
    static var anyBlock: FetchDescriptor<Block> {
        var descriptor = FetchDescriptor<Block>()
        descriptor.fetchLimit = 1
        return descriptor
    }

    /// Whether the store holds any task, open or not: none means nothing was
    /// captured yet.
    static var anyTodo: FetchDescriptor<Todo> {
        var descriptor = FetchDescriptor<Todo>()
        descriptor.fetchLimit = 1
        return descriptor
    }

    /// Today's empty-day message: a readable measure on iPad and the Mac.
    static let messageMaxWidth: CGFloat = 400
}
