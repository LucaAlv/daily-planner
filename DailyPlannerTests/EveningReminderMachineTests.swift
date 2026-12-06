import Testing

/// The transitions `EveningReminder` runs its effects through: the
/// permission request, status reads and scheduling passes, and the orders
/// their answers can arrive in.
@Suite("Evening reminder machine")
struct EveningReminderMachineTests {
    typealias Machine = EveningReminderMachine

    /// A machine that has read `access` and run its first scheduling pass.
    func machine(_ access: NotificationAccess = .notDetermined) -> Machine {
        Machine(access: access)
    }

    func stores(_ effects: [Machine.Effect]) -> [Bool] {
        effects.compactMap { if case .store(let isOn) = $0 { isOn } else { nil } }
    }

    func reconciles(_ effects: [Machine.Effect]) -> Int {
        effects.filter { $0 == .reconcile }.count
    }

    func requests(_ effects: [Machine.Effect]) -> [Int] {
        effects.compactMap { if case .request(let generation) = $0 { generation } else { nil } }
    }

    /// Reads that start and land in order: starts read `id` and returns it.
    func read(_ machine: inout Machine, id: Int, _ access: NotificationAccess) -> [Machine.Effect] {
        _ = machine.handle(.readStarted(id: id))
        return machine.handle(.statusRead(id: id, access: access))
    }

    // MARK: Turning on

    @Test func turningOnWhenNotAskedAsksAndRequests() {
        var machine = machine()
        let effects = machine.handle(.turnOnTapped)
        #expect(machine.request == .requesting)
        #expect(requests(effects) == [0])
        #expect(stores(effects).isEmpty)
    }

    @Test func aGrantForTheCurrentGenerationStoresOnAndWantsAReconcile() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        let effects = machine.handle(.requestFinished(generation: 0, result: .granted))
        #expect(machine.access == .granted)
        #expect(machine.request == .idle)
        #expect(stores(effects) == [true])
        #expect(reconciles(effects) == 1)
    }

    @Test func aDenialLeavesTheToggleOff() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        let effects = machine.handle(.requestFinished(generation: 0, result: .denied))
        #expect(machine.access == .denied)
        #expect(machine.request == .idle)
        #expect(stores(effects).isEmpty)
    }

    @Test func turningOnWhenGrantedStoresAtOnceWithoutAsking() {
        var machine = machine(.granted)
        let effects = machine.handle(.turnOnTapped)
        #expect(requests(effects).isEmpty)
        #expect(stores(effects) == [true])
        #expect(reconciles(effects) == 1)
    }

    /// The system won't prompt again: the choice is kept and shows as Blocked.
    @Test func turningOnWhenDeniedStoresAtOnceWithoutAsking() {
        var machine = machine(.denied)
        let effects = machine.handle(.turnOnTapped)
        #expect(requests(effects).isEmpty)
        #expect(stores(effects) == [true])
    }

    @Test func turningOnWhileCheckingIsIgnored() {
        var machine = Machine()
        #expect(machine.handle(.turnOnTapped).isEmpty)
        #expect(machine.request == .idle)
    }

    @Test func turningOffWhenIdleStoresOffAndReconciles() {
        var machine = machine(.granted)
        let effects = machine.handle(.turnOffTapped)
        #expect(stores(effects) == [false])
        #expect(reconciles(effects) == 1)
    }

    @Test func aSecondTurnOnDuringTheSameRequestAsksNoSecondTime() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        let second = machine.handle(.turnOnTapped)
        #expect(requests(second).isEmpty)
        #expect(machine.request == .requesting)
    }

    // MARK: The iOS race

    /// The alert's dismissal reactivates the app, and that activation's status
    /// read can land before `requestAuthorization`'s own completion.
    @Test func aStatusReadSeeingTheGrantFirstStoresOnExactlyOnce() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        let fromRead = read(&machine, id: 1, .granted)
        #expect(stores(fromRead) == [true])
        #expect(machine.request == .idle)
        let fromCompletion = machine.handle(.requestFinished(generation: 0, result: .granted))
        #expect(stores(fromCompletion).isEmpty)
        #expect(machine.access == .granted)
    }

    @Test func aStatusReadSeeingDenialFirstStoresNothing() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        let fromRead = read(&machine, id: 1, .denied)
        #expect(stores(fromRead).isEmpty)
        #expect(machine.request == .idle)
        #expect(stores(machine.handle(.requestFinished(generation: 0, result: .denied))).isEmpty)
        #expect(machine.access == .denied)
    }

    @Test func theCompletionFirstThenAStatusReadStoresNoSecondTime() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        // The activation's read started before the answer and lands after it.
        _ = machine.handle(.readStarted(id: 1))
        let fromCompletion = machine.handle(.requestFinished(generation: 0, result: .granted))
        #expect(stores(fromCompletion) == [true])
        let lateRead = machine.handle(.statusRead(id: 1, access: .granted))
        #expect(stores(lateRead).isEmpty)
        // A read that starts after the answer is applied, and stores nothing.
        let laterRead = read(&machine, id: 2, .granted)
        #expect(stores(laterRead).isEmpty)
    }

    // MARK: Failures

    @Test func aFailureForNotAllowedForThisBuildHasItsOwnState() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        let effects = machine.handle(.requestFinished(generation: 0, result: .failed(.notAllowedForBuild)))
        #expect(machine.request == .turnOnFailed(.notAllowedForBuild))
        #expect(stores(effects).isEmpty)
    }

    @Test func anotherFailureKeepsItsDomainAndCode() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        _ = machine.handle(.requestFinished(generation: 0, result: .failed(.other(domain: "UNErrorDomain", code: 3))))
        #expect(machine.request == .turnOnFailed(.other(domain: "UNErrorDomain", code: 3)))
    }

    @Test func aDeterminedStatusClearsAnOtherErrorButNotNotAllowedForThisBuild() {
        var other = machine()
        _ = other.handle(.turnOnTapped)
        _ = other.handle(.requestFinished(generation: 0, result: .failed(.other(domain: "d", code: 1))))
        _ = read(&other, id: 1, .denied)
        #expect(other.request == .idle)

        var notAllowed = machine()
        _ = notAllowed.handle(.turnOnTapped)
        _ = notAllowed.handle(.requestFinished(generation: 0, result: .failed(.notAllowedForBuild)))
        _ = read(&notAllowed, id: 1, .denied)
        #expect(notAllowed.request == .turnOnFailed(.notAllowedForBuild))
    }

    @Test func aSuccessfulRequestClearsAFailure() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        _ = machine.handle(.requestFinished(generation: 0, result: .failed(.notAllowedForBuild)))
        _ = machine.handle(.turnOnTapped)
        #expect(machine.request == .requesting)
        _ = machine.handle(.requestFinished(generation: 0, result: .granted))
        #expect(machine.request == .idle)
        #expect(machine.access == .granted)
    }

    // MARK: Independent states

    /// A Mac prompt sits unanswered while Starts is edited and passes run.
    @Test func aPassDuringAnUnansweredPromptLeavesTheRequestAsking() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        _ = machine.handle(.reconcileWanted)
        _ = machine.handle(.reconcileFinished(error: nil))
        #expect(machine.request == .requesting)
        _ = machine.handle(.reconcileWanted)
        _ = machine.handle(.reconcileFinished(error: .init(domain: "d", code: 1)))
        #expect(machine.request == .requesting)
        #expect(machine.schedule == .scheduleFailed(domain: "d", code: 1))
        // An activation's read of "not asked" leaves it too.
        _ = read(&machine, id: 1, .notDetermined)
        #expect(machine.request == .requesting)
    }

    @Test func aRequestFailureLeavesTheScheduleAsItWas() {
        var machine = machine(.granted)
        _ = machine.handle(.reconcileWanted)
        _ = machine.handle(.reconcileFinished(error: .init(domain: "d", code: 1)))
        _ = machine.handle(.requestFinished(generation: 5, result: .failed(.notAllowedForBuild)))
        #expect(machine.schedule == .scheduleFailed(domain: "d", code: 1))
    }

    // MARK: Stale reads

    @Test func anOlderDeniedReadLandingAfterANewerGrantChangesNothing() {
        var machine = Machine()
        _ = machine.handle(.readStarted(id: 1))
        _ = machine.handle(.readStarted(id: 2))
        _ = machine.handle(.statusRead(id: 2, access: .granted))
        let older = machine.handle(.statusRead(id: 1, access: .denied))
        #expect(machine.access == .granted)
        // Nothing is removed: the older read causes no pass.
        #expect(reconciles(older) == 0)
    }

    @Test func aReadStartedBeforeARequestFinishedIsIgnoredAfterIt() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        _ = machine.handle(.readStarted(id: 1))
        _ = machine.handle(.requestFinished(generation: 0, result: .granted))
        _ = machine.handle(.statusRead(id: 1, access: .notDetermined))
        #expect(machine.access == .granted)
    }

    /// A status read can lag right after Allow: granted never goes back to
    /// not asked.
    @Test func grantedNeverGoesBackToNotAsked() {
        var machine = machine(.granted)
        _ = read(&machine, id: 1, .notDetermined)
        #expect(machine.access == .granted)
        _ = read(&machine, id: 2, .denied)
        #expect(machine.access == .denied)
    }

    // MARK: Delivery

    static let hidden = NotificationDelivery(isVisible: false, isSummarized: false)
    static let summarised = NotificationDelivery(isVisible: true, isSummarized: true)

    @Test func deliveryIsNormalBeforeAnyRead() {
        #expect(Machine().delivery == .normal)
    }

    @Test func anAcceptedReadStoresItsDelivery() {
        var machine = machine(.granted)
        _ = machine.handle(.readStarted(id: 1))
        _ = machine.handle(.statusRead(id: 1, access: .granted, delivery: Self.hidden))
        #expect(machine.delivery == Self.hidden)
        _ = machine.handle(.readStarted(id: 2))
        _ = machine.handle(.statusRead(id: 2, access: .granted, delivery: Self.summarised))
        #expect(machine.delivery == Self.summarised)
    }

    @Test func anOlderReadLandingAfterANewerOneLeavesItsDelivery() {
        var machine = machine(.granted)
        _ = machine.handle(.readStarted(id: 1))
        _ = machine.handle(.readStarted(id: 2))
        _ = machine.handle(.statusRead(id: 2, access: .granted, delivery: Self.summarised))
        _ = machine.handle(.statusRead(id: 1, access: .granted, delivery: Self.hidden))
        #expect(machine.delivery == Self.summarised)
    }

    @Test func aReadStartedBeforeARequestFinishedLeavesItsDelivery() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        _ = machine.handle(.readStarted(id: 1))
        _ = machine.handle(.requestFinished(generation: 0, result: .granted))
        _ = machine.handle(.statusRead(id: 1, access: .granted, delivery: Self.hidden))
        #expect(machine.delivery == .normal)
    }

    /// The iOS race: the read that sees the grant first settles the request
    /// and keeps what it saw.
    @Test func aReadSettlingTheRequestStoresItsDelivery() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        _ = machine.handle(.readStarted(id: 1))
        _ = machine.handle(.statusRead(id: 1, access: .granted, delivery: Self.summarised))
        #expect(machine.request == .idle)
        #expect(machine.delivery == Self.summarised)
    }

    /// Before permission is asked the system reports every setting as not
    /// supported, which reads as hidden. Allow, with no read after it (the
    /// Mac's banner doesn't reactivate the app), must not keep that.
    @Test func aNotAskedReadsDeliveryDoesntOutliveAllow() {
        var machine = Machine()
        _ = machine.handle(.readStarted(id: 1))
        _ = machine.handle(.statusRead(id: 1, access: .notDetermined, delivery: Self.hidden))
        _ = machine.handle(.turnOnTapped)
        _ = machine.handle(.requestFinished(generation: 0, result: .granted))
        #expect(machine.access == .granted)
        #expect(machine.delivery == .normal)
    }

    /// A denied read saw every setting off. After a permission reset
    /// (`tccutil reset`) and Allow, with no read after it on the Mac, that
    /// hidden delivery is out of date and must not say "Won't show".
    @Test func aDeniedReadsDeliveryDoesntOutliveAResetAndAllow() {
        var machine = Machine()
        _ = machine.handle(.readStarted(id: 1))
        _ = machine.handle(.statusRead(id: 1, access: .denied, delivery: Self.hidden))
        _ = machine.handle(.readStarted(id: 2))
        _ = machine.handle(.statusRead(id: 2, access: .notDetermined, delivery: Self.hidden))
        _ = machine.handle(.turnOnTapped)
        _ = machine.handle(.requestFinished(generation: 0, result: .granted))
        #expect(machine.access == .granted)
        #expect(machine.delivery == .normal)
    }

    /// The same when the request was abandoned (Off while asking) and its
    /// late Allow lands.
    @Test func anAbandonedAllowAfterAResetDropsTheDeniedDelivery() {
        var machine = Machine()
        _ = machine.handle(.readStarted(id: 1))
        _ = machine.handle(.statusRead(id: 1, access: .denied, delivery: Self.hidden))
        _ = machine.handle(.readStarted(id: 2))
        _ = machine.handle(.statusRead(id: 2, access: .notDetermined, delivery: Self.hidden))
        _ = machine.handle(.turnOnTapped)
        _ = machine.handle(.turnOffTapped)
        _ = machine.handle(.requestFinished(generation: 0, result: .granted))
        #expect(machine.access == .granted)
        #expect(machine.delivery == .normal)
    }

    /// A read lagging right after Allow says not asked; `access` ignores
    /// it, and so does `delivery`.
    @Test func aLaggingNotAskedReadLeavesTheGrantedDelivery() {
        var machine = machine(.granted)
        _ = machine.handle(.readStarted(id: 1))
        _ = machine.handle(.statusRead(id: 1, access: .granted, delivery: Self.summarised))
        _ = machine.handle(.readStarted(id: 2))
        _ = machine.handle(.statusRead(id: 2, access: .notDetermined, delivery: Self.hidden))
        #expect(machine.access == .granted)
        #expect(machine.delivery == Self.summarised)
    }

    @Test func aReadSeeingDenialWhileAskingStoresItsDelivery() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        _ = machine.handle(.readStarted(id: 1))
        _ = machine.handle(.statusRead(id: 1, access: .denied, delivery: Self.hidden))
        #expect(machine.delivery == Self.hidden)
    }

    // MARK: Abandoning

    /// The Mac: turn the toggle off while the banner is unanswered, then
    /// allow in Notification Center.
    @Test func aLateGrantAfterAnAbandonUpdatesAccessAndNeverTurnsTheReminderOn() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        let off = machine.handle(.turnOffTapped)
        #expect(machine.request == .idle)
        #expect(stores(off) == [false])
        let late = machine.handle(.requestFinished(generation: 0, result: .granted))
        #expect(machine.access == .granted)
        #expect(stores(late).isEmpty)
        #expect(machine.request == .idle)
    }

    @Test func aStatusReadOfNotAskedKeepsAskingAndTurningOffClearsIt() {
        var machine = machine()
        _ = machine.handle(.turnOnTapped)
        _ = read(&machine, id: 1, .notDetermined)
        #expect(machine.request == .requesting)
        _ = machine.handle(.turnOffTapped)
        #expect(machine.request == .idle)
    }

    @Test func aNewTurnOnAfterAnAbandonStartsANewGenerationAndRequest() {
        var machine = machine()
        let first = machine.handle(.turnOnTapped)
        _ = machine.handle(.turnOffTapped)
        let second = machine.handle(.turnOnTapped)
        #expect(requests(first) == [0])
        #expect(requests(second) == [1])
        // The abandoned request's answer doesn't settle the new one.
        _ = machine.handle(.requestFinished(generation: 0, result: .granted))
        #expect(machine.request == .requesting)
        let current = machine.handle(.requestFinished(generation: 1, result: .granted))
        #expect(stores(current) == [true])
    }

    // MARK: Serialized scheduling

    @Test func aPassWantedWhileOneRunsRunsOnceMoreAfterIt() {
        var machine = machine(.granted)
        #expect(reconciles(machine.handle(.reconcileWanted)) == 1)
        #expect(reconciles(machine.handle(.reconcileWanted)) == 0)
        #expect(reconciles(machine.handle(.reconcileWanted)) == 0)
        // The first pass ends: one rerun, however many were wanted.
        #expect(reconciles(machine.handle(.reconcileFinished(error: nil))) == 1)
        #expect(reconciles(machine.handle(.reconcileFinished(error: nil))) == 0)
        // Idle again: the next wanted pass runs at once.
        #expect(reconciles(machine.handle(.reconcileWanted)) == 1)
    }

    @Test func aPassFailingWhileAnotherIsWantedNeitherRemovesNorSetsAFailure() {
        var machine = machine(.granted)
        _ = machine.handle(.reconcileWanted)
        _ = machine.handle(.reconcileWanted)
        let effects = machine.handle(.reconcileFinished(error: .init(domain: "d", code: 1)))
        #expect(machine.schedule == .ok)
        #expect(reconciles(effects) == 1)
    }

    @Test func theLastPassFailingSetsTheFailureAndTheNextSuccessClearsIt() {
        var machine = machine(.granted)
        _ = machine.handle(.reconcileWanted)
        _ = machine.handle(.reconcileFinished(error: .init(domain: "UNErrorDomain", code: 1)))
        #expect(machine.schedule == .scheduleFailed(domain: "UNErrorDomain", code: 1))
        _ = machine.handle(.reconcileWanted)
        _ = machine.handle(.reconcileFinished(error: nil))
        #expect(machine.schedule == .ok)
    }

    @Test func nothingIsScheduledWhileChecking() {
        var machine = Machine()
        let effects = machine.handle(.reconcileWanted)
        #expect(reconciles(effects) == 0)
        #expect(effects == [.log("reminder.reconcile skipped checking")])
        // The first read lands: now it reconciles.
        #expect(reconciles(read(&machine, id: 1, .granted)) == 1)
    }
}
