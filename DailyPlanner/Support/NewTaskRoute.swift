/// Where File > New Task (⌘N) acts, worked out from the app's windows.
///
/// Generic over the window type, so the rules are tested without AppKit or
/// UIKit; `NewTaskCommands` feeds it real windows.
enum NewTaskRoute<Window: Equatable>: Equatable {
    /// The key window is a main window with nothing over it: act there.
    case act(Window)
    /// No main window is key, e.g. Settings is: bring this one forward and
    /// act there.
    case raise(Window)
    /// A sheet, alert or popover is up over the main window: acting would
    /// land behind it. Or the store isn't open (`AppStore`), so no window
    /// could take the task.
    case blocked
    /// No main window is open.
    case noWindow

    /// - Parameters:
    ///   - canAddTasks: Whether the store is open.
    ///   - key: The key window, if any.
    ///   - mainWindows: The open main windows, front to back.
    ///   - isCovered: Whether a sheet, alert or popover is up over a main window.
    ///   - owner: The window a sheet or popover window belongs to, if any.
    static func resolve(
        canAddTasks: Bool, key: Window?, mainWindows: [Window],
        isCovered: (Window) -> Bool, owner: (Window) -> Window?
    ) -> Self {
        guard canAddTasks else { return .blocked }
        if let key {
            if mainWindows.contains(key) { return isCovered(key) ? .blocked : .act(key) }
            if let owner = owner(key), mainWindows.contains(owner) { return .blocked }
        }
        if let front = mainWindows.first(where: { !isCovered($0) }) { return .raise(front) }
        return mainWindows.isEmpty ? .noWindow : .blocked
    }
}
