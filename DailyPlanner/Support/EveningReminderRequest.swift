import Foundation

/// The notification the evening reminder wants scheduled, as a value, so the
/// hostless tests reach the rule for when one is wanted and what it says.
/// `EveningReminder` turns it into a `UNNotificationRequest`.
nonisolated struct EveningReminderRequest: Equatable, Sendable {
    /// The one repeating request. Adding a request with an existing identifier
    /// replaces it.
    static let dailyIdentifier = "evening-reminder"
    /// The DEBUG `-eveningReminderTest` request: a one-off with the same
    /// category and text, so it never replaces the daily one and a reconcile
    /// never removes it.
    static let testIdentifier = "evening-reminder-test"
    /// Shared by both, so a tap on either takes the same path.
    static let category = "evening-reminder"
    /// The stored choice, per device in `UserDefaults`. `EveningReminder` is
    /// its only writer.
    static let isOnKey = "eveningReminderOn"

    static let title = "Evening Session"
    /// True wherever the tap lands: an older unreviewed day first, planning
    /// when today had no blocks, or the morning flow after a stale tap.
    static let body = "Time to look back on the day and plan ahead."

    let hour: Int
    let minute: Int

    /// Only an hour and a minute (no day, no time zone), so a repeating
    /// calendar trigger fires every day on the device's wall clock, through
    /// DST and time zone changes.
    var dateComponents: DateComponents {
        DateComponents(hour: hour, minute: minute)
    }

    /// A request only when the reminder is on and notifications are allowed.
    /// While `.checking` nothing is wanted, but nothing may be removed either:
    /// the caller doesn't reconcile until the first read is in.
    static func wanted(isOn: Bool, access: NotificationAccess, evening: EveningTime) -> EveningReminderRequest? {
        guard isOn, access == .granted else { return nil }
        return EveningReminderRequest(hour: evening.hour, minute: evening.minute)
    }
}
