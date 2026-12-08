import Testing
import UserNotifications

/// The notification requests the evening reminder hands the system: Time
/// Sensitive, so Scheduled Summary and a Focus that allows it don't hold them
/// back, and read back as pending in a form the reconcile keeps.
@Suite("Evening reminder notification")
struct EveningReminderNotificationTests {
    let monday = EveningReminderRequest(weekday: 2, hour: 18, minute: 30)

    @Test func theWeekdayRequestIsTimeSensitiveAndRepeatsOnItsDay() throws {
        let request = monday.notificationRequest
        #expect(request.identifier == EveningReminderRequest.identifier(weekday: 2))
        #expect(request.content.interruptionLevel == .timeSensitive)
        #expect(request.content.title == EveningReminderRequest.title)
        #expect(request.content.body == EveningReminderRequest.body)
        #expect(request.content.categoryIdentifier == EveningReminderRequest.category)
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.repeats)
        #expect(trigger.dateComponents.weekday == 2)
        #expect(trigger.dateComponents.hour == 18)
        #expect(trigger.dateComponents.minute == 30)
    }

    @Test func theSnoozeIsTimeSensitiveAndFiresOnceInThirtyMinutes() throws {
        let request = EveningReminderRequest.oneOffRequest(
            identifier: EveningReminderRequest.snoozeIdentifier, seconds: EveningReminderRequest.snoozeSeconds
        )
        #expect(request.identifier == EveningReminderRequest.snoozeIdentifier)
        #expect(request.content.interruptionLevel == .timeSensitive)
        #expect(request.content.categoryIdentifier == EveningReminderRequest.category)
        let trigger = try #require(request.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(!trigger.repeats)
        #expect(trigger.timeInterval == 1800)
    }

    /// `content()` and `matches` spell out the same fields: a request just
    /// built reads back as already wanted, so a reconcile keeps it.
    @Test func aBuiltRequestReadsBackAsAlreadyWanted() {
        let pending = PendingEveningReminder(monday.notificationRequest)
        #expect(pending.isTimeSensitive)
        #expect(pending.matches(monday))
    }

    /// The upgrade: a request built as before Time Sensitive delivery (same
    /// content, the default level) is replaced, not kept.
    @Test func aRequestFromBeforeTimeSensitiveIsReplaced() {
        let content = UNMutableNotificationContent()
        content.title = EveningReminderRequest.title
        content.body = EveningReminderRequest.body
        content.sound = .default
        content.categoryIdentifier = EveningReminderRequest.category
        let trigger = UNCalendarNotificationTrigger(dateMatching: monday.dateComponents, repeats: true)
        let old = UNNotificationRequest(identifier: monday.identifier, content: content, trigger: trigger)

        let pending = PendingEveningReminder(old)
        #expect(!pending.isTimeSensitive)
        #expect(!pending.matches(monday))
        let plan = EveningReminderPlan(wanted: [monday], pending: [pending], keepsSnooze: true)
        #expect(plan.add == [monday])
        #expect(plan.kept.isEmpty)
    }
}
