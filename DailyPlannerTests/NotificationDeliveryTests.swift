import Testing

/// How the system's notification settings read for the evening reminder's
/// status line: shown somewhere, and held for Scheduled Summary.
@Suite("Notification delivery")
struct NotificationDeliveryTests {
    typealias Setting = NotificationDelivery.Setting

    func delivery(
        alert: Setting = .enabled, lockScreen: Setting = .disabled, notificationCenter: Setting = .disabled,
        style: NotificationDelivery.Style = .none, scheduledDelivery: Setting = .disabled
    ) -> NotificationDelivery {
        NotificationDelivery(
            alert: alert, lockScreen: lockScreen, notificationCenter: notificationCenter, style: style,
            scheduledDelivery: scheduledDelivery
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

    @Test func alertsTurnedOffHideItWhateverThePlaces() {
        let hidden = delivery(
            alert: .disabled, lockScreen: .enabled, notificationCenter: .enabled, style: .banner
        )
        #expect(!hidden.isVisible)
    }

    @Test func alertsNotSupportedStillCountThePlaces() {
        #expect(delivery(alert: .notSupported, notificationCenter: .enabled).isVisible)
    }

    @Test func placesThePlatformLacksDontMakeItVisible() {
        #expect(!delivery(lockScreen: .notSupported, notificationCenter: .notSupported).isVisible)
    }

    // MARK: Summarised

    @Test func scheduledDeliveryOnIsSummarised() {
        #expect(delivery(style: .banner, scheduledDelivery: .enabled).isSummarized)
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
