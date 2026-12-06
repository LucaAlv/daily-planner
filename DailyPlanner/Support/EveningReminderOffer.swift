import Foundation

/// Plan's one-time offer of the evening reminder, on the ended intro ("Tomorrow
/// is planned."): who is offered it, and what its place says after Turn On.
/// Pure so the hostless tests pin both; TipKit decides whether the offer has
/// already shown on this device.
nonisolated enum EveningReminderOffer {
    /// Whether the ended intro may show the offer now. The ended intro, its
    /// only caller, is the trigger.
    static func isDue(
        access: NotificationAccess, hasChosen: Bool, weekdays: EveningReminderWeekdays,
        request: EveningReminderMachine.RequestState
    ) -> Bool {
        guard !hasChosen, request == .idle, !weekdays.isEmpty else { return false }
        switch access {
        case .notDetermined, .granted: return true
        case .denied, .checking: return false
        }
    }

    /// What the offer's place says after Turn On, live from the reminder's state.
    struct Outcome: Equatable, Sendable {
        let line: String?
        let isError: Bool
    }

    static func outcome(
        access: NotificationAccess, isOn: Bool, weekdays: EveningReminderWeekdays,
        request: EveningReminderMachine.RequestState, schedule: EveningReminderMachine.ScheduleState,
        evening: EveningTime, platform: EveningReminderStatus.Platform, locale: Locale = .current
    ) -> Outcome {
        // Settings' reading of the same state; its lines are reused where they
        // also make sense on Plan, which has no toggle to retry with. Delivery
        // stays normal: the tip speaks right after Turn On, and the rows it
        // reuses are ones delivery doesn't change.
        let status = EveningReminderStatus(
            access: access, isOn: isOn, weekdays: weekdays, request: request, schedule: schedule,
            delivery: .normal, platform: platform
        )
        let settings = Outcome(line: status.line, isError: status.lineIsError)
        // The order is Settings': asking, a failed turn-on, denied, a failed
        // schedule, allowed.
        switch (access, request, schedule) {
        case (_, .requesting, _), (_, .turnOnFailed(.notAllowedForBuild), _):
            return settings
        case (_, .turnOnFailed(.other(let domain, let code)), _):
            return Outcome(
                line: "Couldn't turn on the reminder (error \(domain) \(code)). You can try again in Settings.",
                isError: true
            )
        case (.denied, _, _):
            return Outcome(
                line: "No reminder, then. To get it later, allow notifications for Daily Planner in System Settings.",
                isError: false
            )
        case (_, _, .scheduleFailed):
            return Outcome(line: "Couldn't set the reminder on one or more days. You can try again in Settings.", isError: true)
        case (_, .idle, .ok):
            // Off again (turned off in Settings meanwhile) or no days: Settings'
            // reading, which claims nothing is scheduled.
            guard isOn, !weekdays.isEmpty else { return settings }
            let time = TimelineHours.label(forMinute: evening.minuteOfDay, locale: locale)
            let line = weekdays.isEveryDay
                ? "The evening reminder is on, at \(time). Change it in Settings."
                : "The evening reminder is on, at \(time), on the days chosen in Settings."
            return Outcome(line: line, isError: false)
        }
    }
}
