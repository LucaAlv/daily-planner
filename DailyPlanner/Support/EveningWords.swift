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
    /// The weekly session is due: the session also sets the week's goals.
    var setsWeekGoals = false
    var calendar: Calendar = .current

    /// "Let's review today and plan tomorrow.", or "Let's plan tomorrow."
    /// with nothing to review. With the weekly session due: "Let's review
    /// today, set the week's goals and plan tomorrow."
    var headline: String {
        switch (reviewPhrase, setsWeekGoals) {
        case (nil, false): "Let's plan \(planName)."
        case (nil, true): "Let's set the week's goals and plan \(planName)."
        case let (review?, false): "Let's review \(review) and plan \(planName)."
        case let (review?, true): "Let's review \(review), set the week's goals and plan \(planName)."
        }
    }

    /// The intro's line under the headline, given the tasks waiting for
    /// review: "3 tasks to review, then the week's goals and tomorrow's
    /// plan."
    func introDetail(waiting: Int) -> String {
        let then = setsWeekGoals ? "the week's goals and \(planName)'s plan" : "\(planName)'s plan"
        return "\(waiting) \(waiting == 1 ? "task" : "tasks") to review, then \(then)."
    }

    /// The Timeline's evening cue: "Review today, then plan tomorrow",
    /// "Review today, set the week's goals, then plan tomorrow", or without
    /// a review "Set the week's goals, then plan tomorrow". Two days and
    /// more are their number ("Review 2 days"), to keep it to a line.
    var cue: String {
        var steps: [String] = []
        if reviewDays.count > 1 {
            steps.append("review \(reviewDays.count) days")
        } else if let review = reviewPhrase {
            steps.append("review \(review)")
        }
        if setsWeekGoals { steps.append("set the week's goals") }
        let first = steps.joined(separator: ", ")
        guard !first.isEmpty else { return "Plan \(planName)" }
        return "\(first.prefix(1).uppercased())\(first.dropFirst()), then plan \(planName)"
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
