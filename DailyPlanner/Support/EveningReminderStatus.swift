import Foundation

/// What Settings shows for the daily reminder, as a pure function of the
/// permission and scheduling state: the toggle, the status line under it and
/// the button. Pure so the hostless tests pin every row of the table.
///
/// When several states apply, the first wins: checking, then asking, then a
/// failed turn-on, then denied, then a failed schedule, then allowed.
nonisolated struct EveningReminderStatus: Equatable, Sendable {
    enum Platform: Equatable, Sendable { case iOS, macOS }

    /// What the toggle shows.
    let toggleIsOn: Bool
    let toggleIsEnabled: Bool
    /// VoiceOver's hint while the toggle is disabled.
    let hint: String?
    /// The line under the toggle.
    let line: String?
    let lineIsError: Bool
    /// "Open System Settings".
    let showsSettingsButton: Bool

    /// - Parameters:
    ///   - isOn: the stored choice.
    ///   - weekdays: the stored days. With none chosen the toggle keeps the
    ///     stored choice and nothing is scheduled, which the line says.
    init(
        access: NotificationAccess, isOn: Bool, weekdays: EveningReminderWeekdays,
        request: EveningReminderMachine.RequestState, schedule: EveningReminderMachine.ScheduleState,
        platform: Platform
    ) {
        switch (access, request, schedule) {
        case (.checking, _, _):
            // The stored choice, until the settings are read.
            self.init(on: isOn, enabled: false, hint: "Checking notification settings")

        case (_, .requesting, _):
            switch platform {
            case .iOS:
                // The system alert is modal, so there's nothing to say.
                self.init(on: true, enabled: false, hint: "Waiting for your answer to the notification prompt")
            case .macOS:
                // The prompt is a banner: it can be missed, and turning the
                // toggle off abandons the ask.
                self.init(
                    on: true, enabled: true,
                    line: "Allow notifications in the alert at the top right of the screen. Don't see it? Look in Notification Center."
                )
            }

        case (_, .turnOnFailed(.notAllowedForBuild), _):
            self.init(
                on: false, enabled: true,
                line: "Couldn't turn on the reminder: macOS doesn't allow notifications for this build.", isError: true
            )

        case (_, .turnOnFailed(.other(let domain, let code)), _):
            self.init(
                on: false, enabled: true,
                line: "Couldn't turn on the reminder (error \(domain) \(code)). Try again, or check notification settings.",
                isError: true, button: true
            )

        case (.denied, _, _):
            // The choice survives a denial, visibly, and can be turned off.
            self.init(
                on: isOn, enabled: true,
                line: isOn
                    ? "Blocked by notification settings. Turn them on to get the reminder."
                    : "Notifications are off for Daily Planner.",
                button: true
            )

        case (.granted, _, .scheduleFailed):
            self.init(
                on: true, enabled: true,
                line: "Couldn't set the reminder on one or more days, so it may not come on those. Turn it off and on to try again; Daily Planner also tries next time it opens.",
                isError: true
            )

        case (.granted, _, .ok):
            self.init(on: isOn, enabled: true, line: isOn ? Self.scheduledLine(weekdays) : nil)

        case (.notDetermined, _, _):
            // Before permission was asked, off whatever was stored: turning
            // it on asks.
            self.init(on: false, enabled: true)
        }
    }

    private static func scheduledLine(_ weekdays: EveningReminderWeekdays) -> String {
        if weekdays.isEveryDay { return "Scheduled daily." }
        if weekdays.isEmpty { return "No days chosen, so none is scheduled." }
        return "Scheduled on the days chosen below."
    }

    private init(
        on: Bool, enabled: Bool, hint: String? = nil, line: String? = nil, isError: Bool = false, button: Bool = false
    ) {
        toggleIsOn = on
        toggleIsEnabled = enabled
        self.hint = hint
        self.line = line
        lineIsError = isError
        showsSettingsButton = button
    }
}
