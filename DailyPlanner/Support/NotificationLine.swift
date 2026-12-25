import Foundation
@preconcurrency import UserNotifications

/// The notification service's calls that can hold the calling thread, and the
/// read that has to keep its place among them. The system's notification
/// center has them all under these names; the hostless tests bring their own.
nonisolated protocol NotificationService: Sendable {
    func add(_ request: UNNotificationRequest, withCompletionHandler completionHandler: (@Sendable ((any Error)?) -> Void)?)
    func getPendingNotificationRequests(completionHandler: @escaping @Sendable ([UNNotificationRequest]) -> Void)
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
    func removeDeliveredNotifications(withIdentifiers identifiers: [String])
    func setNotificationCategories(_ categories: Set<UNNotificationCategory>)
}

/// Calls the notification service off the main thread, in the order the app
/// made the calls.
///
/// On iOS 27.2 removing pending requests holds the calling thread until the
/// service answers, which it may never do: on the main thread that froze the
/// app when Plan opened. The framework makes that call on a queue of its own,
/// and an add, removing delivered ones and setting the categories wait for
/// that queue, so none of them may run on the main thread. A dispatch queue
/// and not an actor, since a blocked call would hold one of the few threads
/// all tasks share.
///
/// One queue for all of them: a removal still waiting when a snooze is set
/// runs before its add, never after it.
final class NotificationLine {
    /// A point in the order of the calls, for a removal decided then and made
    /// later.
    struct Moment {
        fileprivate let adds: Int
    }

    private let service: any NotificationService
    private let queue = DispatchQueue(label: "de.lucaveh.DailyPlanner.notifications", qos: .userInitiated)
    private var adds = 0
    /// Which add was the last for each identifier.
    private var lastAdd: [String: Int] = [:]

    init(service: any NotificationService) {
        self.service = service
    }

    var now: Moment { Moment(adds: adds) }

    /// Returns when the service has the request, with the moment of the call.
    @discardableResult
    func add(_ request: UNNotificationRequest) async throws -> Moment {
        adds += 1
        lastAdd[request.identifier] = adds
        let moment = now
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            queue.async { [service] in
                service.add(request) { error in
                    if let error { continuation.resume(throwing: error) } else { continuation.resume() }
                }
            }
        }
        return moment
    }

    /// What is pending once every call made before this one is through.
    func pending() async -> [PendingEveningReminder] {
        await withCheckedContinuation { continuation in
            queue.async { [service] in
                service.getPendingNotificationRequests { continuation.resume(returning: $0.map(PendingEveningReminder.init)) }
            }
        }
    }

    /// `decidedAt`: when what led to the removal was known, if that wasn't
    /// just now. A request added since then is a newer one under the same
    /// identifier, and stays.
    func removePending(_ identifiers: [String], decidedAt moment: Moment? = nil) {
        let known = (moment ?? now).adds
        let removed = identifiers.filter { lastAdd[$0, default: 0] <= known }
        guard !removed.isEmpty else { return }
        queue.async { [service] in service.removePendingNotificationRequests(withIdentifiers: removed) }
    }

    func removeDelivered(_ identifiers: [String]) {
        queue.async { [service] in service.removeDeliveredNotifications(withIdentifiers: identifiers) }
    }

    func setCategories(_ categories: Set<UNNotificationCategory>) {
        queue.async { [service] in service.setNotificationCategories(categories) }
    }

    /// Returns once every call made before this one is through.
    func finished() async {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume() }
        }
    }
}
