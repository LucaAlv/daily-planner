import EventKit
import Foundation
import Observation
import os

/// Whether the app may read calendar events. Anything but `.granted` shows the
/// timeline without events and never prompts again.
enum CalendarAccess: Equatable {
    enum Reason: Equatable { case denied, restricted, writeOnly }

    case notDetermined
    case granted
    case unavailable(Reason)

    /// Switches on `.fullAccess`, not the deprecated `.authorized` alias.
    init(_ status: EKAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .fullAccess: self = .granted
        case .writeOnly: self = .unavailable(.writeOnly)
        case .restricted: self = .unavailable(.restricted)
        case .denied: self = .unavailable(.denied)
        @unknown default: self = .unavailable(.denied)
        }
    }
}

/// Reads Apple Calendar events for the timeline, read-only.
///
/// App-lifetime like `DayClock`, and owns the one long-lived `EKEventStore`
/// Apple recommends. Access moves like this:
///
///     notDetermined ──request──▶ granted
///           │                       ▲
///           └──request──▶ unavailable
///
/// Entering `granted` resets the store once, because a store queried before
/// the first grant can keep returning nothing.
@Observable
final class CalendarEventStore {
    /// Read from the system at init, so a launch with access already granted
    /// can fetch on the first render.
    private(set) var access: CalendarAccess

    @ObservationIgnored private let store = EKEventStore()
    /// The Mac can show Today in several windows, and each asks on appear.
    @ObservationIgnored private var isRequesting = false

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Calendar")

    init() {
        access = CalendarAccess(EKEventStore.authorizationStatus(for: .event))
    }

    /// Shows the system prompt while access isn't determined; otherwise does
    /// nothing.
    func requestAccessIfNeeded() async {
        guard EKEventStore.authorizationStatus(for: .event) == .notDetermined, !isRequesting else {
            #if DEBUG
            logSpike("at launch")
            #endif
            return
        }
        isRequesting = true
        defer { isRequesting = false }
        // The completion handler runs on an arbitrary queue, so the closure must
        // not inherit the main actor. `@Sendable` keeps it nonisolated.
        let (granted, error) = await withCheckedContinuation { continuation in
            store.requestFullAccessToEvents { @Sendable granted, error in
                continuation.resume(returning: (granted, error))
            }
        }
        if let error {
            Self.logger.error("Calendar access request failed: \(error.localizedDescription, privacy: .public)")
        }
        // Trust `granted` over a status read, which can lag right after Allow.
        if granted {
            becomeGranted()
        } else {
            access = CalendarAccess(EKEventStore.authorizationStatus(for: .event))
        }
        #if DEBUG
        logSpike("after request")
        #endif
    }

    private func becomeGranted() {
        store.reset()
        access = .granted
    }

    #if DEBUG
    /// T1 permission spike: today's event and calendar counts, no titles.
    private func logSpike(_ path: String) {
        guard access == .granted else {
            Self.logger.debug("Calendar spike (\(path, privacy: .public)): access \(String(describing: self.access), privacy: .public)")
            return
        }
        let day = Calendar.current.dateInterval(of: .day, for: .now)!
        let predicate = store.predicateForEvents(withStart: day.start, end: day.end, calendars: nil)
        let events = store.events(matching: predicate).count
        let calendars = store.calendars(for: .event).count
        Self.logger.debug("Calendar spike (\(path, privacy: .public)): \(events, privacy: .public) events today in \(calendars, privacy: .public) calendars")
    }
    #endif
}
