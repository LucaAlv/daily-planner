import Foundation
import Testing

/// What a new planned day does to the mark Done leaves (`PlanSessionEnd`):
/// the launch's first activation moves P from today to tomorrow in the
/// evening, which must not undo a session finished for tomorrow.
@Suite("Plan session end")
struct PlanSessionEndTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    /// Saturday 14 November 2026 at `hour`.
    func date(_ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: hour))!
    }

    /// Saturday 14 November 2026, shifted by `days`.
    func day(_ days: Int) -> CalendarDay {
        CalendarDay(year: 2026, month: 11, day: 14).adding(days: days)
    }

    @Test func aRelaunchTheSameEveningKeepsTheSessionEnded() {
        // Done on tomorrow; relaunched at 20:00, the state starts on today
        // (`RootView`), and its first activation applies tomorrow.
        let launched = PlanActivation(planDay: day(0))
        let activated = launched.applying(.activate, stored: .default, weekly: .default, now: date(20), calendar: calendar)
        #expect(activated.planDay == day(1))
        #expect(PlanSessionEnd.after(newPlannedDay: activated.planDay, endedOn: day(1)) == day(1))
    }

    @Test func theNextEveningFlipStartsANewSession() {
        #expect(PlanSessionEnd.after(newPlannedDay: day(2), endedOn: day(1)) == nil)
    }

    @Test func aLaterEveningStartFromSettingsStartsANewSession() {
        // Tomorrow planned, then the start moved past now: P is today again,
        // and coming back to tomorrow later starts over too.
        #expect(PlanSessionEnd.after(newPlannedDay: day(0), endedOn: day(1)) == nil)
    }

    @Test func noMarkStaysNone() {
        #expect(PlanSessionEnd.after(newPlannedDay: day(1), endedOn: nil) == nil)
    }
}
