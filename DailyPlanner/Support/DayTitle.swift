import Foundation

/// The Timeline tab's title for the day it shows, `offset` days from today:
/// "Today", "Tomorrow" or "Yesterday" over the weekday and date, else the
/// weekday over the date (with the year when it isn't this year's).
struct DayTitle: Equatable {
    let title: String
    let subtitle: String

    init(title: String, subtitle: String) {
        self.title = title
        self.subtitle = subtitle
    }

    init(day shown: CalendarDay, today: CalendarDay, calendar: Calendar = .current, locale: Locale = .autoupdatingCurrent) {
        let offset = today.distance(to: shown)
        // Formatted in the user's own calendar, from the day's local midnight.
        let day = shown.start(in: calendar)
        var weekday = Date.FormatStyle.dateTime.weekday(.wide).locale(locale)
        weekday.calendar = calendar
        weekday.timeZone = calendar.timeZone
        var date = Date.FormatStyle.dateTime.day().month(.wide).locale(locale)
        if !calendar.isDate(day, equalTo: today.start(in: calendar), toGranularity: .year) { date = date.year() }
        date.calendar = calendar
        date.timeZone = calendar.timeZone
        let relative: String? = switch offset {
        case 0: "Today"
        case 1: "Tomorrow"
        case -1: "Yesterday"
        default: nil
        }
        if let relative {
            var full = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(locale)
            full.calendar = calendar
            full.timeZone = calendar.timeZone
            title = relative
            subtitle = day.formatted(full)
        } else {
            title = day.formatted(weekday)
            subtitle = day.formatted(date)
        }
    }
}
