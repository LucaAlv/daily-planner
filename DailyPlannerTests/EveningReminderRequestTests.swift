import Foundation
import Testing

@Suite("Evening reminder request")
struct EveningReminderRequestTests {
    let twentyOneThirty = EveningTime(minuteOfDay: 21 * 60 + 30)

    @Test(arguments: [NotificationAccess.checking, .notDetermined, .granted, .denied])
    func noRequestWhenTheReminderIsOff(access: NotificationAccess) {
        #expect(EveningReminderRequest.wanted(isOn: false, access: access, evening: twentyOneThirty) == nil)
    }

    /// Unknown, not asked and denied: nothing can be scheduled, even when the
    /// choice is On (it comes back when notifications do).
    @Test(arguments: [NotificationAccess.checking, .notDetermined, .denied])
    func noRequestWithoutPermissionEvenWhenOn(access: NotificationAccess) {
        #expect(EveningReminderRequest.wanted(isOn: true, access: access, evening: twentyOneThirty) == nil)
    }

    @Test func theDailyAndTestIdentifiersDifferAndShareTheCategory() {
        #expect(EveningReminderRequest.dailyIdentifier != EveningReminderRequest.testIdentifier)
        #expect(EveningReminderRequest.category == "evening-reminder")
    }

    @Test func whenOnAndAllowedItFiresAtTheEveningStart() {
        let request = EveningReminderRequest.wanted(isOn: true, access: .granted, evening: twentyOneThirty)
        #expect(request == EveningReminderRequest(hour: 21, minute: 30))
        #expect(EveningReminderRequest.title == "Evening Session")
        #expect(EveningReminderRequest.body == "Time to look back on the day and plan ahead.")
    }

    /// An hour and a minute only (no day, no time zone), so the trigger
    /// repeats daily on the wall clock.
    @Test func theTriggerComponentsHoldOnlyAnHourAndAMinute() throws {
        let request = try #require(EveningReminderRequest.wanted(isOn: true, access: .granted, evening: twentyOneThirty))
        let components = request.dateComponents
        #expect(components.hour == 21)
        #expect(components.minute == 30)
        #expect(components.day == nil)
        #expect(components.month == nil)
        #expect(components.year == nil)
        #expect(components.weekday == nil)
        #expect(components.timeZone == nil)
        #expect(components.calendar == nil)
    }

    @Test func theStoredChoiceHasItsOwnKey() {
        #expect(EveningReminderRequest.isOnKey == "eveningReminderOn")
    }
}
