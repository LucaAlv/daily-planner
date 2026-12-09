import Foundation

/// How the system would show a notification the app is allowed to post, as
/// far as the evening reminder's status line needs it. Foundation-only, like
/// `NotificationAccess`; `EveningReminder` maps `UNNotificationSettings` onto it.
///
/// Focus isn't here: the reminder is Time Sensitive, so a Focus that allows
/// Time Sensitive notifications lets it through, but no notification setting
/// says whether the Focus at the evening start will, so Settings' footer
/// covers it.
nonisolated struct NotificationDelivery: Equatable, Sendable {
    /// Mirrors `UNNotificationSetting`.
    enum Setting: Equatable, Sendable { case enabled, disabled, notSupported }
    /// Mirrors `UNAlertStyle`: banners, alerts, or neither.
    enum Style: Equatable, Sendable { case none, banner, alert }

    /// At least one place shows it: Lock Screen, Notification Center or
    /// banners/alerts.
    var isVisible: Bool
    /// Scheduled Summary holds it for the next summary: it's on, and Time
    /// Sensitive notifications aren't allowed, since a Time Sensitive one
    /// skips the summary.
    var isSummarized: Bool

    /// Before the first read, and wherever settings don't apply: shown, not
    /// summarised.
    static let normal = NotificationDelivery(isVisible: true, isSummarized: false)

    init(isVisible: Bool, isSummarized: Bool) {
        self.isVisible = isVisible
        self.isSummarized = isSummarized
    }

    /// From the raw settings. `.notSupported` never counts as on: a place the
    /// platform lacks doesn't show it, and a platform without Scheduled
    /// Summary (the Mac) never summarises. `alert` gates only banners and
    /// alerts: the headers don't say how it relates to the other places, so a
    /// place that's on counts whatever it reads, and "won't show" is never
    /// said while the reminder still lands somewhere. Only `.enabled` Time
    /// Sensitive lifts the summary: off for the app, or `.notSupported` (no
    /// entitlement, an unknown value), it's delivered at the normal level.
    init(
        alert: Setting, lockScreen: Setting, notificationCenter: Setting, style: Style,
        scheduledDelivery: Setting, timeSensitive: Setting
    ) {
        isVisible = lockScreen == .enabled || notificationCenter == .enabled
            || (alert != .disabled && style != .none)
        isSummarized = scheduledDelivery == .enabled && timeSensitive != .enabled
    }
}
