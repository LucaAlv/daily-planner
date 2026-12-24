import Foundation
import Synchronization
import Testing
@preconcurrency import UserNotifications

/// The order in which the app's calls reach the notification service, and
/// that the app doesn't wait for them.
@Suite("Notification line")
struct NotificationLineTests {
    let snooze = EveningReminderRequest.snoozeIdentifier

    func request(_ identifier: String) -> UNNotificationRequest {
        EveningReminderRequest.oneOffRequest(identifier: identifier, seconds: 60)
    }

    /// Opening Plan while the service doesn't answer: the call returns at
    /// once, and the snooze goes when the service is back.
    @Test func aRemovalDoesNotWaitForASilentService() async {
        let service = FakeNotificationService(pending: [snooze])
        let line = NotificationLine(service: service)
        service.goSilent()
        line.removePending([snooze])
        #expect(service.pending == [snooze], "the call returned only after the service had answered")
        service.answer()
        await line.finished()
        #expect(service.pending.isEmpty)
    }

    /// The other two calls the app makes without waiting: opening Plan clears
    /// the delivered reminders, and a launch sets the categories.
    @Test func clearingDeliveredAndSettingCategoriesDoNotWaitEither() async {
        let service = FakeNotificationService(delivered: ["evening-reminder-2"])
        let line = NotificationLine(service: service)
        service.goSilent()
        line.setCategories([UNNotificationCategory(identifier: "evening", actions: [], intentIdentifiers: [])])
        line.removeDelivered(["evening-reminder-2"])
        #expect(service.categories.isEmpty)
        #expect(service.delivered == ["evening-reminder-2"])
        service.answer()
        await line.finished()
        #expect(service.categories == ["evening"])
        #expect(service.delivered.isEmpty)
    }

    /// Plan was opened and left while the service doesn't answer, and then a
    /// snooze is set: the removal from opening Plan still waits, and must not
    /// take the new snooze with it.
    @Test func aSnoozeSetAfterLeavingPlanSurvives() async throws {
        let service = FakeNotificationService(pending: [snooze])
        let line = NotificationLine(service: service)
        service.goSilent()
        line.removePending([snooze])
        let adding = Task { try await line.add(request(snooze)) }
        try await Task.sleep(for: .milliseconds(100))
        #expect(service.received == ["removePending"], "the add overtook the removal")
        service.answer()
        _ = try await adding.value
        #expect(await line.pending().map(\.identifier) == [snooze])
    }

    /// Plan opened while a snooze's add still waits for the service.
    @Test func openingPlanCancelsASnoozeStillBeingAdded() async throws {
        let service = FakeNotificationService()
        let line = NotificationLine(service: service)
        service.goSilent()
        let adding = Task { try await line.add(request(snooze)) }
        try await Task.sleep(for: .milliseconds(100))
        line.removePending([snooze])
        service.answer()
        _ = try await adding.value
        #expect(await line.pending().isEmpty)
    }

    /// Snooze, open Plan, leave, snooze again, all before the service answered
    /// the first: that answer then cancels the first snooze, not the second.
    @Test func cancellingAnEarlierSnoozeKeepsALaterOne() async throws {
        let line = NotificationLine(service: FakeNotificationService())
        let first = try await line.add(request(snooze))
        try await line.add(request(snooze))
        line.removePending([snooze], decidedAt: first)
        #expect(await line.pending().map(\.identifier) == [snooze])
    }

    /// Nothing newer was added: the cancel goes through.
    @Test func cancellingTheLatestSnoozeRemovesIt() async throws {
        let line = NotificationLine(service: FakeNotificationService())
        let added = try await line.add(request(snooze))
        line.removePending([snooze], decidedAt: added)
        #expect(await line.pending().isEmpty)
    }

    /// A reconcile removes by the list it read. A snooze set since then isn't
    /// the one on the list, so it stays; the rest of the list goes.
    @Test func removingByAnOldListKeepsWhatWasAddedSince() async throws {
        let line = NotificationLine(service: FakeNotificationService(pending: ["evening-reminder-2", snooze]))
        let read = line.now
        let listed = await line.pending().map(\.identifier)
        try await line.add(request(snooze))
        line.removePending(listed, decidedAt: read)
        #expect(await line.pending().map(\.identifier) == [snooze])
    }

    @Test func aFailedAddThrowsTheServicesError() async {
        let service = FakeNotificationService(addError: UNError(.notificationsNotAllowed))
        let line = NotificationLine(service: service)
        await #expect(throws: UNError(.notificationsNotAllowed)) { try await line.add(request(snooze)) }
    }
}

/// A notification service in memory. While silent, a call that changes
/// something doesn't return, as on iOS 27.2 when the system's never starts;
/// after `patience` it goes through anyway, so a caller that waits fails its
/// test and doesn't hang it.
nonisolated final class FakeNotificationService: NotificationService {
    private struct State {
        var pending: [String]
        var delivered: [String]
        var categories: Set<String> = []
        var received: [String] = []
        var isSilent = false
    }

    private static let patience: TimeInterval = 2
    private let state: Mutex<State>
    private let answered = NSCondition()
    private let addError: UNError?

    init(pending: [String] = [], delivered: [String] = [], addError: UNError? = nil) {
        state = Mutex(State(pending: pending, delivered: delivered))
        self.addError = addError
    }

    var pending: [String] { state.withLock { $0.pending } }
    var delivered: [String] { state.withLock { $0.delivered } }
    var categories: Set<String> { state.withLock { $0.categories } }
    /// The changes asked for, in the order they arrived, answered or not.
    var received: [String] { state.withLock { $0.received } }

    func goSilent() {
        state.withLock { $0.isSilent = true }
    }

    func answer() {
        answered.withLock {
            state.withLock { $0.isSilent = false }
            answered.broadcast()
        }
    }

    private func receive(_ call: String) {
        state.withLock { $0.received.append(call) }
        let limit = Date(timeIntervalSinceNow: Self.patience)
        answered.withLock {
            while state.withLock({ $0.isSilent }), answered.wait(until: limit) {}
        }
    }

    func getPendingNotificationRequests(completionHandler: @escaping @Sendable ([UNNotificationRequest]) -> Void) {
        completionHandler(pending.map { EveningReminderRequest.oneOffRequest(identifier: $0, seconds: 60) })
    }

    func add(_ request: UNNotificationRequest, withCompletionHandler completionHandler: (@Sendable ((any Error)?) -> Void)?) {
        receive("add")
        if addError == nil {
            // As the system does: a request replaces one with its identifier.
            state.withLock { $0.pending = $0.pending.filter { $0 != request.identifier } + [request.identifier] }
        }
        completionHandler?(addError)
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        receive("removePending")
        state.withLock { $0.pending.removeAll(where: identifiers.contains) }
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        receive("removeDelivered")
        state.withLock { $0.delivered.removeAll(where: identifiers.contains) }
    }

    func setNotificationCategories(_ categories: Set<UNNotificationCategory>) {
        receive("setCategories")
        let identifiers = Set(categories.map(\.identifier))
        state.withLock { $0.categories = identifiers }
    }
}
