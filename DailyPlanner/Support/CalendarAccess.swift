import Foundation

/// Whether the app may read calendar events. Anything but `.granted` shows the
/// timeline without events and never prompts again on its own.
///
/// Foundation-only so the hostless tests cover it; `CalendarEventStore` maps
/// `EKAuthorizationStatus` onto it.
nonisolated enum CalendarAccess: Equatable, Sendable {
    enum Reason: Equatable, Sendable { case denied, restricted, writeOnly }

    /// What Settings offers for an access state.
    enum Action: Equatable, Sendable {
        /// The system prompt. System Settings can't grant access before the
        /// app has asked: the Mac doesn't even list the app until then.
        case requestAccess
        /// The app's page in Settings on iOS, Privacy › Calendars on the Mac.
        case openSystemSettings

        var title: String {
            switch self {
            case .requestAccess: "Allow Access…"
            case .openSystemSettings: "Open System Settings"
            }
        }
    }

    case notDetermined
    case granted
    case unavailable(Reason)

    /// Settings' status row.
    var status: String {
        switch self {
        case .granted: "Full Access"
        case .notDetermined: "Not Asked"
        case .unavailable(.denied): "Off"
        case .unavailable(.writeOnly): "Add Events Only"
        case .unavailable(.restricted): "Restricted"
        }
    }

    /// Settings' footer under the status. Nil with full access, where the
    /// calendar list follows instead.
    var explanation: String? {
        switch self {
        case .granted: nil
        case .notDetermined: "Today and Plan show your events once you allow access."
        case .unavailable(.denied): "Today and Plan show no calendar events. Turn on Full Access in System Settings."
        case .unavailable(.writeOnly): "Daily Planner needs Full Access to read your events."
        case .unavailable(.restricted): "Screen Time or a device profile blocks calendar access."
        }
    }

    /// The capacity bar's note that free time ignores calendar events, since
    /// without full access the store returns none and the bar would read as if
    /// the calendar were empty. Nil with full access. Says the way out unless
    /// there is none (restricted).
    var capacityNote: String? {
        switch self {
        case .granted: nil
        case .notDetermined, .unavailable(.denied), .unavailable(.writeOnly):
            "Calendar events not counted. Allow access in Settings."
        case .unavailable(.restricted): "Calendar events not counted: calendar access is restricted."
        }
    }

    /// Nil when restricted: nothing in Settings can change it.
    var action: Action? {
        switch self {
        case .notDetermined: .requestAccess
        case .granted, .unavailable(.denied), .unavailable(.writeOnly): .openSystemSettings
        case .unavailable(.restricted): nil
        }
    }
}
