import Foundation

/// Whether the app may show notifications, as the evening reminder needs it.
///
/// Foundation-only so the hostless tests cover it; `EveningReminder` maps
/// `UNAuthorizationStatus` onto it, as `CalendarEventStore` does for
/// `CalendarAccess`.
nonisolated enum NotificationAccess: Equatable, Sendable {
    /// The settings haven't been read yet: the first moment after launch.
    case checking
    /// The system hasn't been asked.
    case notDetermined
    /// Authorized, provisional, or (on iOS) ephemeral.
    case granted
    /// Turned off in System Settings, or a status this code doesn't know.
    case denied
}
