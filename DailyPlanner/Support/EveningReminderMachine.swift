import Foundation

/// What the evening reminder's permission request, status reads and
/// scheduling passes do to each other, as a pure reducer, so the hostless
/// tests reach the bug-prone part: calls that overlap and answers that arrive
/// late. `EveningReminder` runs the effects against the notification center
/// and feeds the results back as events.
///
/// Three things run independently. A permission request can sit unanswered
/// on the Mac (the prompt is a banner) while Starts is edited and a pass
/// runs, so `request` and `schedule` are separate states: a scheduling
/// outcome never clears an asking or failed request, and a status read never
/// clears a scheduling failure.
nonisolated struct EveningReminderMachine: Equatable, Sendable {
    /// What `requestAuthorization` last did.
    enum RequestState: Equatable, Sendable {
        case idle
        /// The prompt is up (the Mac's stays up until answered).
        case requesting
        case turnOnFailed(TurnOnFailure)
    }

    enum TurnOnFailure: Equatable, Sendable {
        /// `UNError.notificationsNotAllowed`: the system won't let this build
        /// ask (an unsigned or scratch build on the Mac).
        case notAllowedForBuild
        case other(domain: String, code: Int)
    }

    /// What the last scheduling pass did.
    enum ScheduleState: Equatable, Sendable {
        case ok
        /// `add(_:)` threw, so no request is pending.
        case scheduleFailed(domain: String, code: Int)
    }

    enum RequestResult: Equatable, Sendable {
        case granted
        case denied
        case failed(TurnOnFailure)
    }

    struct ReconcileFailure: Equatable, Sendable {
        let domain: String
        let code: Int
    }

    enum Event: Equatable, Sendable {
        /// The reminder toggle went on.
        case turnOnTapped
        /// The reminder toggle went off.
        case turnOffTapped
        /// `requestAuthorization` answered or threw. `generation` is the one
        /// the `request` effect carried.
        case requestFinished(generation: Int, result: RequestResult)
        /// A status read started; reads are numbered in the order they start.
        case readStarted(id: Int)
        /// `delivery` is how the system would show the reminder; it drives no
        /// effects, only Settings' line.
        case statusRead(id: Int, access: NotificationAccess, delivery: NotificationDelivery = .normal)
        /// Something changed what should be scheduled: a Starts edit, an
        /// activation, the toggle.
        case reconcileWanted
        /// A pass ended. `error` is the failed `add(_:)`, if any.
        case reconcileFinished(error: ReconcileFailure?)
    }

    enum Effect: Equatable, Sendable {
        /// Ask the system for permission, then send `requestFinished` with
        /// this generation.
        case request(generation: Int)
        /// Write the stored choice.
        case store(isOn: Bool)
        /// Run one scheduling pass: read the stored keys now, add or remove
        /// the weekday requests (one per chosen day), then send
        /// `reconcileFinished`.
        case reconcile
        case log(String)
    }

    private(set) var access: NotificationAccess = .checking
    private(set) var request: RequestState = .idle
    private(set) var schedule: ScheduleState = .ok
    /// What the latest accepted read saw: kept here so a stale read can't
    /// overwrite it, by the same ordering as `access`.
    private(set) var delivery: NotificationDelivery = .normal

    /// Bumped only by an abandon, so an abandoned request's late answer can
    /// tell it isn't the current one.
    private var generation = 0
    /// The latest status read started, and the latest one a finished request
    /// has overtaken: a read is applied only if it's the newest and started
    /// after the last request finished.
    private var latestRead = 0
    private var staleThroughRead = 0
    /// One pass at a time; `rerun` marks another wanted while one is running.
    private var isReconciling = false
    private var rerun = false

    init() {}

    /// A machine in a given state, for previews and tests.
    init(
        access: NotificationAccess, request: RequestState = .idle, schedule: ScheduleState = .ok,
        delivery: NotificationDelivery = .normal
    ) {
        self.access = access
        self.request = request
        self.schedule = schedule
        self.delivery = delivery
    }

    mutating func handle(_ event: Event) -> [Effect] {
        var effects: [Effect] = []
        switch event {
        case .turnOnTapped:
            turnOn(&effects)
        case .turnOffTapped:
            // The Mac's unanswered prompt: turning off is the way out. Its
            // late answer only updates access (see `requestFinished`).
            if request == .requesting {
                request = .idle
                generation += 1
            }
            effects.append(.store(isOn: false))
            wantReconcile(&effects)
        case .requestFinished(let finishedGeneration, let result):
            requestFinished(generation: finishedGeneration, result: result, &effects)
        case .readStarted(let id):
            latestRead = max(latestRead, id)
        case .statusRead(let id, let read, let delivery):
            statusRead(id: id, access: read, delivery: delivery, &effects)
        case .reconcileWanted:
            wantReconcile(&effects)
        case .reconcileFinished(let error):
            reconcileFinished(error: error, &effects)
        }
        return effects
    }

    // MARK: Turning on

    private mutating func turnOn(_ effects: inout [Effect]) {
        switch access {
        case .checking:
            // The settings aren't read yet; the toggle is disabled then.
            return
        case .notDetermined:
            // A second tap while the prompt is up waits for it instead of
            // asking twice.
            guard request != .requesting else { return }
            request = .requesting
            effects.append(.request(generation: generation))
        case .granted, .denied:
            // Denied still stores the choice: it shows as Blocked, and the
            // reminder comes back when notifications do. The system won't
            // prompt again.
            effects.append(.store(isOn: true))
            wantReconcile(&effects)
        }
    }

    /// A grant that lands before any read saw it: the stored delivery is from
    /// before (a denied read sees every setting off), so it says nothing until
    /// the next read. Allow starts no read of its own on the Mac.
    private mutating func dropDeliveryNotSeenGranted() {
        if access != .granted { delivery = .normal }
    }

    private mutating func requestFinished(generation finished: Int, result: RequestResult, _ effects: inout [Effect]) {
        // Reads that started before now may describe the world before the
        // answer.
        staleThroughRead = latestRead

        guard finished == generation else {
            // Abandoned: the answer still tells us what the system allows, but
            // it never writes the stored choice, so a late Allow can't turn
            // the reminder back on over your Off.
            switch result {
            case .granted:
                dropDeliveryNotSeenGranted()
                setAccess(.granted, &effects)
                wantReconcile(&effects)
            case .denied:
                setAccess(.denied, &effects)
                wantReconcile(&effects)
            case .failed:
                break
            }
            return
        }
        // Already settled by a status read that saw the grant first (on iOS
        // the alert's dismissal reactivates the app, and that read can land
        // before this completion).
        guard request == .requesting else { return }

        switch result {
        case .granted:
            dropDeliveryNotSeenGranted()
            access = .granted
            request = .idle
            effects.append(.store(isOn: true))
            wantReconcile(&effects)
        case .denied:
            // Don't Allow leaves the toggle off.
            access = .denied
            request = .idle
            wantReconcile(&effects)
        case .failed(let failure):
            request = .turnOnFailed(failure)
        }
    }

    // MARK: Status reads

    private mutating func statusRead(
        id: Int, access read: NotificationAccess, delivery: NotificationDelivery, _ effects: inout [Effect]
    ) {
        // An older read landing after a newer one (the first read and an
        // activation's overlap) must not undo what the newer one saw, and one
        // from before a request finished is out of date.
        guard id == latestRead, id > staleThroughRead else { return }
        // Before the branches below, so their early returns keep it too. A
        // not-asked read says nothing: before permission every setting reads
        // not supported (hidden), and it can lag right after Allow, which
        // starts no read of its own.
        if read != .notDetermined { self.delivery = delivery }

        switch request {
        case .requesting:
            switch read {
            case .granted:
                // The grant, seen before the request's own completion.
                setAccess(.granted, &effects)
                request = .idle
                effects.append(.store(isOn: true))
                wantReconcile(&effects)
                return
            case .denied:
                setAccess(.denied, &effects)
                request = .idle
                wantReconcile(&effects)
                return
            case .notDetermined, .checking:
                // The Mac's prompt is still unanswered: stay requesting.
                break
            }
        case .turnOnFailed(.other):
            // A determined status clears a stale error. `.notAllowedForBuild`
            // stays: an unsigned Mac build may read denied, and the generic
            // line with a button to System Settings wouldn't help there.
            if read == .granted || read == .denied { request = .idle }
        case .idle, .turnOnFailed(.notAllowedForBuild):
            break
        }
        setAccess(read, &effects)
        wantReconcile(&effects)
    }

    /// Never moves `granted` back to `notDetermined`: a status read can lag
    /// right after Allow.
    private mutating func setAccess(_ new: NotificationAccess, _ effects: inout [Effect]) {
        if access == .granted, new == .notDetermined { return }
        access = new
    }

    // MARK: Scheduling passes

    private mutating func wantReconcile(_ effects: inout [Effect]) {
        guard access != .checking else {
            // The first read isn't in: nothing may be added or removed, or a
            // valid request could go. The first read asks again.
            effects.append(.log("reminder.reconcile skipped checking"))
            return
        }
        if isReconciling {
            rerun = true
        } else {
            isReconciling = true
            effects.append(.reconcile)
        }
    }

    private mutating func reconcileFinished(error: ReconcileFailure?, _ effects: inout [Effect]) {
        if rerun {
            // Another pass is wanted, and it reads the keys afresh: this
            // one's outcome (an older add failing after a newer one
            // succeeded) is ignored, the rerun decides.
            rerun = false
            effects.append(.reconcile)
            return
        }
        isReconciling = false
        if let error {
            schedule = .scheduleFailed(domain: error.domain, code: error.code)
        } else {
            schedule = .ok
        }
    }
}
