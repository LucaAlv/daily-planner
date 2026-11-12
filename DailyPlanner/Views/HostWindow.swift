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

/// The window a view sits in. SwiftUI doesn't say which window is which, so
/// File > New Task uses this to find the main windows and post to one of
/// them. Read on demand, so a view holding one doesn't redraw whenever its
/// window gains or loses focus.
@MainActor
final class HostWindow {
    fileprivate weak var view: PlatformView?
    /// Every reader's view, to list the windows they're in.
    fileprivate static let views = NSHashTable<PlatformView>.weakObjects()

    var window: PlatformWindow? { view?.window }

    /// The windows holding a `HostWindowReader`: the main windows.
    static var windows: [PlatformWindow] {
        views.allObjects.compactMap(\.window)
    }
}

/// A zero-size view that tells `host` which window it's in.
struct HostWindowReader {
    let host: HostWindow

    @MainActor fileprivate func attach(_ view: PlatformView) {
        host.view = view
        HostWindow.views.add(view)
    }
}

#if os(macOS)
extension HostWindowReader: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        attach(view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        attach(view)
    }
}
#else
extension HostWindowReader: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        attach(view)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        attach(view)
    }
}
#endif
