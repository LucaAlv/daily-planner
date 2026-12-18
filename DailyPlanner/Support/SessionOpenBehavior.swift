import SwiftUI

/// What a screen does when the evening session opens (a reminder tap, the
/// intent or the control). Most stay open; Recently Completed closes, and on
/// the Mac its pushed task detail then gets no `onDisappear` (#220).
enum SessionOpenBehavior {
    case staysOpen
    case closes

    /// Whether a task detail here writes its title and notes drafts as the
    /// session opens. Only one about to close does: one that stays keeps its
    /// drafts, as its untouched copy could otherwise write over what another
    /// window of the same task just saved.
    var commitsDrafts: Bool { self == .closes }
}

extension EnvironmentValues {
    /// Set to `.closes` by the screen the session's opening closes.
    @Entry var sessionOpenBehavior = SessionOpenBehavior.staysOpen
}
