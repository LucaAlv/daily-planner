import Foundation

/// The line shown, and heard by VoiceOver, after Reopen on a completed task
/// (reopen-completed E5): where the task went, and which days are back in
/// Review. Strings only, so the hostless tests cover them.
nonisolated enum ReopenNote {
    /// "Call the bank is back in the backlog. Monday is back in Review, on
    /// the Plan tab."
    static func reopened(
        title: String, reopening: Todo.Reopening, today: Date,
        calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        let start = calendar.startOfDay(for: today)
        let place: String = switch reopening.plannedDay {
        case nil: "is back in the backlog."
        case start?: "is back on Today."
        case let day?:
            if day == calendar.date(byAdding: .day, value: 1, to: start) {
                "is open again, planned for tomorrow."
            } else {
                "is open again, planned for \(dayText(day, today: start, calendar: calendar, locale: locale))."
            }
        }
        let line = "\(title) \(place)"
        guard !reopening.reviewDays.isEmpty else { return line }
        let days = reopening.reviewDays.map { dayText($0, today: start, calendar: calendar, locale: locale) }
        let verb = days.count == 1 ? "is" : "are"
        return line + " \(days.formatted(.list(type: .and).locale(locale))) \(verb) back in Review, on the Plan tab."
    }

    /// The weekday within a week of today, else the weekday and date, as
    /// Review names days.
    private static func dayText(_ day: Date, today: Date, calendar: Calendar, locale: Locale) -> String {
        var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide)
        let days = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        if abs(days) >= 7 { style = style.day().month(.wide) }
        return day.formatted(style)
    }
}
