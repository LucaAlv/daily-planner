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

    @Test func aFailureIsRecordedUnderItsKind() {
        var failures = SyncFailures()
        failures.record(.import, error: .offline)
        #expect(failures.worst == SyncFailure(problem: .offline, kind: .import))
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

    /// Another account's full iCloud never shows for this one.
    @Test func anAccountChangeStartsOver() {
        var state = SyncState()
        state.accountRead(.available, generation: state.beginCheck())
        state.record(.setup, error: nil)
        state.record(.export, error: .storageFull)
        state.accountChanged()
        #expect(state.account == .checking)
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

    // MARK: Status

    nonisolated static let signOut = "Signing out of iCloud removes the synced data from this device. What reached iCloud stays there and comes back when you sign in again with the same Apple Account."
    nonisolated static let loss = "Changes that haven't reached iCloud yet would be lost."
    nonisolated static let saved = "Your changes are saved on this device."
    nonisolated static let platforms: [SyncStatus.Platform] = [.iOS, .macOS]

    /// A build that syncs, the account answered, then these events in order.
    private func status(
        _ account: SyncAccount = .available, events: [(SyncEventKind, SyncProblem?)] = [(.setup, nil)],
        platform: SyncStatus.Platform = .iOS, syncs: Bool = true
    ) -> SyncStatus {
        var state = SyncState()
        if account != .checking { state.accountRead(account, generation: state.beginCheck()) }
        for (kind, problem) in events { state.record(kind, error: problem) }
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
        let lead = "This device isn't signed in to iCloud, or iCloud is off for Daily Planner. New changes stay on this device. What was synced before is still in iCloud and comes back when iCloud is on again with the same Apple Account."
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
        #expect(status.explanation == "Screen Time or a device profile blocks iCloud for Daily Planner. Your data stays on this device.")
        #expect(!status.isError)
        #expect(status.footer.isEmpty)
        #expect(!status.showsSettingsButton)
    }

    private static let signIn = "iCloud needs you to confirm your Apple Account before sync continues. Your changes are saved on this device."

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

    @Test(arguments: platforms)
    func aFailedSyncNamesItsCodeAndRetries(platform: SyncStatus.Platform) {
        let status = status(events: [(.setup, nil), (.import, .other(domain: CKErrorDomain, code: 15))], platform: platform)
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
    @Test func theAccountBeatsRecordedFailures() {
        #expect(status(.noAccount, events: [(.export, .storageFull)]).value == "iCloud Off")
        #expect(status(.restricted, events: [(.export, .notAuthenticated)]).value == "Restricted")
    }

    @Test func storageFullBeatsSignIn() {
        let status = status(events: [(.import, .notAuthenticated), (.export, .storageFull)])
        #expect(status.value == "iCloud Storage Full")
    }
}
