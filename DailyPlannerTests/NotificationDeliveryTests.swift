import Testing

/// How the system's notification settings read for the evening reminder's
/// status line: shown somewhere, and held for Scheduled Summary.
@Suite("Notification delivery")
struct NotificationDeliveryTests {
    typealias Setting = NotificationDelivery.Setting

    func delivery(
        alert: Setting = .enabled, lockScreen: Setting = .disabled, notificationCenter: Setting = .disabled,
        style: NotificationDelivery.Style = .none, scheduledDelivery: Setting = .disabled,
        timeSensitive: Setting = .disabled
    ) -> NotificationDelivery {
        NotificationDelivery(
            alert: alert, lockScreen: lockScreen, notificationCenter: notificationCenter, style: style,
            scheduledDelivery: scheduledDelivery, timeSensitive: timeSensitive
        )
    }

    // MARK: Visible

    @Test func everyPlaceOffIsNotVisible() {
        #expect(!delivery().isVisible)
    }

    @Test func theLockScreenAloneIsVisible() {
        #expect(delivery(lockScreen: .enabled).isVisible)
    }

    @Test func notificationCenterAloneIsVisible() {
        #expect(delivery(notificationCenter: .enabled).isVisible)
    }

    @Test(arguments: [NotificationDelivery.Style.banner, .alert])
    func bannersOrAlertsAloneAreVisible(style: NotificationDelivery.Style) {
        #expect(delivery(style: style).isVisible)
    }

    /// `alertSetting` gates banners and alerts only: a place that's on still
    /// shows it, whatever the platform reports for alerts with style None.
    @Test func alertsTurnedOffHideBannersButNotThePlaces() {
        #expect(!delivery(alert: .disabled, style: .banner).isVisible)
        #expect(delivery(alert: .disabled, notificationCenter: .enabled).isVisible)
        #expect(delivery(alert: .disabled, lockScreen: .enabled).isVisible)
    }

    // Value: protects=an alert switch the platform doesn't report never hides banners or alerts, so no false "Won't show"; fails_when=the alert gate is tightened to `alert == .enabled`, as ".notSupported never counts as on" invites; why_new=only the Notification Center row read alert as not supported; seam=none; no_claim=what any real platform reports for alertSetting (values hand-built; the UNNotificationSettings mapping is untested)
    @Test func alertsNotSupportedStillCountThePlaces() {
        #expect(delivery(alert: .notSupported, notificationCenter: .enabled).isVisible)
        #expect(delivery(alert: .notSupported, style: .banner).isVisible)
        #expect(delivery(alert: .notSupported, style: .alert).isVisible)
    }

    @Test func placesThePlatformLacksDontMakeItVisible() {
        #expect(!delivery(lockScreen: .notSupported, notificationCenter: .notSupported).isVisible)
    }

    // MARK: Summarised

    @Test func scheduledDeliveryOnIsSummarised() {
        #expect(delivery(style: .banner, scheduledDelivery: .enabled).isSummarized)
    }

    // Value: protects=no "May come late" while the app may post Time Sensitive notifications, which skip Scheduled Summary; fails_when=isSummarized ignores timeSensitive; why_new=the reminder became Time Sensitive (#135); seam=none; no_claim=that the system honours the level (needs the entitlement and a signed build)
    @Test func timeSensitiveAllowedIsNotSummarised() {
        #expect(!delivery(style: .banner, scheduledDelivery: .enabled, timeSensitive: .enabled).isSummarized)
    }

    // Value: protects=the "May come late" line while the app's Time Sensitive switch is off, or the build lacks the entitlement; fails_when=isSummarized treats anything but .disabled as allowed; why_new=the reminder became Time Sensitive (#135); seam=none; no_claim=what an unsigned build reports for timeSensitiveSetting
    @Test(arguments: [Setting.disabled, .notSupported])
    func timeSensitiveOffOrMissingStaysSummarised(setting: Setting) {
        #expect(delivery(style: .banner, scheduledDelivery: .enabled, timeSensitive: setting).isSummarized)
    }

    @Test(arguments: [Setting.disabled, .notSupported])
    func scheduledDeliveryOffOrMissingIsNotSummarised(setting: Setting) {
        #expect(!delivery(style: .banner, scheduledDelivery: setting).isSummarized)
    }

    @Test func normalIsVisibleAndNotSummarised() {
        #expect(NotificationDelivery.normal.isVisible)
        #expect(!NotificationDelivery.normal.isSummarized)
    }
}
