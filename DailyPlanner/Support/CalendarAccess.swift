import Foundation

/// Whether the app may read calendar events. Anything but `.granted` shows the
/// timeline without events. The app never prompts on its own: the system
/// prompt comes only from a "Show Calendar" button (Today's empty day, Plan's
/// capacity bar) or Settings, where the reason for it is on screen.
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

        /// The shorter title of the button beside a note in Today or Plan.
        var inlineTitle: String {
            switch self {
            case .requestAccess: "Show Calendar"
            #if os(macOS)
            case .openSystemSettings: "Open System Settings"
            #else
            case .openSystemSettings: "Open Settings"
            #endif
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
        case .notDetermined: "Timeline and Plan show your events once you allow access."
        case .unavailable(.denied): "Timeline and Plan show no calendar events. Turn on Full Access in System Settings."
        case .unavailable(.writeOnly): "Daily Planner needs Full Access to read your events."
        case .unavailable(.restricted): "Screen Time or a device profile blocks calendar access."
        }
    }

    /// The capacity bar's note that free time ignores calendar events, since
    /// without full access the store returns none and the bar would read as if
    /// the calendar were empty. Nil with full access. The way out is the
    /// button beside it (`action`'s `inlineTitle`), unless there is none
    /// (restricted), when the note says why.
    var capacityNote: String? {
        switch self {
        case .granted: nil
        case .notDetermined: "Your calendar isn't shown or counted."
        case .unavailable(.denied), .unavailable(.writeOnly): "Calendar access is off."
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
