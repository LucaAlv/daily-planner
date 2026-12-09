import Testing

/// D6's table, row by row, for both stored values.
@Suite("Evening reminder status")
struct EveningReminderStatusTests {
    typealias Machine = EveningReminderMachine

    func status(
        _ access: NotificationAccess, isOn: Bool, request: Machine.RequestState = .idle,
        schedule: Machine.ScheduleState = .ok, weekdays: EveningReminderWeekdays = .all,
        delivery: NotificationDelivery = .normal, platform: EveningReminderStatus.Platform = .iOS
    ) -> EveningReminderStatus {
        EveningReminderStatus(
            access: access, isOn: isOn, weekdays: weekdays, request: request, schedule: schedule,
            delivery: delivery, platform: platform
        )
    }

    // MARK: Checking

    @Test(arguments: [true, false])
    func checkingShowsTheStoredChoiceDisabled(isOn: Bool) {
        let status = status(.checking, isOn: isOn)
        #expect(status.toggleIsOn == isOn)
        #expect(!status.toggleIsEnabled)
        #expect(status.hint == "Checking notification settings")
        #expect(status.line == nil)
        #expect(!status.showsSettingsButton)
    }

    // MARK: Not asked

    @Test(arguments: [true, false])
    func notAskedIsOffAndEnabled(isOn: Bool) {
        let status = status(.notDetermined, isOn: isOn)
        #expect(!status.toggleIsOn)
        #expect(status.toggleIsEnabled)
        #expect(status.line == nil)
        #expect(!status.showsSettingsButton)
    }

    // MARK: Asking

    @Test func askingOniOSIsOnAndDisabledWithNoLine() {
        let status = status(.notDetermined, isOn: false, request: .requesting, platform: .iOS)
        #expect(status.toggleIsOn)
        #expect(!status.toggleIsEnabled)
        #expect(status.hint == "Waiting for your answer to the notification prompt")
        #expect(status.line == nil)
    }

    @Test func askingOnTheMacIsOnAndEnabledWithTheBannerLine() {
        let status = status(.notDetermined, isOn: false, request: .requesting, platform: .macOS)
        #expect(status.toggleIsOn)
        #expect(status.toggleIsEnabled)
        #expect(status.line == "Allow notifications in the alert at the top right of the screen. Don't see it? Look in Notification Center.")
        #expect(!status.lineIsError)
        #expect(!status.showsSettingsButton)
    }

    // MARK: Allowed

    @Test func allowedAndOnIsScheduledDaily() {
        let status = status(.granted, isOn: true)
        #expect(status.toggleIsOn)
        #expect(status.toggleIsEnabled)
        #expect(status.line == "Scheduled daily.")
        #expect(!status.lineIsError)
        #expect(!status.showsSettingsButton)
    }

    @Test func allowedAndOnForSomeDaysSaysSo() {
        let status = EveningReminderStatus(
            access: .granted, isOn: true, weekdays: EveningReminderWeekdays(2...6), request: .idle, schedule: .ok,
            delivery: .normal, platform: .iOS
        )
        #expect(status.toggleIsOn)
        #expect(status.line == "Scheduled on the days chosen below.")
        #expect(!status.lineIsError)
    }

    /// Every day off keeps the toggle On (the stored choice) and says that
    /// nothing is scheduled.
    @Test func allowedAndOnWithNoDaysSchedulesNothing() {
        let status = EveningReminderStatus(
            access: .granted, isOn: true, weekdays: .none, request: .idle, schedule: .ok, delivery: .normal,
            platform: .iOS
        )
        #expect(status.toggleIsOn)
        #expect(status.toggleIsEnabled)
        #expect(status.line == "No days chosen, so none is scheduled.")
        #expect(!status.lineIsError)
    }

    @Test func allowedAndOffShowsNoLine() {
        let status = status(.granted, isOn: false)
        #expect(!status.toggleIsOn)
        #expect(status.toggleIsEnabled)
        #expect(status.line == nil)
    }

    // MARK: Allowed, but hidden or late

    nonisolated static let hidden = NotificationDelivery(isVisible: false, isSummarized: false)
    nonisolated static let summarised = NotificationDelivery(isVisible: true, isSummarized: true)
    static let iOSHiddenLine = "Won't show: Lock Screen, Notification Center and Banners are all off for Daily Planner."
    static let macHiddenLine = "Won't show: Daily Planner's alert style is None, and its lock screen and Notification Center switches are off."
    static let summarisedLine = "May come late: Scheduled Summary holds it until your next summary."

    @Test func hiddenOniOSNamesTheThreeAlertsWithTheButton() {
        let status = status(.granted, isOn: true, delivery: Self.hidden, platform: .iOS)
        #expect(status.toggleIsOn)
        #expect(status.toggleIsEnabled)
        #expect(status.line == Self.iOSHiddenLine)
        #expect(!status.lineIsError)
        #expect(status.showsSettingsButton)
    }

    @Test func hiddenOnTheMacNamesTheAlertStyleAndCheckboxes() {
        let status = status(.granted, isOn: true, delivery: Self.hidden, platform: .macOS)
        #expect(status.line == Self.macHiddenLine)
        #expect(!status.lineIsError)
        #expect(status.showsSettingsButton)
    }

    @Test func hiddenOnSomeDaysSaysItWontShow() {
        let status = status(.granted, isOn: true, weekdays: EveningReminderWeekdays(2...6), delivery: Self.hidden)
        #expect(status.line == Self.iOSHiddenLine)
    }

    @Test(arguments: [EveningReminderStatus.Platform.iOS, .macOS])
    func summarisedSaysItMayComeLate(platform: EveningReminderStatus.Platform) {
        let status = status(.granted, isOn: true, delivery: Self.summarised, platform: platform)
        #expect(status.toggleIsOn)
        #expect(status.line == Self.summarisedLine)
        #expect(!status.lineIsError)
        #expect(status.showsSettingsButton)
    }

    /// From the raw settings to the line: Scheduled Summary on, but Time
    /// Sensitive allowed, so the summary doesn't hold the reminder.
    @Test func scheduledSummaryWithTimeSensitiveAllowedSaysNothingLate() {
        let delivery = NotificationDelivery(
            alert: .enabled, lockScreen: .enabled, notificationCenter: .enabled, style: .banner,
            scheduledDelivery: .enabled, timeSensitive: .enabled
        )
        let status = status(.granted, isOn: true, delivery: delivery)
        #expect(status.line != Self.summarisedLine)
    }

    /// Scheduled Summary on and the app's Time Sensitive switch off: it may
    /// still come late.
    @Test func scheduledSummaryWithTimeSensitiveOffSaysItMayComeLate() {
        let delivery = NotificationDelivery(
            alert: .enabled, lockScreen: .enabled, notificationCenter: .enabled, style: .banner,
            scheduledDelivery: .enabled, timeSensitive: .disabled
        )
        let status = status(.granted, isOn: true, delivery: delivery)
        #expect(status.line == Self.summarisedLine)
    }

    @Test func hiddenBeatsSummarised() {
        let both = NotificationDelivery(isVisible: false, isSummarized: true)
        #expect(status(.granted, isOn: true, delivery: both).line == Self.iOSHiddenLine)
    }

    @Test(arguments: [hidden, summarised])
    func offSaysNothingWhateverTheDelivery(delivery: NotificationDelivery) {
        let status = status(.granted, isOn: false, delivery: delivery)
        #expect(status.line == nil)
        #expect(!status.showsSettingsButton)
    }

    @Test(arguments: [hidden, summarised])
    func noDaysBeatsTheDelivery(delivery: NotificationDelivery) {
        let status = status(.granted, isOn: true, weekdays: .none, delivery: delivery)
        #expect(status.line == "No days chosen, so none is scheduled.")
        #expect(!status.showsSettingsButton)
    }

    // MARK: Denied

    @Test func deniedAndOnKeepsTheChoiceWithTheBlockedLineAndButton() {
        let status = status(.denied, isOn: true)
        #expect(status.toggleIsOn)
        #expect(status.toggleIsEnabled)
        #expect(status.line == "Blocked by notification settings. Turn them on to get the reminder.")
        #expect(status.showsSettingsButton)
    }

    @Test func deniedAndOffSaysNotificationsAreOff() {
        let status = status(.denied, isOn: false)
        #expect(!status.toggleIsOn)
        #expect(status.toggleIsEnabled)
        #expect(status.line == "Notifications are off for Daily Planner.")
        #expect(status.showsSettingsButton)
    }

    // MARK: Turning on failed

    @Test func notAllowedForThisBuildIsOffWithItsLineAndNoButton() {
        let status = status(.denied, isOn: true, request: .turnOnFailed(.notAllowedForBuild), platform: .macOS)
        #expect(!status.toggleIsOn)
        #expect(status.line == "Couldn't turn on the reminder: macOS doesn't allow notifications for this build.")
        #expect(status.lineIsError)
        #expect(!status.showsSettingsButton)
    }

    @Test func anotherTurnOnErrorIsOffWithItsLineAndTheButton() {
        let status = status(.notDetermined, isOn: false, request: .turnOnFailed(.other(domain: "UNErrorDomain", code: 3)))
        #expect(!status.toggleIsOn)
        #expect(status.toggleIsEnabled)
        #expect(status.line == "Couldn't turn on the reminder (error UNErrorDomain 3). Try again, or check notification settings.")
        #expect(status.lineIsError)
        #expect(status.showsSettingsButton)
    }

    // MARK: Scheduling failed

    @Test func schedulingFailedIsOnWithItsLine() {
        let status = status(.granted, isOn: true, schedule: .scheduleFailed(domain: "UNErrorDomain", code: 1))
        #expect(status.toggleIsOn)
        #expect(status.toggleIsEnabled)
        #expect(status.line == "Couldn't set the reminder on one or more days, so it may not come on those. Turn it off and on to try again; Daily Planner also tries next time it opens.")
        #expect(status.lineIsError)
        #expect(!status.showsSettingsButton)
    }

    // MARK: Precedence

    @Test func checkingBeatsEverything() {
        let status = status(
            .checking, isOn: true, request: .turnOnFailed(.notAllowedForBuild),
            schedule: .scheduleFailed(domain: "d", code: 1)
        )
        #expect(!status.toggleIsEnabled)
        #expect(status.line == nil)
    }

    @Test func askingBeatsAFailedScheduleAndDenied() {
        let status = status(
            .denied, isOn: true, request: .requesting, schedule: .scheduleFailed(domain: "d", code: 1),
            platform: .macOS
        )
        #expect(status.line?.hasPrefix("Allow notifications") == true)
    }

    @Test func aFailedTurnOnBeatsDenied() {
        let status = status(.denied, isOn: true, request: .turnOnFailed(.other(domain: "d", code: 1)))
        #expect(status.line?.hasPrefix("Couldn't turn on") == true)
    }

    @Test func deniedBeatsAFailedSchedule() {
        let status = status(.denied, isOn: true, schedule: .scheduleFailed(domain: "d", code: 1))
        #expect(status.line?.hasPrefix("Blocked") == true)
    }

    @Test func aFailedScheduleBeatsHidden() {
        let status = status(.granted, isOn: true, schedule: .scheduleFailed(domain: "d", code: 1), delivery: Self.hidden)
        #expect(status.line?.hasPrefix("Couldn't set the reminder") == true)
        #expect(status.lineIsError)
    }

    @Test func deniedBeatsHidden() {
        let status = status(.denied, isOn: true, delivery: Self.hidden)
        #expect(status.line?.hasPrefix("Blocked") == true)
    }

    @Test func checkingBeatsHidden() {
        let status = status(.checking, isOn: true, delivery: Self.hidden)
        #expect(status.line == nil)
    }

    @Test func aFailedScheduleBeatsScheduledDaily() {
        let status = status(.granted, isOn: true, schedule: .scheduleFailed(domain: "d", code: 1))
        #expect(status.line != "Scheduled daily.")
        #expect(status.lineIsError)
    }
}
