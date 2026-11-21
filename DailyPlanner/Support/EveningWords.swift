import Foundation

/// The evening questionnaire's wording: which days it reviews and which day
/// it plans, named as a person would ("today", "yesterday", "Tuesday").
/// After a missed evening the session runs the next morning and reads
/// "Let's review yesterday and plan today" (timeline-redesign D3).
nonisolated struct EveningWords: Equatable, Sendable {
    /// The unreviewed days, oldest first.
    let reviewDays: [Date]
    /// The day planned: today or tomorrow.
    let planDay: Date
    let today: Date
    var calendar: Calendar = .current

    /// "Let's review today and plan tomorrow.", or "Let's plan tomorrow."
    /// with nothing to review.
    var headline: String {
        guard let review = reviewPhrase else { return "Let's plan \(planName)." }
        return "Let's review \(review) and plan \(planName)."
    }

    /// "today", "yesterday", "Tuesday", "yesterday and today", "3 days"; nil
    /// with nothing to review.
    var reviewPhrase: String? {
        let days = reviewDays.map(calendar.startOfDay(for:))
        switch days.count {
        case 0: return nil
        case 1: return name(of: days[0])
        case 2: return "\(name(of: days[0])) and \(name(of: days[1]))"
        default: return "\(days.count) days"
        }
    }

    /// "today" or "tomorrow".
    var planName: String {
        calendar.startOfDay(for: planDay) == calendar.startOfDay(for: today) ? "today" : "tomorrow"
    }

    /// The review page's title: "Review Today", "Review Yesterday", "Review
    /// 2 Days".
    var reviewTitle: String {
        switch reviewDays.count {
        case 0: "Review"
        case 1: "Review \(name(of: reviewDays[0]).capitalizedFirst)"
        default: "Review \(reviewDays.count) Days"
        }
    }

    /// "Plan Tomorrow" or "Plan Today".
    var planTitle: String { "Plan \(planName.capitalizedFirst)" }

    /// "Tomorrow" or "Today": what the review's carry choice reads.
    var carryTitle: String { planName.capitalizedFirst }

    /// "today", "yesterday", else the weekday ("Tuesday").
    func name(of day: Date) -> String {
        let start = calendar.startOfDay(for: day)
        let today = calendar.startOfDay(for: today)
        if start == today { return "today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), start == yesterday { return "yesterday" }
        return day.formatted(Date.FormatStyle(calendar: calendar).weekday(.wide))
    }
}

nonisolated private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
