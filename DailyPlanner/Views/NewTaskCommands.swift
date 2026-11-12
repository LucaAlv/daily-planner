import SwiftUI

extension Notification.Name {
    /// Posted by File > New Task (⌘N). Only the key window's `RootView` acts on it.
    static let newTask = Notification.Name("de.lucaveh.DailyPlanner.newTask")
}

/// File > New Task (⌘N). On the Mac it takes over ⌘N from New Window, which
/// moves to ⌥⌘N like Mail's New Viewer Window.
///
/// The button posts a notification rather than calling a `@FocusedValue`
/// action: on the Mac, SwiftUI kept the menu item's first, empty value, so ⌘N
/// did nothing until the item was rebuilt. So it's always enabled, and does
/// nothing when no main window is key (e.g. only Settings is open).
struct NewTaskCommands: Commands {
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Task") { NotificationCenter.default.post(name: .newTask, object: nil) }
                .keyboardShortcut("n")
            #if os(macOS)
            Button("New Window") { openWindow(id: RootView.windowID) }
                .keyboardShortcut("n", modifiers: [.command, .option])
            #endif
        }
    }
}
