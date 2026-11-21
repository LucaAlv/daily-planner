import Foundation
import Testing

@Suite("Day title")
struct DayTitleTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()
    let locale = Locale(identifier: "en_GB")

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func title(_ shown: Date) -> DayTitle {
        DayTitle(day: shown, today: day(2026, 11, 21), calendar: calendar, locale: locale)
    }

    @Test("Today, tomorrow and yesterday by name, over the weekday and date")
    func relativeDays() {
        #expect(title(day(2026, 11, 21)) == DayTitle.make("Today", "Saturday 21 November"))
        #expect(title(day(2026, 11, 22)).title == "Tomorrow")
        #expect(title(day(2026, 11, 20)).title == "Yesterday")
    }

    @Test("Other days by weekday, over the date")
    func otherDays() {
        #expect(title(day(2026, 11, 23)) == DayTitle.make("Monday", "23 November"))
        #expect(title(day(2026, 11, 19)).title == "Thursday")
    }

    @Test("The year shows only on another year's day")
    func otherYear() {
        #expect(title(day(2027, 1, 4)) == DayTitle.make("Monday", "4 January 2027"))
    }

    @Test("Across the DST change, the day after is still Tomorrow")
    func acrossDST() {
        let shown = DayTitle(day: day(2026, 10, 25), today: day(2026, 10, 24), calendar: calendar, locale: locale)
        #expect(shown.title == "Tomorrow")
    }
}

extension DayTitle {
    /// A title to compare against, built from its two lines.
    static func make(_ title: String, _ subtitle: String) -> DayTitle {
        DayTitle(title: title, subtitle: subtitle)
    }
}
