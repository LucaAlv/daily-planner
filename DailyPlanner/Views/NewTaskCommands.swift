import SwiftUI
#if os(macOS)
import AppKit
#endif

extension Notification.Name {
    /// Posted with the main window File > New Task acts in as its object.
    static let newTask = Notification.Name("de.lucaveh.DailyPlanner.newTask")
}

/// File > New Task (⌘N). On the Mac it takes over ⌘N from New Window, which
/// moves to ⌥⌘N like Mail's New Viewer Window.
///
/// The button picks the window itself rather than reading a `@FocusedValue`:
/// on the Mac, SwiftUI didn't refresh a menu item driven by one (a closure or
/// an `Equatable` value alike), so ⌘N stayed disabled or ran in another
/// window.
struct NewTaskCommands: Commands {
    /// Asked at each ⌘N whether it's open, rather than disabling the button
    /// while it isn't: SwiftUI refreshes the menu item only when the menu
    /// opens, so ⌘N stayed off after a retry had opened the store.
    let store: AppStore
    #if os(macOS)
    /// Set when ⌘N opened a window because none was open; that window's
    /// `RootView` takes the ⌘N when it appears.
    static var newTaskInNextWindow = false
    #endif

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Task", action: newTask)
                .keyboardShortcut("n")
            #if os(macOS)
            Button("New Window") { Self.openMainWindow() }
                .keyboardShortcut("n", modifiers: [.command, .option])
            #endif
        }
    }

    private func newTask() {
        #if os(macOS)
        let route = NewTaskRoute.resolve(
            canAddTasks: store.container != nil, failureShown: StoreFailureWindows.isAnyOpen,
            key: NSApp.keyWindow, mainWindows: Self.mainWindows,
            isCovered: { $0.attachedSheet != nil },
            owner: { $0.sheetParent ?? $0.parent }
        )
        switch route {
        case .act(let window):
            NotificationCenter.default.post(name: .newTask, object: window)
        case .raise(let window):
            window.makeKeyAndOrderFront(nil)
            NotificationCenter.default.post(name: .newTask, object: window)
        case .noWindow:
            // Set first: the new window's `RootView` can appear before
            // `openMainWindow()` returns.
            Self.newTaskInNextWindow = true
            if !Self.openMainWindow() {
                Self.newTaskInNextWindow = false
                NSSound.beep()
            }
        case .openWindow:
            if !Self.openMainWindow() { NSSound.beep() }
        case .blocked:
            NSSound.beep()
        }
        #else
        let mainWindows = HostWindow.windows
        let route = NewTaskRoute.resolve(
            // Every scene shows the error screen while the store isn't open.
            canAddTasks: store.container != nil, failureShown: true,
            key: mainWindows.first(where: \.isKeyWindow), mainWindows: mainWindows,
            isCovered: { $0.rootViewController?.presentedViewController != nil },
            owner: { _ in nil }
        )
        // No key main window means something else has the keyboard.
        if case .act(let window) = route {
            NotificationCenter.default.post(name: .newTask, object: window)
        }
        #endif
    }

    #if os(macOS)
    /// Visible or minimized main windows, front to back. A closed window can
    /// linger in `orderedWindows`, so it's skipped. Shared with the evening
    /// reminder's tap, which picks its window from them.
    static var mainWindows: [NSWindow] {
        NSApp.orderedWindows.filter { ($0.isVisible || $0.isMiniaturized) && HostWindow.windows.contains($0) }
    }

    /// Opens a main window the way the system does, so the window group needs
    /// no id (one would reset saved window frames): what the tab bar's + sends
    /// when a main window is key, and what a Dock click does otherwise (no
    /// window open, or Settings key).
    @discardableResult
    private static func openMainWindow() -> Bool {
        if let key = NSApp.keyWindow, HostWindow.windows.contains(key) {
            return NSApp.sendAction(#selector(NSResponder.newWindowForTab(_:)), to: nil, from: nil)
        }
        return NSApp.delegate?.applicationOpenUntitledFile?(NSApp) ?? false
    }

    /// The evening reminder's safety net: opens a main window only when none
    /// is open and one has attached since launch. Before that, a tap that
    /// launched the app lets SwiftUI open or restore the launch window, which
    /// takes the tap when it attaches; counting windows then could open a
    /// second.
    static func openMainWindowIfNone() -> MainWindowOutcome {
        guard HostWindow.hasAttachedSinceLaunch else { return .notYet }
        guard mainWindows.isEmpty else { return .present }
        return openMainWindow() ? .opened : .failed
    }
    #endif
}
