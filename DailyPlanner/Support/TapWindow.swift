/// Which main window takes an evening reminder's tap on the Mac, worked out
/// from the app's windows.
///
/// Generic over the window type, so the rule is tested without AppKit; the
/// view layer feeds it real windows. Every window hears the tap, so without
/// one rule the first observer, usually the oldest window, would take it.
nonisolated enum TapWindow {
    /// The key window if it's a main window, else the frontmost of
    /// `mainWindows` (visible or minimised, front to back), else nil: no main
    /// window is open.
    static func pick<Window: Equatable>(key: Window?, mainWindows: [Window]) -> Window? {
        if let key, mainWindows.contains(key) { return key }
        return mainWindows.first
    }
}
