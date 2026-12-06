import Foundation

/// How the system would show a notification the app is allowed to post, as
/// far as the evening reminder's status line needs it. Foundation-only, like
/// `NotificationAccess`; `EveningReminder` maps `UNNotificationSettings` onto it.
///
/// Focus isn't here: no notification setting says whether a Focus will
/// silence the app at the evening start, so Settings' footer covers it.
nonisolated struct NotificationDelivery: Equatable, Sendable {
    /// Mirrors `UNNotificationSetting`.
    enum Setting: Equatable, Sendable { case enabled, disabled, notSupported }
    /// Mirrors `UNAlertStyle`: banners, alerts, or neither.
    enum Style: Equatable, Sendable { case none, banner, alert }

    /// At least one place shows it: Lock Screen, Notification Center or
    /// banners/alerts.
    var isVisible: Bool
    /// Scheduled Summary holds it for the next summary.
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
    /// said while the reminder still lands somewhere.
    init(alert: Setting, lockScreen: Setting, notificationCenter: Setting, style: Style, scheduledDelivery: Setting) {
        isVisible = lockScreen == .enabled || notificationCenter == .enabled
            || (alert != .disabled && style != .none)
        isSummarized = scheduledDelivery == .enabled
    }
}
