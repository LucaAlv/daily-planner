import Foundation
import UserNotifications

/// The notification requests the evening reminder hands the system, and how a
/// pending one reads back. The one file of the reminder's Support code that
/// imports UserNotifications, so the hostless tests reach the built requests;
/// `EveningReminderRequest.swift` stays free of it.
///
/// Every request is Time Sensitive, so Scheduled Summary and a Focus that
/// allows Time Sensitive notifications don't hold it back. That needs the
/// `com.apple.developer.usernotifications.time-sensitive` entitlement; without
/// it, or with Time Sensitive turned off for the app, the system delivers it
/// at the normal level.
extension EveningReminderRequest {
    /// The weekday reminders, the snooze and the DEBUG test reminder share it.
    nonisolated static func content() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        content.interruptionLevel = .timeSensitive
        return content
    }

    /// Repeats every week on this weekday, hour and minute.
    nonisolated var notificationRequest: UNNotificationRequest {
        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        return UNNotificationRequest(identifier: identifier, content: Self.content(), trigger: trigger)
    }

    /// Fires once, `seconds` from now: the snooze and the DEBUG test
    /// reminder. `seconds` must be > 0 (the trigger raises otherwise), which
    /// the callers check.
    nonisolated static func oneOffRequest(identifier: String, seconds: TimeInterval) -> UNNotificationRequest {
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        return UNNotificationRequest(identifier: identifier, content: content(), trigger: trigger)
    }
}

extension PendingEveningReminder {
    /// What the reconcile pass compares of a pending request.
    nonisolated init(_ request: UNNotificationRequest) {
        let trigger = request.trigger as? UNCalendarNotificationTrigger
        let components = trigger?.dateComponents
        self.init(
            identifier: request.identifier, repeats: trigger?.repeats ?? false,
            weekday: components?.weekday, hour: components?.hour, minute: components?.minute,
            title: request.content.title, body: request.content.body, category: request.content.categoryIdentifier,
            isTimeSensitive: request.content.interruptionLevel == .timeSensitive
        )
    }
}
