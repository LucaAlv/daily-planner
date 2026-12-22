#if os(macOS)
import Foundation
import Testing

/// The dates and times MCP tools take and give (`MCPDateText`): a day or a
/// wall-clock time without a zone, read exactly or not at all.
@Suite("MCP dates")
struct MCPDateTextTests {
    static var berlin: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }

    @Test func readsADay() {
        #expect(MCPDateText.day("2026-12-09") == CalendarDay(year: 2026, month: 12, day: 9))
        #expect(MCPDateText.day("2028-02-29") == CalendarDay(year: 2028, month: 2, day: 29))
    }

    @Test(arguments: [
        "2026-02-30", "2026-02-29", "2026-13-01", "2026-00-10", "2026-01-00", "2026-1-5", "2026-01-5", "26-01-05",
        " 2026-01-05", "2026-01-05 ", "2026- 1-05", "2026/01/05", "20260105", "2026-01-05T09:00", "", "today",
        "٢٠٢٦-٠١-٠٥", "２０２６-０１-０５", "+026-01-05", "2026-+1-05", "-026-01-05", "2026-01-0x",
    ])
    func aBadDayIsAnErrorNotAGuess(text: String) {
        #expect(MCPDateText.day(text) == nil)
    }

    @Test func readsAStart() throws {
        let start = try #require(MCPDateText.start("2026-12-09T00:30"))
        #expect(start.day == CalendarDay(year: 2026, month: 12, day: 9))
        #expect(start.minute == 30)
        #expect(MCPDateText.start("2026-12-09T23:59")?.minute == 23 * 60 + 59)
    }

    @Test(arguments: [
        "2026-12-09", "2026-12-09T24:00", "2026-12-09T09:60", "2026-12-09T9:00", "2026-12-09T09:00:00",
        "2026-12-09T09:00Z", "2026-12-09T09:00+01:00", "2026-12-09 09:00", "2026-12-09t09:00", "2026-02-30T09:00",
        "09:00", "2026-12-09T-1:00", "2026-12-09T٠٩:٠٠", "",
    ])
    func aBadStartIsAnErrorNotAGuess(text: String) {
        #expect(MCPDateText.start(text) == nil)
    }

    @Test func aStartIsATimeOnThisMacsClock() throws {
        let start = try #require(MCPDateText.start("2026-12-09T00:30"))
        let instant = try #require(MCPDateText.instant(start, calendar: Self.berlin))
        // 00:30 in Berlin in winter is 23:30 in Greenwich.
        #expect(instant == ISO8601DateFormatter().date(from: "2026-12-08T23:30:00Z"))
    }

    /// Berlin's clocks go from 2:00 to 3:00 on 29 March 2026.
    @Test func aStartTheClocksSkipIsNoTime() throws {
        for (text, exists) in [("2026-03-29T01:59", true), ("2026-03-29T02:00", false), ("2026-03-29T02:30", false), ("2026-03-29T03:00", true)] {
            let start = try #require(MCPDateText.start(text))
            #expect((MCPDateText.instant(start, calendar: Self.berlin) != nil) == exists, "\(text)")
        }
    }

    @Test func writesAStartOnItsOwnDate() {
        let day = CalendarDay(year: 2026, month: 12, day: 31)
        #expect(MCPDateText.text(minute: 9 * 60 + 5, on: day) == "2026-12-31T09:05")
        #expect(MCPDateText.text(minute: 1470, on: day) == "2027-01-01T00:30")
    }
}
#endif
