import Foundation
import Testing

@Suite("Calendar selection")
struct CalendarSelectionTests {
    func calendar(
        _ id: String, _ title: String? = nil, account: String = "iCloud", accountID: String? = nil,
        kind: CalendarInfo.Kind = .other
    ) -> CalendarInfo {
        CalendarInfo(
            id: id, title: title ?? id, color: nil, accountID: accountID ?? account, accountTitle: account, kind: kind
        )
    }

    // MARK: Default rule

    /// calDAV, local and Exchange calendars are all `.other`.
    @Test func calendarsWithoutAChoiceShow() {
        let selection = CalendarSelection()
        #expect(selection.isShown(calendar("work")))
        #expect(selection.isShown(calendar("holidays", kind: .subscription)))
    }

    @Test func birthdayCalendarWithoutAChoiceIsHidden() {
        #expect(!CalendarSelection().isShown(calendar("birthdays", kind: .birthday)))
    }

    @Test func hidingSticksAndShowingAgainStoresTrue() {
        var selection = CalendarSelection()
        selection.setShown(false, for: "work")
        #expect(!selection.isShown(calendar("work")))
        selection.setShown(true, for: "work")
        #expect(selection.isShown(calendar("work")))
        #expect(selection.choices == ["work": true])
    }

    @Test func showingABirthdayCalendarSticks() {
        var selection = CalendarSelection()
        selection.setShown(true, for: "birthdays")
        #expect(selection.isShown(calendar("birthdays", kind: .birthday)))
    }

    @Test func newCalendarFollowsTheDefaultWhileOthersHaveChoices() {
        var selection = CalendarSelection()
        selection.setShown(false, for: "work")
        selection.setShown(true, for: "birthdays")
        #expect(selection.isShown(calendar("new")))
        #expect(!selection.isShown(calendar("new birthdays", kind: .birthday)))
    }

    @Test func shownKeepsOrderAndDropsHidden() {
        let calendars = [calendar("c"), calendar("a"), calendar("b"), calendar("bd", kind: .birthday)]
        var selection = CalendarSelection()
        selection.setShown(false, for: "a")
        #expect(selection.shown(calendars).map(\.id) == ["c", "b"])
        selection.setShown(false, for: "b")
        selection.setShown(false, for: "c")
        #expect(selection.shown(calendars).isEmpty)
    }

    @Test func eventCalendarFilter() {
        let calendars = [calendar("work"), calendar("bd", kind: .birthday)]
        var selection = CalendarSelection()
        selection.setShown(false, for: "work")
        #expect(selection.isShown(calendarID: nil, in: calendars))
        #expect(!selection.isShown(calendarID: "work", in: calendars))
        #expect(!selection.isShown(calendarID: "bd", in: calendars))
        #expect(selection.isShown(calendarID: "unknown", in: calendars))
    }

    // MARK: Storage

    @Test func choicesSurviveARoundTrip() {
        var selection = CalendarSelection()
        selection.setShown(false, for: "work")
        selection.setShown(true, for: "birthdays")
        let defaults = UserDefaults(suiteName: "CalendarSelectionTests.roundTrip")!
        defaults.removePersistentDomain(forName: "CalendarSelectionTests.roundTrip")
        defaults.set(selection.stored, forKey: CalendarSelection.defaultsKey)
        #expect(CalendarSelection(stored: defaults.object(forKey: CalendarSelection.defaultsKey)) == selection)
    }

    @Test func corruptStoredValueFallsBackToDefaults() {
        #expect(CalendarSelection(stored: nil) == CalendarSelection())
        #expect(CalendarSelection(stored: "work") == CalendarSelection())
        #expect(CalendarSelection(stored: ["work", "home"]) == CalendarSelection())
        let mixed: [String: Any] = ["work": false, "home": "yes", "x": [1]]
        #expect(CalendarSelection(stored: mixed).choices == ["work": false])
    }

    @Test func choicesForMissingCalendarsAreKept() {
        var selection = CalendarSelection()
        selection.setShown(false, for: "gone")
        _ = selection.shown([calendar("work")])
        #expect(selection.choices == ["gone": false])
    }

    // MARK: List

    @Test func listGroupsByAccountSortedByTitle() {
        let list = CalendarList([
            calendar("1", "work", account: "iCloud"),
            calendar("2", "Home", account: "iCloud"),
            calendar("3", "Team", account: "Exchange"),
            calendar("4", "Calendar 10", account: "On My Mac"),
            calendar("5", "Calendar 9", account: "On My Mac"),
        ])
        #expect(list.sections.map(\.accountTitle) == ["Exchange", "iCloud", "On My Mac"])
        #expect(list.sections[1].calendars.map(\.title) == ["Home", "work"])
        #expect(list.sections[2].calendars.map(\.title) == ["Calendar 9", "Calendar 10"])
    }

    @Test func accountsWithTheSameTitleStaySeparate() {
        let list = CalendarList([
            calendar("1", "Calendar", account: "Exchange", accountID: "ex-a"),
            calendar("2", "Calendar", account: "Exchange", accountID: "ex-b"),
            calendar("3", "Work", account: "", accountID: "untitled"),
            calendar("4", "Home", account: "Other", accountID: "other"),
        ])
        #expect(list.sections.map(\.id) == ["untitled", "ex-a", "ex-b", "other"])
        #expect(list.sections.map(\.accountTitle) == ["", "Exchange", "Exchange", "Other"])
        #expect(list.sections.allSatisfy { $0.calendars.count == 1 })
    }

    @Test func idAndKindFollowTheSameRule() {
        var selection = CalendarSelection()
        #expect(selection.isShown(id: "work", kind: .other))
        #expect(!selection.isShown(id: "bd", kind: .birthday))
        selection.setShown(true, for: "bd")
        #expect(selection.isShown(id: "bd", kind: .birthday))
    }

    @Test func listSummaryCountsShown() {
        let list = CalendarList([calendar("a"), calendar("b"), calendar("bd", kind: .birthday)])
        var selection = CalendarSelection()
        #expect(list.summary(selection) == "2 of 3 shown")
        selection.setShown(false, for: "a")
        #expect(list.summary(selection) == "1 of 3 shown")
    }

    @Test func emptyList() {
        let list = CalendarList([])
        #expect(list.isEmpty)
        #expect(list.summary(CalendarSelection()) == "0 of 0 shown")
    }

    // MARK: Access

    @Test func accessStatusAndAction() {
        #expect(CalendarAccess.granted.status == "Full Access")
        #expect(CalendarAccess.granted.explanation == nil)
        #expect(CalendarAccess.granted.action == .openSystemSettings)

        #expect(CalendarAccess.notDetermined.status == "Not Asked")
        #expect(CalendarAccess.notDetermined.explanation != nil)
        #expect(CalendarAccess.notDetermined.action == .requestAccess)

        #expect(CalendarAccess.unavailable(.denied).status == "Off")
        #expect(CalendarAccess.unavailable(.denied).action == .openSystemSettings)

        #expect(CalendarAccess.unavailable(.writeOnly).status == "Add Events Only")
        #expect(CalendarAccess.unavailable(.writeOnly).action == .openSystemSettings)

        #expect(CalendarAccess.unavailable(.restricted).status == "Restricted")
        #expect(CalendarAccess.unavailable(.restricted).explanation != nil)
        #expect(CalendarAccess.unavailable(.restricted).action == nil)
    }

    @Test func capacityNoteNamesTheCause() {
        #expect(CalendarAccess.granted.capacityNote == nil)
        #expect(CalendarAccess.notDetermined.capacityNote == "Your calendar isn't shown or counted.")
        let off = "Calendar access is off."
        #expect(CalendarAccess.unavailable(.denied).capacityNote == off)
        #expect(CalendarAccess.unavailable(.writeOnly).capacityNote == off)
        #expect(CalendarAccess.unavailable(.restricted).capacityNote == "Calendar events not counted: calendar access is restricted.")
    }

    /// The button beside the note: the prompt before asking, Settings after.
    @Test func inlineActionTitles() {
        #expect(CalendarAccess.Action.requestAccess.inlineTitle == "Show Calendar")
        #if os(macOS)
        #expect(CalendarAccess.Action.openSystemSettings.inlineTitle == "Open System Settings")
        #else
        #expect(CalendarAccess.Action.openSystemSettings.inlineTitle == "Open Settings")
        #endif
    }
}
