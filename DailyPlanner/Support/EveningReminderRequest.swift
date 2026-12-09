import Foundation

/// The weekdays the evening reminder fires on, per device in `UserDefaults`
/// next to the toggle. Weekdays are `Calendar` weekday numbers, 1 (Sunday)
/// to 7 (Saturday), stored as a bitmask (bit `weekday - 1`) so `@AppStorage`
/// can hold it.
///
/// No stored value means every day, so a build from before the choice
/// existed keeps firing daily. Bits outside the seven days are ignored.
nonisolated struct EveningReminderWeekdays: Equatable, Hashable, Sendable {
    static let key = "eveningReminderWeekdays"
    static let all = EveningReminderWeekdays(rawValue: 0b111_1111)
    static let none = EveningReminderWeekdays(rawValue: 0)
    static let range = 1...7

    let rawValue: Int

    init(rawValue: Int) {
        self.rawValue = rawValue & 0b111_1111
    }

    init(_ weekdays: some Sequence<Int>) {
        self.init(rawValue: weekdays.filter(Self.range.contains).reduce(0) { $0 | 1 << ($1 - 1) })
    }

    static func stored(in defaults: UserDefaults) -> Self {
        guard defaults.object(forKey: key) != nil else { return .all }
        return Self(rawValue: defaults.integer(forKey: key))
    }

    func contains(_ weekday: Int) -> Bool {
        Self.range.contains(weekday) && rawValue & 1 << (weekday - 1) != 0
    }

    /// The chosen weekdays, Sunday first.
    var weekdays: [Int] {
        Self.range.filter(contains)
    }

    var isEmpty: Bool { rawValue == 0 }
    var isEveryDay: Bool { self == .all }

    func with(_ weekday: Int, on: Bool) -> Self {
        guard Self.range.contains(weekday) else { return self }
        let bit = 1 << (weekday - 1)
        return Self(rawValue: on ? rawValue | bit : rawValue & ~bit)
    }

    /// All seven weekdays starting on `firstWeekday` (the locale's: Monday
    /// in most of Europe, Sunday in the US), for the picker's order.
    static func ordered(firstWeekday: Int) -> [Int] {
        let first = range.contains(firstWeekday) ? firstWeekday : 1
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }
}

/// A notification the evening reminder wants scheduled, as a value, so the
/// hostless tests reach the rule for when one is wanted and what it says.
/// `EveningReminder` turns it into a `UNNotificationRequest`.
///
/// One repeating request per chosen weekday, so the reminder stays quiet on
/// the others.
nonisolated struct EveningReminderRequest: Equatable, Sendable {
    /// The single daily request of builds before weekdays could be chosen.
    /// Never added any more; a reconcile removes it when it finds it pending.
    static let legacyDailyIdentifier = "evening-reminder"
    /// The DEBUG `-eveningReminderTest` request: a one-off with the same
    /// category and text, so it never replaces a weekday one and a reconcile
    /// never removes it.
    static let testIdentifier = "evening-reminder-test"
    /// The one-off request the Snooze action adds. A snooze chosen again
    /// replaces it, so there's never more than one.
    static let snoozeIdentifier = "evening-reminder-snooze"
    /// The reminder category's one action. Not the request's identifier.
    static let snoozeActionIdentifier = "snooze"
    static let snoozeActionTitle = "Remind Me in 30 Minutes"
    /// How long a snooze waits. Fixed: there's no setting.
    static let snoozeSeconds: TimeInterval = 30 * 60
    /// Shared by all of them, so a tap on any takes the same path.
    static let category = "evening-reminder"
    /// The stored choice, per device in `UserDefaults`. `EveningReminder` is
    /// its only writer.
    static let isOnKey = "eveningReminderOn"

    static let title = "Evening Session"
    /// True wherever the tap lands: an older unreviewed day first, planning
    /// when today had no blocks, or the morning flow after a stale tap.
    static let body = "Time to look back on the day and plan ahead."

    /// The weekday request's identifier. Adding a request with an existing
    /// identifier replaces it.
    static func identifier(weekday: Int) -> String {
        "evening-reminder-weekday-\(weekday)"
    }

    /// Every identifier a reconcile owns: the seven weekday ones and the
    /// legacy daily one. Not the test one.
    static let scheduledIdentifiers: [String] =
        EveningReminderWeekdays.range.map(identifier(weekday:)) + [legacyDailyIdentifier]

    /// Everything a delivered reminder can be filed under.
    static let allIdentifiers = scheduledIdentifiers + [snoozeIdentifier, testIdentifier]

    let weekday: Int
    let hour: Int
    let minute: Int

    var identifier: String { Self.identifier(weekday: weekday) }

    /// A weekday, an hour and a minute only (no date, no time zone), so a
    /// repeating calendar trigger fires every week on that day on the
    /// device's wall clock, through DST and time zone changes.
    var dateComponents: DateComponents {
        DateComponents(hour: hour, minute: minute, weekday: weekday)
    }

    /// The requests wanted, Sunday first: one per chosen weekday, and only
    /// when the reminder is on and notifications are allowed. While
    /// `.checking` nothing is wanted, but nothing may be removed either: the
    /// caller doesn't reconcile until the first read is in.
    static func wanted(
        isOn: Bool, access: NotificationAccess, evening: EveningTime, weekdays: EveningReminderWeekdays
    ) -> [EveningReminderRequest] {
        guard isOn, access == .granted else { return [] }
        return weekdays.weekdays.map { EveningReminderRequest(weekday: $0, hour: evening.hour, minute: evening.minute) }
    }

    /// Whether a reconcile leaves a pending snooze alone: while the reminder
    /// is on and notifications are allowed, whatever the days or the start.
    /// Otherwise it removes it. It never adds one.
    static func keepsSnooze(isOn: Bool, access: NotificationAccess) -> Bool {
        isOn && access == .granted
    }
}

/// A pending notification request as the reconcile pass sees it: only what
/// decides whether it already is a wanted one.
nonisolated struct PendingEveningReminder: Equatable, Sendable {
    let identifier: String
    let repeats: Bool
    let weekday: Int?
    let hour: Int?
    let minute: Int?
    let title: String
    let body: String
    let category: String
    /// Whether it's at the Time Sensitive interruption level. One pending
    /// from a build before Time Sensitive delivery isn't, so it's replaced.
    let isTimeSensitive: Bool

    /// Whether this already is `wanted`: the same identifier, repeating on
    /// the same weekday, hour and minute, with the same text, at the Time
    /// Sensitive level.
    func matches(_ wanted: EveningReminderRequest) -> Bool {
        identifier == wanted.identifier && repeats
            && weekday == wanted.weekday && hour == wanted.hour && minute == wanted.minute
            && title == EveningReminderRequest.title && body == EveningReminderRequest.body
            && category == EveningReminderRequest.category && isTimeSensitive
    }
}

/// What one reconcile pass does to the pending requests, decided purely.
nonisolated struct EveningReminderPlan: Equatable, Sendable {
    /// Pending requests the reconcile owns that aren't wanted any more: a day
    /// turned off, everything when the reminder is off, and always the legacy
    /// daily request (the upgrade from the single-request build). A pending
    /// snooze goes too unless `keepsSnooze`; it's owned for removal only, and
    /// never added or kept here.
    let remove: [String]
    /// Wanted requests not pending as they are. Adding replaces a pending one
    /// with the same identifier, so a changed time needs no removal.
    let add: [EveningReminderRequest]
    /// Wanted requests already pending as they are. Left alone, so an
    /// activation in a trigger's second can't race its delivery.
    let kept: [EveningReminderRequest]

    /// `keepsSnooze` is `EveningReminderRequest.keepsSnooze(isOn:access:)`,
    /// required so every caller decides.
    init(wanted: [EveningReminderRequest], pending: [PendingEveningReminder], keepsSnooze: Bool) {
        let owned = Set(EveningReminderRequest.scheduledIdentifiers + (keepsSnooze ? [] : [EveningReminderRequest.snoozeIdentifier]))
        let wantedIdentifiers = Set(wanted.map(\.identifier))
        var seen = Set<String>()
        remove = pending.map(\.identifier).filter {
            owned.contains($0) && !wantedIdentifiers.contains($0) && seen.insert($0).inserted
        }
        let isPending: (EveningReminderRequest) -> Bool = { request in
            pending.contains { $0.matches(request) }
        }
        add = wanted.filter { !isPending($0) }
        kept = wanted.filter(isPending)
    }

    var changesNothing: Bool { remove.isEmpty && add.isEmpty }

    /// What the pass leaves behind once every add was tried and the ones in
    /// `failed` threw. Only a failed day is removed: an add that failed after
    /// a time change may have left that day's old request pending, and
    /// removing it keeps the state known (no reminder that day). Days kept or
    /// added in the same pass stay. The pass reports the error, so Settings
    /// doesn't say "Scheduled…".
    func outcome(failed: Set<String>) -> Outcome {
        let failedAdds = add.filter { failed.contains($0.identifier) }
        let scheduled = (kept + add.filter { !failed.contains($0.identifier) }).map(\.weekday).sorted()
        return Outcome(remove: failedAdds.map(\.identifier), scheduledWeekdays: scheduled)
    }

    struct Outcome: Equatable, Sendable {
        /// The failed days' identifiers, to remove.
        let remove: [String]
        /// The weekdays with a request pending after the pass, Sunday first.
        let scheduledWeekdays: [Int]
    }
}

/// What a response to a delivered reminder asks for, decided purely.
/// `defaultAction` is `UNNotificationDefaultActionIdentifier`, passed in by
/// the service so this file stays free of UserNotifications.
nonisolated enum EveningReminderResponse: Equatable, Sendable {
    /// A tap on the reminder: open the evening session.
    case openSession
    /// "Remind Me in 30 Minutes": add the one-off snooze.
    case snooze
    /// Another category, the dismiss action, or an action we don't know.
    case ignore

    init(category: String, action: String, defaultAction: String) {
        guard category == EveningReminderRequest.category else {
            self = .ignore
            return
        }
        switch action {
        case defaultAction: self = .openSession
        case EveningReminderRequest.snoozeActionIdentifier: self = .snooze
        default: self = .ignore
        }
    }
}
