import CloudKit
import Foundation
import Testing

/// What Settings says about iCloud sync: the account, the failures CloudKit
/// reports, and the status table they map to.
@Suite("Sync status")
struct SyncStatusTests {
    // MARK: Account

    @Test(arguments: [
        (CKAccountStatus.available, SyncAccount.available),
        (.noAccount, .noAccount),
        (.restricted, .restricted),
        (.temporarilyUnavailable, .temporarilyUnavailable),
        (.couldNotDetermine, .couldNotDetermine),
    ])
    func theAccountStatusMapsOneToOne(status: CKAccountStatus, account: SyncAccount) {
        #expect(SyncAccount(status) == account)
    }

    // MARK: Classifying a failed event

    private static func partial(_ items: [CKError.Code]) -> CKError {
        var byItem: [CKRecord.ID: Error] = [:]
        for (index, code) in items.enumerated() {
            byItem[CKRecord.ID(recordName: "item\(index)")] = CKError(code)
        }
        return CKError(.partialFailure, userInfo: [CKPartialErrorsByItemIDKey: byItem])
    }

    /// Core Data wraps CloudKit's errors in one of its own.
    private static func wrapped(_ error: Error) -> NSError {
        NSError(domain: NSCocoaErrorDomain, code: 134_400, userInfo: [NSUnderlyingErrorKey: error])
    }

    @Test func aFullICloudIsStorageFull() {
        #expect(SyncProblem.classify(CKError(.quotaExceeded)) == .storageFull)
        #expect(SyncProblem.classify(Self.partial([.batchRequestFailed, .quotaExceeded])) == .storageFull)
        #expect(SyncProblem.classify(Self.wrapped(Self.partial([.quotaExceeded]))) == .storageFull)
    }

    /// 36 asks the person to confirm their Apple Account, as signing in again.
    @Test(arguments: [CKError.Code.notAuthenticated, .accountTemporarilyUnavailable])
    func anAccountThatNeedsSigningInIsNotAuthenticated(code: CKError.Code) {
        #expect(SyncProblem.classify(CKError(code)) == .notAuthenticated)
        #expect(SyncProblem.classify(Self.wrapped(CKError(code))) == .notAuthenticated)
    }

    @Test(arguments: [CKError.Code.networkUnavailable, .networkFailure])
    func aNetworkErrorIsOffline(code: CKError.Code) {
        #expect(SyncProblem.classify(CKError(code)) == .offline)
    }

    @Test(arguments: [CKError.Code.requestRateLimited, .serviceUnavailable, .zoneBusy])
    func throttlingIsBusyNotOffline(code: CKError.Code) {
        #expect(SyncProblem.classify(CKError(code)) == .busy)
    }

    /// 22 only marks the batch's other items: the real error is elsewhere.
    @Test func aPartialFailureIsItsRealItemError() {
        #expect(SyncProblem.classify(Self.partial([.batchRequestFailed, .networkFailure, .batchRequestFailed])) == .offline)
        #expect(
            SyncProblem.classify(Self.partial([.batchRequestFailed, .serverRejectedRequest]))
                == .other(domain: CKErrorDomain, code: CKError.Code.serverRejectedRequest.rawValue)
        )
    }

    // Value: protects=a partial failure with several real item errors names the worst (storage over offline); fails_when=classifyPartial picks first/min, not max rank;
    // why_new=existing partial cases hold one real item each; seam=none; no_claim=which code shows when two items tie on rank
    @Test func aPartialFailureWithSeveralItemErrorsNamesTheWorst() {
        #expect(SyncProblem.classify(Self.partial([.networkFailure, .batchRequestFailed, .quotaExceeded])) == .storageFull)
        #expect(SyncProblem.classify(Self.wrapped(Self.partial([.zoneBusy, .notAuthenticated]))) == .notAuthenticated)
    }

    /// Never dropped: the event failed.
    @Test func aPartialFailureOfOnlyBatchItemsIsAGenericError() {
        #expect(SyncProblem.classify(Self.partial([.batchRequestFailed, .batchRequestFailed])) == .other(domain: CKErrorDomain, code: 2))
    }

    @Test func aPartialFailureNamingNoItemIsUnexplained() {
        #expect(SyncProblem.classify(CKError(.partialFailure)) == .unexplained)
        #expect(SyncProblem.classify(Self.wrapped(Self.partial([]))) == .unexplained)
    }

    @Test func anyOtherCloudKitErrorKeepsItsInnerCode() {
        #expect(SyncProblem.classify(Self.wrapped(CKError(.serverResponseLost))) == .other(domain: CKErrorDomain, code: 34))
    }

    /// Core Data's own errors, with no CloudKit error inside, by their own code.
    @Test func anErrorWithoutCloudKitInsideKeepsItsInnermostCode() {
        let cocoa = NSError(domain: NSCocoaErrorDomain, code: 134_410)
        #expect(SyncProblem.classify(cocoa) == .other(domain: NSCocoaErrorDomain, code: 134_410))
        let posix = NSError(domain: NSPOSIXErrorDomain, code: 28)
        #expect(SyncProblem.classify(Self.wrapped(posix)) == .other(domain: NSPOSIXErrorDomain, code: 28))
    }

    // MARK: Recorded failures

    // Value: protects=a kind's later failure replaces its earlier one even when milder; fails_when=record keeps the worse of the two per kind;
    // why_new=theWorstIsNamedFirst only replaces with a worse one; seam=none; no_claim=offline or busy (offlineOrBusyDoesntHideAWorseFailure)
    @Test func aFailureIsRecordedUnderItsKind() {
        var failures = SyncFailures()
        failures.record(.import, error: .offline)
        #expect(failures.worst == SyncFailure(problem: .offline, kind: .import))
        var export = SyncFailures()
        export.record(.export, error: .storageFull)
        export.record(.export, error: .other(domain: CKErrorDomain, code: 15))
        #expect(export.worst == SyncFailure(problem: .other(domain: CKErrorDomain, code: 15), kind: .export))
    }

    // Value: protects=Storage Full or Sign-In Needed stay through an offline or busy spell; fails_when=record lets offline/busy replace them;
    // why_new=offline then an import success read as On while iCloud was full; seam=none; no_claim=whether a device offline reports a failed export
    @Test func offlineOrBusyDoesntHideAWorseFailure() {
        var full = SyncFailures()
        full.record(.export, error: .storageFull)
        full.record(.export, error: .offline)
        full.record(.import, error: nil)
        #expect(full.worst == SyncFailure(problem: .storageFull, kind: .export))
        var signIn = SyncFailures()
        signIn.record(.import, error: .notAuthenticated)
        signIn.record(.import, error: .busy)
        #expect(signIn.worst == SyncFailure(problem: .notAuthenticated, kind: .import))
        var waiting = SyncFailures()
        waiting.record(.export, error: .offline)
        waiting.record(.export, error: .busy)
        #expect(waiting.worst == SyncFailure(problem: .busy, kind: .export))
    }

    @Test func aSuccessClearsItsOwnKind() {
        var failures = SyncFailures()
        failures.record(.export, error: .other(domain: CKErrorDomain, code: 15))
        failures.record(.import, error: nil)
        #expect(failures.worst == SyncFailure(problem: .other(domain: CKErrorDomain, code: 15), kind: .export))
        failures.record(.export, error: nil)
        #expect(failures.worst == nil)
        #expect(failures.isEmpty)
    }

    /// Any success proves the network and the service work.
    @Test(arguments: [SyncProblem.offline, .busy])
    func anySuccessClearsOfflineAndBusy(problem: SyncProblem) {
        var failures = SyncFailures()
        failures.record(.export, error: problem)
        failures.record(.setup, error: problem)
        failures.record(.import, error: nil)
        #expect(failures.isEmpty)
    }

    /// An import can work while the account is full: only an upload proves
    /// there's room again.
    @Test func onlyAnExportClearsStorageFull() {
        var failures = SyncFailures()
        failures.record(.export, error: .storageFull)
        failures.record(.import, error: nil)
        failures.record(.setup, error: nil)
        #expect(failures.worst == SyncFailure(problem: .storageFull, kind: .export))
        failures.record(.export, error: nil)
        #expect(failures.isEmpty)
    }

    // Value: protects=a sign-in failure doesn't replace its kind's Storage Full, which any success would then lose; fails_when=the replace guard covers only offline and busy;
    // why_new=offlineOrBusyDoesntHide covers rank 0 only; seam=none; no_claim=whether iCloud sends this pair of errors on a device
    @Test func aSignInFailureDoesntReplaceStorageFull() {
        var failures = SyncFailures()
        failures.record(.export, error: .storageFull)
        failures.record(.export, error: .notAuthenticated)
        failures.record(.import, error: nil)
        #expect(failures.worst == SyncFailure(problem: .storageFull, kind: .export))
    }

    @Test func aStorageFullSetupIsClearedByAnExport() {
        var failures = SyncFailures()
        failures.record(.setup, error: .storageFull)
        failures.record(.setup, error: nil)
        #expect(failures.worst?.problem == .storageFull)
        failures.record(.export, error: nil)
        #expect(failures.isEmpty)
    }

    @Test func resetForgetsEverything() {
        var failures = SyncFailures()
        failures.record(.export, error: .storageFull)
        failures.record(.import, error: .notAuthenticated)
        failures.reset()
        #expect(failures.isEmpty)
    }

    @Test func theWorstIsNamedFirst() {
        var failures = SyncFailures()
        failures.record(.import, error: .offline)
        failures.record(.setup, error: .busy)
        #expect(failures.worst?.problem == .offline || failures.worst?.problem == .busy)
        failures.record(.import, error: .other(domain: CKErrorDomain, code: 15))
        #expect(failures.worst == SyncFailure(problem: .other(domain: CKErrorDomain, code: 15), kind: .import))
        failures.record(.setup, error: .notAuthenticated)
        #expect(failures.worst == SyncFailure(problem: .notAuthenticated, kind: .setup))
        failures.record(.export, error: .storageFull)
        #expect(failures.worst == SyncFailure(problem: .storageFull, kind: .export))
    }

    // Value: protects=within one rank a failed setup is named before an export, an export before an import; fails_when=the kind order in worst changes or follows insertion;
    // why_new=only export-over-import at rank 1 is pinned, offline/busy tie is asserted with ||; seam=none; no_claim=order across ranks (theWorstIsNamedFirst)
    @Test func withinARankSetupComesFirstThenExport() {
        var failures = SyncFailures()
        failures.record(.import, error: .other(domain: CKErrorDomain, code: 15))
        failures.record(.export, error: .other(domain: CKErrorDomain, code: 34))
        failures.record(.setup, error: .other(domain: NSCocoaErrorDomain, code: 134_400))
        #expect(failures.worst == SyncFailure(problem: .other(domain: NSCocoaErrorDomain, code: 134_400), kind: .setup))
        var waiting = SyncFailures()
        waiting.record(.setup, error: .busy)
        waiting.record(.import, error: .offline)
        waiting.record(.export, error: .offline)
        #expect(waiting.worst == SyncFailure(problem: .busy, kind: .setup))
    }

    /// An export that may have hit a full iCloud outranks an import's error,
    /// so its storage hint shows.
    @Test func anUnexplainedExportOutranksAnotherKindsError() {
        var failures = SyncFailures()
        failures.record(.import, error: .other(domain: CKErrorDomain, code: 15))
        failures.record(.export, error: .unexplained)
        #expect(failures.worst == SyncFailure(problem: .unexplained, kind: .export))
    }

    // MARK: State

    @Test func itStartsCheckingWithNothingRecorded() {
        let state = SyncState()
        #expect(state.account == .checking)
        #expect(state.failures.isEmpty)
        #expect(!state.hasSucceeded)
    }

    @Test func anAnswerSetsTheAccount() {
        var state = SyncState()
        state.accountRead(.noAccount, generation: state.beginCheck())
        #expect(state.account == .noAccount)
    }

    // Value: protects=the import hold telling a fresh "no account" from one read before a return (LaunchImport.account(from:), review 2026-12-06); fails_when=an answer doesn't record when it came, a stale check's answer moves it, or an account change keeps it; why_new=answers had no time; seam=SyncState; no_claim=that SyncStatusMonitor passes the time the answer reached it
    /// Each answer records when it came, on the continuous clock; an answer
    /// to an older check doesn't, and an account change forgets it.
    @Test func anAnswerRecordsWhenItCame() {
        let start = ContinuousClock.Instant.now
        var state = SyncState()
        #expect(state.accountReadAt == nil)
        let older = state.beginCheck()
        state.accountRead(.noAccount, generation: state.beginCheck(), at: start + .seconds(1))
        #expect(state.accountReadAt == start + .seconds(1))
        state.accountRead(.available, generation: older, at: start + .seconds(2))
        #expect(state.accountReadAt == start + .seconds(1))
        state.accountCheckFailed(generation: state.beginCheck(), at: start + .seconds(3))
        #expect(state.accountReadAt == start + .seconds(3))
        state.accountChanged()
        #expect(state.accountReadAt == nil)
    }

    /// Siri can read the plan before a launch's first answer has come. Then
    /// the last launch's "no account" counts, so it never speaks of other
    /// devices where there are none; an answer that names no account state
    /// changes nothing. So does an account the app may not use.
    @Test(arguments: [SyncAccount.noAccount, .restricted])
    func whileCheckingTheLastLaunchsNoAccountCounts(account: SyncAccount) throws {
        let suite = "SyncStatusTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(SyncAccount.checking.orRemembered(in: defaults) == .checking)

        account.remember(in: defaults)
        SyncAccount.couldNotDetermine.remember(in: defaults)
        #expect(SyncAccount.checking.orRemembered(in: defaults) == .noAccount)
        #expect(SyncAccount.available.orRemembered(in: defaults) == .available)
        #expect(SyncAccount.couldNotDetermine.orRemembered(in: defaults) == .couldNotDetermine)

        SyncAccount.available.remember(in: defaults)
        #expect(SyncAccount.checking.orRemembered(in: defaults) == .checking)
    }

    @Test func aFailedCheckCouldNotDetermine() {
        var state = SyncState()
        state.accountCheckFailed(generation: state.beginCheck())
        #expect(state.account == .couldNotDetermine)
    }

    @Test func aSuccessfulEventIsASuccess() {
        var state = SyncState()
        state.record(.import, error: .offline)
        #expect(!state.hasSucceeded)
        #expect(!state.failures.isEmpty)
        state.record(.setup, error: nil)
        #expect(state.hasSucceeded)
        #expect(state.failures.isEmpty)
    }

    /// `.CKAccountChanged` also comes when the account is only briefly
    /// unavailable (Apple's `CKAccountStatus.temporarilyUnavailable`), so the
    /// notice alone forgets nothing; the next answer decides.
    // Value: protects=a notice for the same account keeps a recorded Storage Full; fails_when=accountChanged starts over by itself again;
    // why_new=replaces anAccountChangeStartsOver, whose rule hid a full iCloud behind On (D6.1); seam=none; no_claim=when iCloud posts the notice on a device
    @Test func anAccountChangeNoticeAloneKeepsWhatWasRecorded() {
        var state = SyncState()
        state.accountRead(.available, generation: state.beginCheck())
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        state.accountChanged()
        #expect(state.account == .checking)
        state.accountRead(.available, generation: state.beginCheck())
        state.record(.import, error: nil)
        #expect(state.failures.worst?.problem == .storageFull)
        #expect(state.hasSucceeded)
    }

    // Value: protects=an account briefly unavailable and back, with a notice each way, keeps Storage Full; fails_when=a notice or the unavailable answer starts over;
    // why_new=aBrieflyUnavailableAccountKeepsWhatWasRecorded has no notices; seam=none; no_claim=the exact notices iCloud posts on a device
    @Test func anAvailabilityRoundTripWithNoticesKeepsStorageFull() {
        var state = SyncState()
        state.accountRead(.available, generation: state.beginCheck())
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        state.accountChanged()
        state.accountRead(.temporarilyUnavailable, generation: state.beginCheck())
        state.accountChanged()
        state.accountRead(.available, generation: state.beginCheck())
        state.record(.import, error: nil)
        #expect(state.failures.worst?.problem == .storageFull)
    }

    // Value: protects=after signing in unwatched, a failure landing while the check runs survives its answer; fails_when=a differing answer forgets events from during its own check;
    // why_new=eventsAfterAWatchedAccountChangeSurviveItsAnswer needs the notice; seam=none; no_claim=how long accountStatus takes on a device
    @Test func anAnswerNamingAnotherAccountStateKeepsEventsFromDuringItsCheck() {
        var state = SyncState()
        state.accountRead(.noAccount, generation: state.beginCheck())
        state.record(.import, error: .notAuthenticated)
        let check = state.beginCheck()
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        state.accountRead(.available, generation: check)
        state.record(.import, error: nil)
        #expect(state.failures.worst == SyncFailure(problem: .storageFull, kind: .export))
        #expect(state.hasSucceeded)
    }

    /// The Mac checks again whenever the app comes to the front, so a second
    /// check can start before the first one answers.
    // Value: protects=a new account's Storage Full recorded during an earlier, still unanswered check survives a newer check; fails_when=beginCheck empties the window while a check is pending;
    // why_new=anAnswerNamingAnotherAccountStateKeepsEventsFromDuringItsCheck has one check; seam=none; no_claim=how often the Mac activates during a check
    @Test func anOverlappingCheckKeepsEventsFromTheOldestUnansweredOne() {
        var state = SyncState()
        state.accountRead(.noAccount, generation: state.beginCheck())
        state.accountChanged()
        let first = state.beginCheck()
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        let second = state.beginCheck()
        state.accountRead(.available, generation: first)
        state.accountRead(.available, generation: second)
        #expect(state.failures.worst == SyncFailure(problem: .storageFull, kind: .export))
        #expect(state.hasSucceeded)
    }

    /// Signing out and into another account posts a notice each way, so the
    /// sign-out's check is stale before it answers `noAccount`.
    // Value: protects=account B starts with nothing of account A's when the sign-out answer is dropped; fails_when=accountRead compares account states only;
    // why_new=anAnswerNamingAnotherAccountStateStartsOver needs the noAccount answer to land; seam=none; no_claim=how fast iCloud posts the two notices on a device
    @Test func anotherAccountStartsOverWhenTheSignOutAnswerIsDropped() {
        var state = SyncState()
        state.accountRead(.available, user: "A", generation: state.beginCheck())
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        state.accountChanged()
        let signOut = state.beginCheck()
        state.accountChanged()
        let signIn = state.beginCheck()
        state.accountRead(.noAccount, generation: signOut)
        state.accountRead(.available, user: "B", generation: signIn)
        #expect(state.account == .available)
        #expect(state.failures.isEmpty)
        #expect(!state.hasSucceeded)
    }

    // Value: protects=a check begun before the account changed doesn't keep the old account's events for the new one; fails_when=accountChanged keeps the pending checks;
    // why_new=anOverlappingCheckKeepsEventsFromTheOldestUnansweredOne has both checks after the change; seam=none; no_claim=whether the old check answers before the new one starts
    @Test func aCheckFromBeforeAnAccountChangeDoesntHoldItsEventsForTheNextAccount() {
        var state = SyncState()
        state.accountRead(.available, user: "A", generation: state.beginCheck())
        let before = state.beginCheck()
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        state.accountChanged()
        let after = state.beginCheck()
        state.accountRead(.available, user: "A", generation: before)
        state.accountRead(.available, user: "B", generation: after)
        #expect(state.failures.isEmpty)
        #expect(!state.hasSucceeded)
    }

    // Value: protects=a user that couldn't be read is the same account, and the one remembered still tells a later switch; fails_when=a nil user replaces the remembered one or counts as another;
    // why_new=anotherAccountStartsOverWhenTheSignOutAnswerIsDropped reads every user; seam=none; no_claim=when userRecordID fails on a device
    @Test func anUnreadUserKeepsWhatWasRecordedAndTheUserToCompare() {
        var state = SyncState()
        state.accountRead(.available, user: "A", generation: state.beginCheck())
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        state.accountRead(.available, user: nil, generation: state.beginCheck())
        #expect(state.failures.worst?.problem == .storageFull)
        state.accountRead(.available, user: "A", generation: state.beginCheck())
        #expect(state.failures.worst?.problem == .storageFull)
        state.accountRead(.available, user: nil, generation: state.beginCheck())
        state.accountRead(.available, user: "B", generation: state.beginCheck())
        #expect(state.failures.isEmpty)
        #expect(!state.hasSucceeded)
    }

    @Test func anOlderCheckLandingLateIsIgnored() {
        var state = SyncState()
        let first = state.beginCheck()
        let second = state.beginCheck()
        state.accountRead(.noAccount, generation: second)
        state.accountRead(.available, generation: first)
        #expect(state.account == .noAccount)
        state.accountCheckFailed(generation: first)
        #expect(state.account == .noAccount)
    }

    @Test func aCheckBegunBeforeAnAccountChangeIsIgnored() {
        var state = SyncState()
        let before = state.beginCheck()
        state.accountChanged()
        state.accountRead(.available, generation: before)
        #expect(state.account == .checking)
    }

    /// The account changed while the app wasn't watching (in the background).
    @Test func anAnswerNamingAnotherAccountStateStartsOver() {
        var state = SyncState()
        state.accountRead(.available, generation: state.beginCheck())
        state.record(.import, error: nil)
        state.record(.export, error: .storageFull)
        state.accountRead(.noAccount, generation: state.beginCheck())
        #expect(state.failures.isEmpty)
        #expect(!state.hasSucceeded)
        #expect(state.account == .noAccount)
    }

    @Test func theSameAnswerAgainKeepsWhatWasRecorded() {
        var state = SyncState()
        state.accountRead(.available, generation: state.beginCheck())
        state.record(.import, error: nil)
        state.record(.export, error: .storageFull)
        state.accountRead(.available, generation: state.beginCheck())
        #expect(state.failures.worst?.problem == .storageFull)
        #expect(state.hasSucceeded)
    }

    /// Events come as the store opens, before the first answer: they're this
    /// account's. A failed check names no account state.
    @Test func theFirstAnswerAndAFailedCheckKeepWhatWasRecorded() {
        var state = SyncState()
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        state.accountCheckFailed(generation: state.beginCheck())
        state.accountRead(.available, generation: state.beginCheck())
        #expect(state.failures.worst?.problem == .storageFull)
        #expect(state.hasSucceeded)
        state.accountCheckFailed(generation: state.beginCheck())
        state.accountRead(.available, generation: state.beginCheck())
        #expect(state.failures.worst?.problem == .storageFull)
    }

    // Value: protects=an answer of couldNotDetermine (a read that worked) keeps the recorded failures; fails_when=accountRead stops excluding couldNotDetermine;
    // why_new=only accountCheckFailed (a thrown read) is tested; seam=none; no_claim=what Settings shows meanwhile (anUnreadAccountCouldntBeChecked)
    @Test func anUndeterminedAnswerKeepsWhatWasRecorded() {
        var state = SyncState()
        state.accountRead(.available, generation: state.beginCheck())
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        state.accountRead(.couldNotDetermine, generation: state.beginCheck())
        #expect(state.account == .couldNotDetermine)
        state.accountRead(.available, generation: state.beginCheck())
        #expect(state.failures.worst?.problem == .storageFull)
        #expect(state.hasSucceeded)
    }

    // Value: protects=signing in while the app runs keeps the new account's events that land before its check answers; fails_when=accountChanged keeps the old answer to compare;
    // why_new=anAccountChangeStartsOver stops at the change, before any new event; seam=none; no_claim=how fast accountStatus answers on a device
    @Test func eventsAfterAWatchedAccountChangeSurviveItsAnswer() {
        var state = SyncState()
        state.accountRead(.noAccount, generation: state.beginCheck())
        state.accountChanged()
        let check = state.beginCheck()
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        state.accountRead(.available, generation: check)
        #expect(state.failures.worst?.problem == .storageFull)
        #expect(state.hasSucceeded)
    }

    // Value: protects=a sign-in failure from before the account change clears once any sync works; fails_when=a success clears notAuthenticated only under its own kind;
    // why_new=the change no longer starts over on its first answer, so a late failure stays; seam=none; no_claim=how late a signed-out event can finish
    @Test func aLateSignInFailureClearsWhenSyncWorks() {
        var state = SyncState()
        state.accountRead(.noAccount, generation: state.beginCheck())
        state.accountChanged()
        let check = state.beginCheck()
        state.record(.export, error: .notAuthenticated)
        state.accountRead(.available, generation: check)
        state.record(.import, error: nil)
        #expect(state.failures.worst == nil)
        #expect(state.hasSucceeded)
    }

    // Value: protects=an account that is briefly unavailable and back is the same account, so Storage Full stays; fails_when=temporarilyUnavailable counts as an account state;
    // why_new=anAnswerNamingAnotherAccountStateStartsOver covers a real change only; seam=none; no_claim=whether iCloud reports this round trip on a device
    @Test func aBrieflyUnavailableAccountKeepsWhatWasRecorded() {
        var state = SyncState()
        state.accountRead(.available, generation: state.beginCheck())
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        state.accountRead(.temporarilyUnavailable, generation: state.beginCheck())
        #expect(state.account == .temporarilyUnavailable)
        state.accountRead(.available, generation: state.beginCheck())
        #expect(state.failures.worst?.problem == .storageFull)
        #expect(state.hasSucceeded)
    }

    // MARK: Status

    nonisolated static let signOut = "Signing out of iCloud removes the synced data from this device. What reached iCloud stays there and comes back when you sign in again with the same Apple Account."
    nonisolated static let loss = "Changes that haven't reached iCloud yet would be lost."
    nonisolated static let saved = "Your changes are saved on this device."
    nonisolated static let platforms: [SyncStatus.Platform] = [.iOS, .macOS]

    /// A build that syncs, the account answered, then these events in order.
    private func status(
        _ account: SyncAccount = .available, events: [(SyncEventKind, SyncProblem?)] = [(.setup, nil)],
        platform: SyncStatus.Platform = .iOS, syncs: Bool = true, keyValueStoreReasons: [Int?] = []
    ) -> SyncStatus {
        var state = SyncState()
        if account != .checking { state.accountRead(account, generation: state.beginCheck()) }
        for (kind, problem) in events { state.record(kind, error: problem) }
        for reason in keyValueStoreReasons { state.keyValueStoreChanged(reason: reason) }
        return SyncStatus(syncs: syncs, state: state, platform: platform)
    }

    @Test(arguments: platforms)
    func aBuildThatDoesntSyncIsOffWhateverElseHolds(platform: SyncStatus.Platform) {
        let status = status(.noAccount, events: [(.export, .storageFull)], platform: platform, syncs: false)
        #expect(status.value == "Off")
        #expect(status.explanation == "This build keeps its data on this device and doesn't sync.")
        #expect(!status.isError)
        #expect(status.footer.isEmpty)
        #expect(!status.showsSettingsButton)
    }

    /// No line, no footer: plain secondary text until the account answers.
    @Test(arguments: platforms)
    func beforeTheAccountAnswersItsChecking(platform: SyncStatus.Platform) {
        let status = status(.checking, events: [], platform: platform)
        #expect(status.value == "Checking…")
        #expect(status.explanation == nil)
        #expect(status.footer.isEmpty)
        #expect(!status.isError)
        #expect(!status.showsSettingsButton)
    }

    @Test func noAccountIsICloudOffWithTheWayToTurnItOn() {
        let ios = status(.noAccount, platform: .iOS)
        let mac = status(.noAccount, platform: .macOS)
        let lead = "This device isn't signed in to iCloud, or iCloud is off for Daily Planner. New changes stay on this device, and so do the evening session's start time and the planning day. What was synced before is still in iCloud and comes back when iCloud is on again with the same Apple Account."
        #expect(ios.value == "iCloud Off")
        #expect(ios.explanation == lead + " To turn it on, open the Settings app and sign in at the top, or tap your name, then iCloud.")
        #expect(!ios.showsSettingsButton)
        #expect(mac.explanation == lead)
        #expect(mac.showsSettingsButton)
        for status in [ios, mac] {
            #expect(!status.isError)
            // Nothing synced is on the device to lose.
            #expect(status.footer.isEmpty)
        }
    }

    @Test(arguments: platforms)
    func restrictedSaysWhatBlocksIt(platform: SyncStatus.Platform) {
        let status = status(.restricted, platform: platform)
        #expect(status.value == "Restricted")
        #expect(status.explanation == "Screen Time or a device profile blocks iCloud for Daily Planner. Your data stays on this device, the evening session's start time and planning day included.")
        #expect(!status.isError)
        #expect(status.footer.isEmpty)
        #expect(!status.showsSettingsButton)
    }

    private static let signIn = "iCloud needs you to confirm your Apple Account before sync continues. Your changes, the evening session's start time and the planning day included, are saved on this device."

    /// From the account check, or from a failed event.
    @Test func anAccountToConfirmIsSignInNeeded() {
        let fromAccount = [status(.temporarilyUnavailable, platform: .iOS), status(.temporarilyUnavailable, platform: .macOS)]
        let fromEvent = [
            status(events: [(.setup, nil), (.import, .notAuthenticated)], platform: .iOS),
            status(events: [(.setup, nil), (.import, .notAuthenticated)], platform: .macOS),
        ]
        for pair in [fromAccount, fromEvent] {
            let (ios, mac) = (pair[0], pair[1])
            #expect(ios.value == "Sign-In Needed")
            #expect(ios.explanation == Self.signIn + " Open the Settings app and tap your name.")
            #expect(!ios.showsSettingsButton)
            #expect(mac.explanation == Self.signIn)
            #expect(mac.showsSettingsButton)
            for status in pair {
                #expect(status.isError)
                #expect(status.footer == [Self.signOut, Self.loss])
            }
        }
    }

    @Test(arguments: platforms)
    func anUnreadAccountCouldntBeChecked(platform: SyncStatus.Platform) {
        let status = status(.couldNotDetermine, platform: platform)
        #expect(status.value == "Couldn't Check")
        #expect(status.explanation == "Your iCloud account couldn't be read. Daily Planner checks again when it next opens.")
        #expect(!status.isError)
        #expect(status.footer.isEmpty)
        #expect(!status.showsSettingsButton)
    }

    /// A setup that hit the quota keeps the storage row too.
    @Test(arguments: [SyncEventKind.export, .setup])
    func aFullICloudIsStorageFull(kind: SyncEventKind) {
        let ios = status(events: [(.setup, nil), (kind, .storageFull)], platform: .iOS)
        let mac = status(events: [(.setup, nil), (kind, .storageFull)], platform: .macOS)
        let lead = "Changes made since your iCloud storage filled up stay on this device until there's room. Free up space or upgrade iCloud storage."
        #expect(ios.value == "iCloud Storage Full")
        #expect(ios.explanation == lead + " In the Settings app, tap your name, then iCloud.")
        #expect(!ios.showsSettingsButton)
        #expect(mac.explanation == lead)
        #expect(mac.showsSettingsButton)
        for status in [ios, mac] {
            #expect(status.isError)
            #expect(status.footer == [Self.signOut, Self.loss])
        }
    }

    // Value: protects=an export failing with a named code shows no storage hint or Mac button; fails_when=the hint keys on kind == .export alone, not unexplained;
    // why_new=export .other was only checked for its value; seam=none; no_claim=the unexplained export's hint (anUnexplainedExportAddsTheStorageHint)
    @Test(arguments: platforms, [SyncEventKind.import, .export])
    func aFailedSyncNamesItsCodeAndRetries(platform: SyncStatus.Platform, kind: SyncEventKind) {
        let status = status(events: [(.setup, nil), (kind, .other(domain: CKErrorDomain, code: 15))], platform: platform)
        #expect(status.value == "Not Syncing")
        #expect(status.explanation == "The last sync failed (error CKErrorDomain 15). Daily Planner tries again with the next change. \(Self.saved)")
        #expect(status.isError)
        #expect(status.footer == [Self.signOut, Self.loss])
        #expect(!status.showsSettingsButton)
    }

    /// Often a full iCloud, by forum reports, but nothing says so.
    @Test func anUnexplainedExportAddsTheStorageHint() {
        let ios = status(events: [(.setup, nil), (.export, .unexplained)], platform: .iOS)
        let mac = status(events: [(.setup, nil), (.export, .unexplained)], platform: .macOS)
        let lead = "The last sync failed (error CKErrorDomain 2). Daily Planner tries again with the next change. \(Self.saved) If your iCloud storage is full, free up space or upgrade it."
        #expect(ios.value == "Not Syncing")
        #expect(ios.explanation == lead + " In the Settings app, tap your name, then iCloud.")
        #expect(!ios.showsSettingsButton)
        #expect(mac.explanation == lead)
        #expect(mac.showsSettingsButton)
        for status in [ios, mac] {
            #expect(status.isError)
            #expect(status.footer == [Self.signOut, Self.loss])
        }
    }

    @Test(arguments: platforms)
    func anUnexplainedImportIsAPlainFailure(platform: SyncStatus.Platform) {
        let status = status(events: [(.setup, nil), (.import, .unexplained)], platform: platform)
        #expect(status.explanation == "The last sync failed (error CKErrorDomain 2). Daily Planner tries again with the next change. \(Self.saved)")
        #expect(!status.showsSettingsButton)
    }

    /// Setup isn't known to retry, so the line says how to start it again.
    @Test(arguments: [SyncProblem.other(domain: NSCocoaErrorDomain, code: 134_400), .unexplained])
    func aFailedSetupAsksForARelaunch(problem: SyncProblem) {
        let status = status(events: [(.setup, problem)])
        let code = problem == .unexplained ? "CKErrorDomain 2" : "NSCocoaErrorDomain 134400"
        #expect(status.value == "Not Syncing")
        #expect(status.explanation == "Sync couldn't start (error \(code)). Quit and reopen Daily Planner to try again. \(Self.saved)")
        #expect(status.isError)
        #expect(status.footer == [Self.signOut, Self.loss])
        #expect(!status.showsSettingsButton)
    }

    /// Neither promises a retry: nothing says one comes.
    @Test(arguments: [
        (SyncProblem.offline, "Waiting for Network", "This device seems to be offline."),
        (.busy, "iCloud Busy", "iCloud asked Daily Planner to wait."),
    ])
    func offlineAndBusyArentErrors(problem: SyncProblem, value: String, lead: String) {
        for kind in [SyncEventKind.setup, .import, .export] {
            for platform in Self.platforms {
                let status = status(events: [(kind, problem)], platform: platform)
                #expect(status.value == value)
                #expect(status.explanation == "\(lead) \(Self.saved)")
                #expect(!status.isError)
                #expect(status.footer == [Self.signOut, Self.loss])
                #expect(!status.showsSettingsButton)
            }
        }
    }

    @Test(arguments: platforms)
    func syncingIsOn(platform: SyncStatus.Platform) {
        let status = status(events: [(.import, nil)], platform: platform)
        #expect(status.value == "On")
        #expect(status.explanation == "Your plans, tasks and goals sync to your devices signed in to the same Apple Account.")
        #expect(!status.isError)
        #expect(status.footer == [Self.signOut])
        #expect(!status.showsSettingsButton)
    }

    /// "On" needs proof: until an event works it's checking, with the note,
    /// since an account is signed in.
    @Test func availableButNothingWorkedYetIsChecking() {
        let status = status(events: [])
        #expect(status.value == "Checking…")
        #expect(status.explanation == nil)
        #expect(!status.isError)
        #expect(status.footer == [Self.signOut])
    }

    @Test func aFailureBeatsChecking() {
        #expect(status(events: [(.export, .other(domain: CKErrorDomain, code: 15))]).value == "Not Syncing")
        #expect(status(events: [(.import, .offline)]).value == "Waiting for Network")
    }

    /// The account's own state is the cause; its events only follow from it.
    // Value: protects=an unavailable or unread account outranks a kept Storage Full in Settings; fails_when=the failures are checked before non-definite account states;
    // why_new=only noAccount and restricted rows; state keeps Storage Full through these answers now; seam=none; no_claim=what iCloud reports on a device
    @Test func theAccountBeatsRecordedFailures() {
        #expect(status(.noAccount, events: [(.export, .storageFull)]).value == "iCloud Off")
        #expect(status(.restricted, events: [(.export, .notAuthenticated)]).value == "Restricted")
        #expect(status(.temporarilyUnavailable, events: [(.setup, nil), (.export, .storageFull)]).value == "Sign-In Needed")
        #expect(status(.couldNotDetermine, events: [(.setup, nil), (.export, .storageFull)]).value == "Couldn't Check")
    }

    @Test func storageFullBeatsSignIn() {
        let status = status(events: [(.import, .notAuthenticated), (.export, .storageFull)])
        #expect(status.value == "iCloud Storage Full")
    }

    // MARK: The key-value store

    private static let quota = NSUbiquitousKeyValueStoreQuotaViolationChange

    @Test func aQuotaViolationMarksTheSettingsNotSyncing() {
        var state = SyncState()
        #expect(!state.settingsQuotaExceeded)
        state.keyValueStoreChanged(reason: Self.quota)
        #expect(state.settingsQuotaExceeded)
    }

    /// Server (0) and initial (1) say nothing is wrong; a missing or unknown
    /// reason says nothing at all.
    @Test(arguments: [
        NSUbiquitousKeyValueStoreServerChange, NSUbiquitousKeyValueStoreInitialSyncChange, nil, 99,
    ] as [Int?])
    func anyOtherReasonLeavesItUnchanged(reason: Int?) {
        var fine = SyncState()
        fine.keyValueStoreChanged(reason: reason)
        #expect(!fine.settingsQuotaExceeded)
        #expect(fine == SyncState())

        var over = SyncState()
        over.keyValueStoreChanged(reason: Self.quota)
        over.keyValueStoreChanged(reason: reason)
        #expect(over.settingsQuotaExceeded)
    }

    /// The quota belongs to the iCloud account: another account starts with
    /// an empty one, so a violation reported under the old account is no
    /// longer true, and a new one sets it again.
    @Test func anAccountChangeOfTheKeyValueStoreClearsTheQuotaFlag() {
        var state = SyncState()
        state.keyValueStoreChanged(reason: Self.quota)
        state.keyValueStoreChanged(reason: NSUbiquitousKeyValueStoreAccountChange)
        #expect(!state.settingsQuotaExceeded)
        #expect(state == SyncState())

        state.keyValueStoreChanged(reason: Self.quota)
        #expect(state.settingsQuotaExceeded)
    }

    /// Nothing reports the quota clearing, so only the key-value store's own
    /// account change or a relaunch does: not the account's answers, nor the
    /// CloudKit events.
    @Test func theQuotaFlagSurvivesAccountAnswersAndEvents() {
        var state = SyncState()
        state.keyValueStoreChanged(reason: Self.quota)
        state.accountChanged()
        state.accountRead(.noAccount, generation: state.beginCheck())
        state.accountRead(.available, user: "me", generation: state.beginCheck())
        state.accountRead(.available, user: "someone else", generation: state.beginCheck())
        state.record(.export, error: .storageFull)
        state.record(.export, error: nil)
        #expect(state.settingsQuotaExceeded)
    }

    private static let settingsNoteExplanation = "iCloud has no more room for Daily Planner's settings, so the evening session's start time and the planning day don't reach your other devices. They're saved on this device."

    @Test(arguments: platforms)
    func theSettingsNoteNamesWhatWontSync(platform: SyncStatus.Platform) {
        let note = status(platform: platform, keyValueStoreReasons: [Self.quota]).settingsNote
        #expect(note?.value == "Not Syncing")
        #expect(note?.explanation == Self.settingsNoteExplanation)
    }

    @Test(arguments: [
        SyncAccount.checking, .noAccount, .restricted, .temporarilyUnavailable, .couldNotDetermine,
    ])
    func noNoteWhenTheAccountItselfIsTheCause(account: SyncAccount) {
        #expect(status(account, keyValueStoreReasons: [Self.quota]).settingsNote == nil)
    }

    @Test func noNoteInABuildThatDoesntSyncOrWhenAllIsFine() {
        #expect(status(syncs: false, keyValueStoreReasons: [Self.quota]).settingsNote == nil)
        #expect(status(events: [(.setup, nil), (.import, nil)]).settingsNote == nil)
        #expect(status(keyValueStoreReasons: [0, 1, 3, nil, 99]).settingsNote == nil)
    }

    /// The note is a row of its own: the Status row reads as it did.
    @Test(arguments: [
        [(SyncEventKind.setup, SyncProblem?.none), (.import, nil)],
        [(.setup, nil), (.export, .storageFull)],
        [(.setup, nil), (.import, .notAuthenticated)],
        [],
    ] as [[(SyncEventKind, SyncProblem?)]])
    func theNoteLeavesTheStatusRowAlone(events: [(SyncEventKind, SyncProblem?)]) {
        for platform in Self.platforms {
            let without = status(events: events, platform: platform)
            let with = status(events: events, platform: platform, keyValueStoreReasons: [Self.quota])
            #expect(with.value == without.value)
            #expect(with.explanation == without.explanation)
            #expect(with.footer == without.footer)
            #expect(with.isError == without.isError)
            #expect(with.showsSettingsButton == without.showsSettingsButton)
            #expect(with.settingsNote != nil)
        }
    }

    // MARK: A store that isn't open

    /// Nothing syncs until the store opens, so "Checking…" would never end
    /// and "On" would be wrong, whatever the account.
    @Test(arguments: [SyncAccount.checking, .available, .noAccount, .couldNotDetermine])
    func aClosedStoreIsNotSyncing(account: SyncAccount) {
        for platform in Self.platforms {
            let status = SyncStatus(syncs: true, state: state(account), platform: platform, storeIsOpen: false)
            #expect(status.value == "Not Syncing")
            #expect(status.explanation == "Sync starts again once Daily Planner can open your data.")
            #expect(status.isError)
            #expect(status.footer.isEmpty)
            #expect(!status.showsSettingsButton)
        }
    }

    @Test func aBuildThatDoesntSyncStaysOffWhileTheStoreIsClosed() {
        let status = SyncStatus(syncs: false, state: SyncState(), platform: .macOS, storeIsOpen: false)
        #expect(status == SyncStatus(syncs: false, state: SyncState(), platform: .macOS))
    }

    private func state(_ account: SyncAccount) -> SyncState {
        var state = SyncState()
        guard account != .checking else { return state }
        let check = state.beginCheck()
        state.accountRead(account, generation: check)
        return state
    }
}
