import Foundation
import Testing

@Suite("Evening reminder request")
struct EveningReminderRequestTests {
    let twentyOneThirty = EveningTime(minuteOfDay: 21 * 60 + 30)
    /// Monday to Friday.
    let workdays = EveningReminderWeekdays(2...6)

    @Test(arguments: [NotificationAccess.checking, .notDetermined, .granted, .denied])
    func noRequestWhenTheReminderIsOff(access: NotificationAccess) {
        #expect(EveningReminderRequest.wanted(isOn: false, access: access, evening: twentyOneThirty, weekdays: .all).isEmpty)
    }

    /// Unknown, not asked and denied: nothing can be scheduled, even when the
    /// choice is On (it comes back when notifications do).
    @Test(arguments: [NotificationAccess.checking, .notDetermined, .denied])
    func noRequestWithoutPermissionEvenWhenOn(access: NotificationAccess) {
        #expect(EveningReminderRequest.wanted(isOn: true, access: access, evening: twentyOneThirty, weekdays: .all).isEmpty)
    }

    @Test func noDaysChosenWantsNothing() {
        #expect(EveningReminderRequest.wanted(isOn: true, access: .granted, evening: twentyOneThirty, weekdays: .none).isEmpty)
    }

    @Test func everyDayIsSevenRequestsSundayFirstAtTheEveningStart() {
        let requests = EveningReminderRequest.wanted(isOn: true, access: .granted, evening: twentyOneThirty, weekdays: .all)
        #expect(requests == (1...7).map { EveningReminderRequest(weekday: $0, hour: 21, minute: 30) })
        #expect(EveningReminderRequest.title == "Evening Session")
        #expect(EveningReminderRequest.body == "Time to look back on the day and plan ahead.")
    }

    @Test func onlyTheChosenDays() {
        let requests = EveningReminderRequest.wanted(isOn: true, access: .granted, evening: twentyOneThirty, weekdays: workdays)
        #expect(requests.map(\.weekday) == [2, 3, 4, 5, 6])
        #expect(requests.map(\.identifier) == (2...6).map { "evening-reminder-weekday-\($0)" })
    }

    /// A weekday, an hour and a minute only (no date, no time zone), so the
    /// trigger repeats weekly on the wall clock.
    @Test func theTriggerComponentsHoldOnlyAWeekdayAnHourAndAMinute() {
        let components = EveningReminderRequest(weekday: 4, hour: 21, minute: 30).dateComponents
        #expect(components.weekday == 4)
        #expect(components.hour == 21)
        #expect(components.minute == 30)
        #expect(components.day == nil)
        #expect(components.month == nil)
        #expect(components.year == nil)
        #expect(components.timeZone == nil)
        #expect(components.calendar == nil)
    }

    @Test func identifiersAreDistinctAndShareTheCategory() {
        let identifiers = EveningReminderRequest.allIdentifiers
        #expect(Set(identifiers).count == 9)
        #expect(EveningReminderRequest.legacyDailyIdentifier == "evening-reminder")
        #expect(EveningReminderRequest.scheduledIdentifiers.contains(EveningReminderRequest.legacyDailyIdentifier))
        #expect(!EveningReminderRequest.scheduledIdentifiers.contains(EveningReminderRequest.testIdentifier))
        #expect(EveningReminderRequest.category == "evening-reminder")
    }

    @Test func theStoredChoiceHasItsOwnKey() {
        #expect(EveningReminderRequest.isOnKey == "eveningReminderOn")
        #expect(EveningReminderWeekdays.key == "eveningReminderWeekdays")
    }
}

@Suite("Evening reminder weekdays")
struct EveningReminderWeekdaysTests {
    func defaults() -> UserDefaults {
        let name = "EveningReminderWeekdaysTests.\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    /// The upgrade from before the choice: nothing stored, so the reminder
    /// keeps firing every day.
    @Test func nothingStoredIsEveryDay() {
        #expect(EveningReminderWeekdays.stored(in: defaults()) == .all)
    }

    @Test func aStoredChoiceReadsBack() {
        let defaults = defaults()
        defaults.set(EveningReminderWeekdays([1, 7]).rawValue, forKey: EveningReminderWeekdays.key)
        #expect(EveningReminderWeekdays.stored(in: defaults).weekdays == [1, 7])
    }

    /// Turning every day off is a choice of its own, not "unset".
    @Test func storedNoneStaysNone() {
        let defaults = defaults()
        defaults.set(0, forKey: EveningReminderWeekdays.key)
        #expect(EveningReminderWeekdays.stored(in: defaults) == .none)
    }

    @Test func bitsOutsideTheWeekAreIgnored() {
        #expect(EveningReminderWeekdays(rawValue: -1) == .all)
        #expect(EveningReminderWeekdays(rawValue: 1 << 7) == .none)
        #expect(EveningReminderWeekdays([0, 8, 3]).weekdays == [3])
    }

    @Test func togglingADay() {
        let noMonday = EveningReminderWeekdays.all.with(2, on: false)
        #expect(!noMonday.contains(2))
        #expect(noMonday.weekdays == [1, 3, 4, 5, 6, 7])
        #expect(noMonday.with(2, on: true) == .all)
        #expect(EveningReminderWeekdays.none.with(9, on: true) == .none)
        #expect(EveningReminderWeekdays.all.isEveryDay)
        #expect(EveningReminderWeekdays.none.isEmpty)
    }

    @Test func orderFollowsTheFirstWeekday() {
        #expect(EveningReminderWeekdays.ordered(firstWeekday: 1) == [1, 2, 3, 4, 5, 6, 7])
        #expect(EveningReminderWeekdays.ordered(firstWeekday: 2) == [2, 3, 4, 5, 6, 7, 1])
        #expect(EveningReminderWeekdays.ordered(firstWeekday: 7) == [7, 1, 2, 3, 4, 5, 6])
        #expect(EveningReminderWeekdays.ordered(firstWeekday: 0) == [1, 2, 3, 4, 5, 6, 7])
    }

    @Test func theLocalesFirstWeekdayOrdersThePicker() {
        var monday = Calendar(identifier: .gregorian)
        monday.locale = Locale(identifier: "de_DE")
        var sunday = Calendar(identifier: .gregorian)
        sunday.locale = Locale(identifier: "en_US")
        #expect(EveningReminderWeekdays.ordered(firstWeekday: monday.firstWeekday).first == 2)
        #expect(EveningReminderWeekdays.ordered(firstWeekday: sunday.firstWeekday).first == 1)
    }
}

@Suite("Evening reminder plan")
struct EveningReminderPlanTests {
    func request(_ weekday: Int, hour: Int = 18, minute: Int = 0) -> EveningReminderRequest {
        EveningReminderRequest(weekday: weekday, hour: hour, minute: minute)
    }

    func pending(_ request: EveningReminderRequest) -> PendingEveningReminder {
        PendingEveningReminder(
            identifier: request.identifier, repeats: true, weekday: request.weekday, hour: request.hour,
            minute: request.minute, title: EveningReminderRequest.title, body: EveningReminderRequest.body,
            category: EveningReminderRequest.category
        )
    }

    /// The single daily request of the build before weekdays.
    func legacy(hour: Int = 18) -> PendingEveningReminder {
        PendingEveningReminder(
            identifier: EveningReminderRequest.legacyDailyIdentifier, repeats: true, weekday: nil, hour: hour,
            minute: 0, title: EveningReminderRequest.title, body: EveningReminderRequest.body,
            category: EveningReminderRequest.category
        )
    }

    var test: PendingEveningReminder {
        PendingEveningReminder(
            identifier: EveningReminderRequest.testIdentifier, repeats: false, weekday: nil, hour: nil, minute: nil,
            title: EveningReminderRequest.title, body: EveningReminderRequest.body,
            category: EveningReminderRequest.category
        )
    }

    @Test func nothingPendingAddsEveryWantedDay() {
        let wanted = (1...7).map { request($0) }
        let plan = EveningReminderPlan(wanted: wanted, pending: [])
        #expect(plan.add == wanted)
        #expect(plan.remove.isEmpty)
        #expect(plan.kept.isEmpty)
    }

    @Test func identicalPendingRequestsAreKept() {
        let wanted = (2...6).map { request($0) }
        let plan = EveningReminderPlan(wanted: wanted, pending: wanted.map(pending))
        #expect(plan.changesNothing)
        #expect(plan.kept == wanted)
    }

    /// The upgrade: the old daily request goes, the seven weekday ones come.
    @Test func theLegacyDailyRequestIsRemovedOnUpgrade() {
        let wanted = (1...7).map { request($0) }
        let plan = EveningReminderPlan(wanted: wanted, pending: [legacy()])
        #expect(plan.remove == [EveningReminderRequest.legacyDailyIdentifier])
        #expect(plan.add == wanted)
    }

    /// Off (or denied) after the upgrade: the legacy request goes too.
    @Test func turningOffRemovesEveryOwnedRequestAndTheLegacyOne() {
        let pendingNow = (1...7).map { pending(request($0)) } + [legacy()]
        let plan = EveningReminderPlan(wanted: [], pending: pendingNow)
        #expect(Set(plan.remove) == Set(EveningReminderRequest.scheduledIdentifiers))
        #expect(plan.add.isEmpty)
    }

    @Test func aDayTurnedOffIsRemovedAndTheOthersKept() {
        let pendingNow = (1...7).map { pending(request($0)) }
        let wanted = (2...6).map { request($0) }
        let plan = EveningReminderPlan(wanted: wanted, pending: pendingNow)
        #expect(plan.remove == [EveningReminderRequest.identifier(weekday: 1), EveningReminderRequest.identifier(weekday: 7)])
        #expect(plan.add.isEmpty)
        #expect(plan.kept == wanted)
    }

    /// A new start: each day is re-added under its identifier, which
    /// replaces the pending one, so nothing needs removing.
    @Test func aNewTimeReAddsWithoutRemoving() {
        let pendingNow = (1...7).map { pending(request($0)) }
        let wanted = (1...7).map { request($0, hour: 21, minute: 30) }
        let plan = EveningReminderPlan(wanted: wanted, pending: pendingNow)
        #expect(plan.remove.isEmpty)
        #expect(plan.add == wanted)
    }

    @Test func changedTextOrANonRepeatingTriggerIsReAdded() {
        let monday = request(2)
        let stale = PendingEveningReminder(
            identifier: monday.identifier, repeats: true, weekday: 2, hour: 18, minute: 0,
            title: "Old title", body: EveningReminderRequest.body, category: EveningReminderRequest.category
        )
        let oneOff = PendingEveningReminder(
            identifier: monday.identifier, repeats: false, weekday: 2, hour: 18, minute: 0,
            title: EveningReminderRequest.title, body: EveningReminderRequest.body,
            category: EveningReminderRequest.category
        )
        #expect(EveningReminderPlan(wanted: [monday], pending: [stale]).add == [monday])
        #expect(EveningReminderPlan(wanted: [monday], pending: [oneOff]).add == [monday])
    }

    /// The DEBUG test reminder and other apps' requests are never touched.
    @Test func theTestRequestAndUnknownIdentifiersAreLeftAlone() {
        let other = PendingEveningReminder(
            identifier: "something-else", repeats: true, weekday: nil, hour: 9, minute: 0,
            title: "", body: "", category: ""
        )
        let plan = EveningReminderPlan(wanted: [], pending: [test, other])
        #expect(plan.changesNothing)
    }

    // MARK: After the adds

    @Test func noFailureRemovesNothingAndEveryDayIsScheduled() {
        let pendingNow = [pending(request(2))]
        let wanted = (2...6).map { request($0) }
        let outcome = EveningReminderPlan(wanted: wanted, pending: pendingNow).outcome(failed: [])
        #expect(outcome.remove.isEmpty)
        #expect(outcome.scheduledWeekdays == [2, 3, 4, 5, 6])
    }

    /// A time change where one day's add fails: only that day goes (its old
    /// request may still be pending at the old time); the kept and the other
    /// added days stay.
    @Test func oneFailedAddRemovesOnlyThatDay() {
        let pendingNow = (1...7).map { pending(request($0)) }
        let wanted = (1...7).map { request($0, hour: 21, minute: 30) }
        let plan = EveningReminderPlan(wanted: wanted, pending: pendingNow)
        let outcome = plan.outcome(failed: [EveningReminderRequest.identifier(weekday: 4)])
        #expect(outcome.remove == [EveningReminderRequest.identifier(weekday: 4)])
        #expect(outcome.scheduledWeekdays == [1, 2, 3, 5, 6, 7])
    }

    @Test func aFailedAddNeverRemovesAKeptDay() {
        let monday = request(2)
        let plan = EveningReminderPlan(wanted: [monday, request(3)], pending: [pending(monday)])
        let outcome = plan.outcome(failed: [EveningReminderRequest.identifier(weekday: 3)])
        #expect(outcome.remove == [EveningReminderRequest.identifier(weekday: 3)])
        #expect(outcome.scheduledWeekdays == [2])
    }

    /// An identifier that wasn't added this pass can't have failed.
    @Test func aFailureOutsideTheAddsIsIgnored() {
        let monday = request(2)
        let plan = EveningReminderPlan(wanted: [monday], pending: [pending(monday)])
        let outcome = plan.outcome(failed: [EveningReminderRequest.identifier(weekday: 2)])
        #expect(outcome.remove.isEmpty)
        #expect(outcome.scheduledWeekdays == [2])
    }

    @Test func aDuplicatePendingIdentifierIsRemovedOnce() {
        let plan = EveningReminderPlan(wanted: [], pending: [legacy(), legacy(hour: 19)])
        #expect(plan.remove == [EveningReminderRequest.legacyDailyIdentifier])
    }
}
