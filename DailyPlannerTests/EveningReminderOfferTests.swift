import Foundation
import Testing

/// Plan's one-time offer of the evening reminder: who is offered it, and what
/// its place says after Turn On.
@Suite("Evening reminder offer")
struct EveningReminderOfferTests {
    typealias Machine = EveningReminderMachine

    // MARK: Who is offered

    @Test(arguments: [NotificationAccess.notDetermined, .granted])
    func someoneWhoNeverChoseIsOffered(access: NotificationAccess) {
        #expect(EveningReminderOffer.isDue(access: access, hasChosen: false, weekdays: .all, request: .idle))
    }

    /// Turning the reminder on or off in Settings stores the choice; a
    /// deliberate Off is never second-guessed.
    @Test(arguments: [NotificationAccess.notDetermined, .granted])
    func someoneWhoChoseIsNotOffered(access: NotificationAccess) {
        #expect(!EveningReminderOffer.isDue(access: access, hasChosen: true, weekdays: .all, request: .idle))
    }

    /// Denied: Turn On could only store a Blocked choice. Checking: the
    /// settings aren't read yet, and Turn On would do nothing.
    @Test(arguments: [NotificationAccess.denied, .checking])
    func notOfferedUntilNotificationsCanBeAllowed(access: NotificationAccess) {
        #expect(!EveningReminderOffer.isDue(access: access, hasChosen: false, weekdays: .all, request: .idle))
    }

    /// A request already up (from Settings, say) or one that just failed is
    /// Settings' business, not an offer's.
    @Test(arguments: [
        Machine.RequestState.requesting, .turnOnFailed(.notAllowedForBuild),
        .turnOnFailed(.other(domain: "UNErrorDomain", code: 1)),
    ])
    func notOfferedWhileARequestIsUpOrFailed(request: Machine.RequestState) {
        #expect(!EveningReminderOffer.isDue(access: .notDetermined, hasChosen: false, weekdays: .all, request: request))
    }

    /// Turn On would schedule nothing.
    @Test func notOfferedWithNoDaysChosen() {
        #expect(!EveningReminderOffer.isDue(access: .notDetermined, hasChosen: false, weekdays: .none, request: .idle))
    }

    @Test func offeredWithSomeDaysChosen() {
        #expect(EveningReminderOffer.isDue(access: .notDetermined, hasChosen: false, weekdays: EveningReminderWeekdays([2, 4]), request: .idle))
    }

    // MARK: After Turn On

    private static let de = Locale(identifier: "de_DE")

    func outcome(
        _ access: NotificationAccess, isOn: Bool, weekdays: EveningReminderWeekdays = .all,
        request: Machine.RequestState = .idle, schedule: Machine.ScheduleState = .ok,
        evening: EveningTime = .default, platform: EveningReminderStatus.Platform = .iOS
    ) -> EveningReminderOffer.Outcome {
        EveningReminderOffer.outcome(
            access: access, isOn: isOn, weekdays: weekdays, request: request, schedule: schedule,
            evening: evening, platform: platform, locale: Self.de
        )
    }

    @Test func scheduledEveryDayNamesTheTime() {
        #expect(outcome(.granted, isOn: true) == .init(
            line: "The evening reminder is on, at 18:00. Change it in Settings.", isError: false
        ))
        #expect(outcome(.granted, isOn: true, evening: EveningTime(minuteOfDay: 19 * 60 + 30)) == .init(
            line: "The evening reminder is on, at 19:30. Change it in Settings.", isError: false
        ))
    }

    @Test func scheduledOnSomeDaysSaysSo() {
        #expect(outcome(.granted, isOn: true, weekdays: EveningReminderWeekdays([2, 4, 6])) == .init(
            line: "The evening reminder is on, at 18:00, on the days chosen in Settings.", isError: false
        ))
    }

    /// Days cleared in Settings meanwhile: Settings' own words.
    @Test func noDaysChosenSaysNoneIsScheduled() {
        #expect(outcome(.granted, isOn: true, weekdays: .none) == .init(
            line: "No days chosen, so none is scheduled.", isError: false
        ))
    }

    /// Turned off again in Settings while Plan is up (on the Mac, during the
    /// prompt too): nothing claims it's on.
    @Test(arguments: [NotificationAccess.granted, .notDetermined])
    func turnedOffMeanwhileSaysNothing(access: NotificationAccess) {
        #expect(outcome(access, isOn: false) == .init(line: nil, isError: false))
    }

    /// iOS's alert is modal, so there's nothing to say.
    @Test func askingOniOSSaysNothing() {
        #expect(outcome(.notDetermined, isOn: false, request: .requesting, platform: .iOS) == .init(line: nil, isError: false))
    }

    /// The Mac's prompt is a banner that can be missed: Settings' words.
    @Test func askingOnTheMacPointsToTheBanner() {
        #expect(outcome(.notDetermined, isOn: false, request: .requesting, platform: .macOS) == .init(
            line: "Allow notifications in the alert at the top right of the screen. Don't see it? Look in Notification Center.",
            isError: false
        ))
    }

    /// Don't Allow stores nothing; the system won't ask again, so the way
    /// back is System Settings, not the app's toggle.
    @Test(arguments: [EveningReminderStatus.Platform.iOS, .macOS])
    func dontAllowSaysNoReminder(platform: EveningReminderStatus.Platform) {
        #expect(outcome(.denied, isOn: false, platform: platform) == .init(
            line: "No reminder, then. To get it later, allow notifications for Daily Planner in System Settings.",
            isError: false
        ))
    }

    // MARK: Failures

    /// The reminder is on, but a day's request couldn't be added. Plan has no
    /// toggle to retry with, so it points to Settings.
    @Test func schedulingFailedPointsToSettings() {
        let failed = outcome(.granted, isOn: true, schedule: .scheduleFailed(domain: "UNErrorDomain", code: 1))
        #expect(failed == .init(
            line: "Couldn't set the reminder on one or more days. You can try again in Settings.", isError: true
        ))
    }

    @Test func requestErrorPointsToSettings() {
        let failed = outcome(.notDetermined, isOn: false, request: .turnOnFailed(.other(domain: "UNErrorDomain", code: 1)))
        #expect(failed == .init(
            line: "Couldn't turn on the reminder (error UNErrorDomain 1). You can try again in Settings.", isError: true
        ))
    }

    /// An unsigned Mac build: retrying won't help, so Settings' words.
    @Test func notAllowedForThisBuildSaysSo() {
        let failed = outcome(.denied, isOn: false, request: .turnOnFailed(.notAllowedForBuild), platform: .macOS)
        #expect(failed == .init(
            line: "Couldn't turn on the reminder: macOS doesn't allow notifications for this build.", isError: true
        ))
    }
}
