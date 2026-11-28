import Foundation
import Testing

@Suite("Evening reminder Plan presence")
struct EveningReminderPlanPresenceTests {
    /// Stands in for a `RootView`'s `HostWindow`.
    final class Host {}
    let window = Host()
    var host: ObjectIdentifier { ObjectIdentifier(window) }

    /// An iPhone launched long ago: no launch window to allow for.
    func phone() -> EveningReminderPlanPresence {
        EveningReminderPlanPresence(launchOpensWindow: false, launchedAt: 0)
    }

    /// A Mac just launched at uptime 1000: the action launches it and a
    /// window opens.
    func macLaunch() -> EveningReminderPlanPresence {
        EveningReminderPlanPresence(launchOpensWindow: true, launchedAt: 1000)
    }

    // MARK: A Mac launched by the action

    /// The quit Mac app launched for the Snooze action opens a window, on
    /// Plan when the morning gate is due: that window isn't you opening the
    /// session, so the snooze it was launched to add stays.
    @Test func theWindowAMacLaunchOpensOnPlanKeepsTheSnooze() {
        var presence = macLaunch()
        let mark = presence.snoozeChosen(at: 1002)
        let cancels = presence.update(frontmost: true, host: host, at: 1004)
        #expect(!cancels)
        #expect(presence.isUp)
        #expect(presence.afterAdd(mark, isOn: true) == .keep)
    }

    /// The other order: the window comes up on Plan before the response
    /// arrives. Plan is already up, so the snooze added after stays.
    @Test func aMacLaunchWindowUpBeforeTheResponseKeepsTheSnooze() {
        var presence = macLaunch()
        _ = presence.update(frontmost: true, host: host, at: 1002)
        let mark = presence.snoozeChosen(at: 1003)
        let again = presence.update(frontmost: true, host: host, at: 1004)
        #expect(!again)
        #expect(presence.afterAdd(mark, isOn: true) == .keep)
    }

    /// The hold is only for the launch's own window: after the grace, Plan
    /// coming to the front is you opening the session.
    @Test func afterTheLaunchGracePlanCancelsAgain() {
        var presence = macLaunch()
        _ = presence.snoozeChosen(at: 1002)
        let late = presence.update(frontmost: true, host: host, at: 1000 + EveningReminderPlanPresence.launchGrace)
        #expect(late)
    }

    /// A Mac launched by hand onto Plan, with a snooze pending from before
    /// it was quit: no snooze was chosen this launch, so it cancels.
    @Test func aMacLaunchedByHandOntoPlanCancels() {
        var presence = macLaunch()
        let cancels = presence.update(frontmost: true, host: host, at: 1003)
        #expect(cancels)
    }

    /// A Mac running for a while: the action opens nothing, and Plan coming
    /// up later cancels as on the phone.
    @Test func aRunningMacCancelsWhenPlanComesUp() {
        var presence = macLaunch()
        let mark = presence.snoozeChosen(at: 5000)
        let cancels = presence.update(frontmost: true, host: host, at: 5001)
        #expect(cancels)
        #expect(presence.afterAdd(mark, isOn: true) == .cancelPlanUp)
    }

    /// iOS launches in the background for the action and opens nothing: you
    /// opening the app onto Plan right after is an entry.
    @Test func aPhoneLaunchedForTheSnoozeStillCancelsOnPlan() {
        var presence = EveningReminderPlanPresence(launchOpensWindow: false, launchedAt: 1000)
        _ = presence.snoozeChosen(at: 1001)
        let cancels = presence.update(frontmost: true, host: host, at: 1005)
        #expect(cancels)
    }

    // MARK: Plan in front

    @Test func planComingToTheFrontCancelsAPendingSnooze() {
        var presence = phone()
        let cancels = presence.update(frontmost: true, host: host, at: 100)
        #expect(cancels)
        #expect(presence.isUp)
    }

    /// Plan already in front (another presence update, a second window on
    /// Plan) isn't another entry: a snooze added meanwhile stays.
    @Test func stayingOnPlanKeepsASnoozeAddedMeanwhile() {
        var presence = phone()
        let other = Host()
        _ = presence.update(frontmost: true, host: host, at: 100)
        let mark = presence.snoozeChosen(at: 101)
        let again = presence.update(frontmost: true, host: host, at: 102)
        let second = presence.update(frontmost: true, host: ObjectIdentifier(other), at: 103)
        #expect(!again)
        #expect(!second)
        #expect(presence.afterAdd(mark, isOn: true) == .keep)
    }

    /// Plan came to the front while the add was in flight, even if it has
    /// been left again: the cancel rule applies to this snooze too.
    @Test func planComingUpDuringTheAddCancelsIt() {
        var presence = phone()
        let mark = presence.snoozeChosen(at: 100)
        _ = presence.update(frontmost: true, host: host, at: 101)
        _ = presence.update(frontmost: false, host: host, at: 102)
        #expect(presence.afterAdd(mark, isOn: true) == .cancelPlanUp)
    }

    /// The reminder went off while the add was in flight.
    @Test func turningOffDuringTheAddCancelsIt() {
        var presence = phone()
        let mark = presence.snoozeChosen(at: 100)
        #expect(presence.afterAdd(mark, isOn: false) == .cancelOff)
    }

    /// Left Plan and came back: that's an entry, and it cancels.
    @Test func comingBackToPlanCancelsAgain() {
        var presence = phone()
        _ = presence.update(frontmost: true, host: host, at: 100)
        _ = presence.update(frontmost: false, host: host, at: 101)
        let back = presence.update(frontmost: true, host: host, at: 102)
        #expect(back)
    }

    /// The app resigning active forgets every window: Plan coming back on
    /// return is an entry.
    @Test func returningToTheAppOnPlanCancels() {
        var presence = phone()
        _ = presence.update(frontmost: true, host: host, at: 100)
        presence.appResigned()
        #expect(!presence.isUp)
        let back = presence.update(frontmost: true, host: host, at: 102)
        #expect(back)
    }
}
