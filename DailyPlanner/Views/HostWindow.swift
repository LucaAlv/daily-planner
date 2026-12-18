import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

#if os(macOS)
typealias PlatformWindow = NSWindow
private typealias PlatformView = NSView
#else
typealias PlatformWindow = UIWindow
private typealias PlatformView = UIView
#endif

extension Notification.Name {
    /// Posted with a `HostWindow` as its object when its reader's view has
    /// moved into a window. A window can take a pending evening reminder tap
    /// only once it exists, and on the Mac a tap that launched the app can
    /// land before any window does.
    static let hostWindowAttached = Notification.Name("de.lucaveh.DailyPlanner.hostWindowAttached")
}

/// The window a view sits in. SwiftUI doesn't say which window is which, so
/// File > New Task uses this to find the main windows and post to one of
/// them. Read on demand, so a view holding one doesn't redraw whenever its
/// window gains or loses focus.
@MainActor
final class HostWindow {
    fileprivate weak var view: PlatformView?
    /// Every reader's view, to list the windows they're in.
    fileprivate static let views = NSHashTable<PlatformView>.weakObjects()

    /// Whether any main window has attached since launch: explicit window
    /// readiness, rather than the order of the activation and the tap's
    /// delivery, which doesn't say whether a notification launched the process.
    private(set) static var hasAttachedSinceLaunch = false

    var window: PlatformWindow? { view?.window }

    /// The windows holding a `HostWindowReader`: the main windows.
    static var windows: [PlatformWindow] {
        views.allObjects.compactMap(\.window)
    }

    fileprivate func didAttach() {
        Self.hasAttachedSinceLaunch = true
        NotificationCenter.default.post(name: .hostWindowAttached, object: self)
    }
}

/// A zero-size view that tells `host` which window it's in.
struct HostWindowReader {
    let host: HostWindow

    @MainActor fileprivate func attach(_ view: ReaderView) {
        view.host = host
        host.view = view
        HostWindow.views.add(view)
    }
}

/// The reader's view, which reports moving into a window to its host.
private final class ReaderView: PlatformView {
    weak var host: HostWindow?

    #if os(macOS)
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { host?.didAttach() }
    }
    #else
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { host?.didAttach() }
    }
    #endif
}

#if os(macOS)
/// The main windows on the error screen (`StoreGate`). They hold no
/// `HostWindowReader`, since `RootView` isn't in them, so ⌘N reads this to
/// tell one being open from no window at all.
@MainActor
enum StoreFailureWindows {
    fileprivate static let views = NSHashTable<NSView>.weakObjects()

    /// Visible or minimized, as `NewTaskCommands.mainWindows`: a closed
    /// window can linger.
    static var isAnyOpen: Bool {
        views.allObjects.compactMap(\.window).contains { $0.isVisible || $0.isMiniaturized }
    }
}

/// Counts its window in `StoreFailureWindows`. Only in the main window
/// group: the Settings window's Templates tab shows the error screen too.
struct StoreFailureWindowReader: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        StoreFailureWindows.views.add(view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
#endif

#if os(macOS)
extension HostWindowReader: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = ReaderView()
        attach(view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if let view = view as? ReaderView { attach(view) }
    }
}
#else
extension HostWindowReader: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = ReaderView()
        view.isUserInteractionEnabled = false
        attach(view)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        if let view = view as? ReaderView { attach(view) }
    }
}
#endif
