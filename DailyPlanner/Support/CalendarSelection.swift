import Foundation

/// A calendar reduced to what Settings and the selection need. The app builds
/// it from `EKCalendar`; tests and `-seedEvents` build it by hand.
nonisolated struct CalendarInfo: Equatable, Sendable, Identifiable {
    enum Kind: Equatable, Sendable {
        /// Contacts' birthdays: hidden unless chosen.
        case birthday
        /// Subscribed, such as holidays.
        case subscription
        case other
    }

    /// `EKCalendar.calendarIdentifier`: per device, and new after a full resync.
    let id: String
    let title: String
    let color: CalendarEvent.RGB?
    /// The account (`EKSource.sourceIdentifier`) it belongs to. Two accounts
    /// can share a title, such as two Exchange accounts.
    let accountID: String
    /// The account's title, such as "iCloud" or "On My Mac"; may be empty.
    let accountTitle: String
    let kind: Kind
}

/// Which calendars Today shows.
///
/// Only explicit choices are stored. A calendar without one follows the
/// default rule: shown, unless it's a birthday calendar. A choice is stored
/// even when it equals the default, so a later change of default never flips a
/// calendar the user chose. Choices for calendars that no longer exist are
/// kept: an account switched off and on again keeps them if its identifiers
/// survive.
///
/// Per device in `UserDefaults`, since calendar identifiers come from each
/// device's calendar database (Decision D1).
nonisolated struct CalendarSelection: Equatable, Sendable {
    static let defaultsKey = "calendarSelection"

    /// Calendar identifier to shown.
    private(set) var choices: [String: Bool]

    init(choices: [String: Bool] = [:]) {
        self.choices = choices
    }

    /// Reads the stored value. Anything that isn't a dictionary reads as no
    /// choices, and entries that aren't `Bool` are dropped, so those calendars
    /// follow the default rule.
    init(stored: Any?) {
        guard let dictionary = stored as? [String: Any] else {
            self.init()
            return
        }
        self.init(choices: dictionary.compactMapValues { $0 as? Bool })
    }

    /// What `init(stored:)` reads back.
    var stored: [String: Bool] { choices }

    func isShown(_ calendar: CalendarInfo) -> Bool {
        isShown(id: calendar.id, kind: calendar.kind)
    }

    /// For the fetch, which has only the identifier and type at hand.
    func isShown(id: String, kind: CalendarInfo.Kind) -> Bool {
        choices[id] ?? (kind != .birthday)
    }

    mutating func setShown(_ shown: Bool, for calendarID: String) {
        choices[calendarID] = shown
    }

    /// The shown calendars, in their order. Empty when all are hidden.
    func shown(_ calendars: [CalendarInfo]) -> [CalendarInfo] {
        calendars.filter(isShown)
    }

    /// Whether an event from `calendarID` shows. An event without a calendar
    /// (built by hand) and one from a calendar not in the list follow the
    /// default rule for an ordinary calendar.
    func isShown(calendarID: String?, in calendars: [CalendarInfo]) -> Bool {
        guard let calendarID else { return true }
        if let calendar = calendars.first(where: { $0.id == calendarID }) { return isShown(calendar) }
        return choices[calendarID] ?? true
    }
}

/// Calendars grouped for Settings: accounts by title, then calendars by title
/// within each. Calendar.app's own order isn't exposed.
nonisolated struct CalendarList: Equatable, Sendable {
    struct Section: Equatable, Sendable, Identifiable {
        let accountID: String
        let accountTitle: String
        let calendars: [CalendarInfo]

        var id: String { accountID }
    }

    let sections: [Section]

    init(_ calendars: [CalendarInfo]) {
        let byAccount = Dictionary(grouping: calendars, by: \.accountID)
        sections = byAccount.map { accountID, calendars in
            let sorted = calendars.sorted {
                $0.title == $1.title ? $0.id < $1.id : Self.ordered($0.title, $1.title)
            }
            return Section(accountID: accountID, accountTitle: sorted[0].accountTitle, calendars: sorted)
        }
        .sorted {
            $0.accountTitle == $1.accountTitle
                ? $0.accountID < $1.accountID
                : Self.ordered($0.accountTitle, $1.accountTitle)
        }
    }

    var isEmpty: Bool { sections.isEmpty }

    /// "9 of 11 shown" for the iOS row.
    func summary(_ selection: CalendarSelection) -> String {
        let all = sections.flatMap(\.calendars)
        return "\(selection.shown(all).count) of \(all.count) shown"
    }

    /// Like Finder: case-insensitive, with numbers by value.
    private static func ordered(_ a: String, _ b: String) -> Bool {
        let order = a.localizedStandardCompare(b)
        return order == .orderedSame ? a < b : order == .orderedAscending
    }
}
