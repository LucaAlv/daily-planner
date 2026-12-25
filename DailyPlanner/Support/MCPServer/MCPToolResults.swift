#if os(macOS)
import Foundation
import MCP

/// Days and times as the tools take and give them: `2026-12-09` and
/// `2026-12-09T00:30`, on this Mac's clock and without a zone. Read exactly
/// or not at all: `CalendarDay` would roll 30 February over into March.
nonisolated enum MCPDateText {
    static let dayForm = "a date as yyyy-mm-dd, such as 2026-12-09"
    static let startForm = "a local date and time as yyyy-mm-ddThh:mm, without seconds or a time zone, such as 2026-12-09T09:30"

    struct Start: Equatable {
        /// The date as written, not yet the timeline day it belongs to.
        var day: CalendarDay
        var minute: Int
    }

    static func day(_ text: String) -> CalendarDay? {
        guard let numbers = numbers(in: text, form: "0000-00-00") else { return nil }
        let day = CalendarDay(year: numbers[0], month: numbers[1], day: numbers[2])
        // A date that rolled over reads differently.
        return day.description == text ? day : nil
    }

    static func start(_ text: String) -> Start? {
        guard let numbers = numbers(in: text, form: "0000-00-00T00:00"), let day = day(String(text.prefix(10))),
              numbers[3] < 24, numbers[4] < 60
        else { return nil }
        return Start(day: day, minute: numbers[3] * 60 + numbers[4])
    }

    /// `start` as an instant, or nil when a DST change skips that time. Where
    /// one repeats it, the first.
    static func instant(_ start: Start, calendar: Calendar = .current) -> Date? {
        let instant = TimelineGeometry.instant(minute: start.minute, on: start.day, calendar: calendar)
        guard TimelineGeometry.minute(of: instant, calendar: calendar) == start.minute,
              CalendarDay(instant, calendar: calendar) == start.day
        else { return nil }
        return instant
    }

    /// The time at `minute` of `day`, on the date it falls on: 1470 is 00:30
    /// on the date after.
    static func text(minute: Int, on day: CalendarDay) -> String {
        let rest = minute % (24 * 60)
        return day.adding(days: minute / (24 * 60)).description + String(format: "T%02d:%02d", rest / 60, rest % 60)
    }

    /// The numbers `text` has where `form` has zeros, if it's `form` in every
    /// other place. ASCII digits only.
    private static func numbers(in text: String, form: String) -> [Int]? {
        guard text.utf8.count == form.utf8.count else { return nil }
        var numbers = [0]
        for (byte, expected) in zip(text.utf8, form.utf8) {
            if expected == UInt8(ascii: "0") {
                guard (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) else { return nil }
                numbers[numbers.count - 1] = numbers[numbers.count - 1] * 10 + Int(byte - UInt8(ascii: "0"))
            } else {
                guard byte == expected else { return nil }
                numbers.append(0)
            }
        }
        return numbers
    }
}

/// Why a tool refused: a code to branch on, which never changes, beside
/// Siri's sentence for the user.
nonisolated struct MCPToolError: Error, Equatable {
    var code: String
    var message: String

    init(code: String, message: String) {
        self.code = code
        self.message = message
    }

    static func invalidArgument(_ name: String, _ problem: String) -> MCPToolError {
        MCPToolError(code: "invalid_argument", message: "“\(name)” \(problem).")
    }

    static let internalError = MCPToolError(code: "internal_error", message: "Something went wrong in Daily Planner. Try again.")

    /// No `default`: a new refusal has to get a code.
    init(_ error: PlannerError) {
        code = switch error {
        case .storeUnavailable: "store_unavailable"
        case .blankTitle: "blank_title"
        case .notSaved: "not_saved"
        case .taskNotFound: "task_not_found"
        case .taskClosed(_, done: true): "task_done"
        case .taskClosed(_, done: false): "task_cancelled"
        case .alreadyPlanned: "already_planned"
        case .dayOver: "day_over"
        case .dayMismatch: "day_mismatch"
        case .outsideDay: "outside_day"
        case .runsPastDayEnd: "runs_past_day_end"
        case .startPassed: "start_passed"
        case .invalidMinutes: "invalid_minutes"
        case .needsMinutes: "needs_minutes"
        case .notPlanned: "not_planned"
        case .plannedLater: "planned_later"
        case .notCompleted: "not_completed"
        case .goalNotFound: "goal_not_found"
        case .goalClosed: "goal_closed"
        case .blankGoalTitle: "blank_goal_title"
        case .periodNotOffered: "period_not_offered"
        case .parentDoesntFit: "parent_doesnt_fit"
        case .goalNotSaved: "goal_not_saved"
        case .cannotContinueProject: "cannot_continue_project"
        case .noParentToReturnTo: "no_parent_to_return_to"
        case .goalNotClosed: "goal_not_closed"
        case .closeChanged: "close_changed"
        }
        message = String(localized: error.localizedStringResource)
    }
}

/// The actions' values as the tools answer them. Every field is always there,
/// `null` when it has no value, so an agent can tell "none" from "not told".
nonisolated enum MCPToolResults {
    static func task(_ task: TaskInfo) -> Value {
        [
            "id": id(task.id), "title": .string(task.title), "notes": .string(task.notes),
            "estimate_minutes": optional(task.estimateMinutes, Value.int), "status": .string(task.status.rawValue),
            "marked_for": optional(task.markedFor, day), "goal": optional(task.goal, reference),
        ]
    }

    static func planItem(_ item: PlanItemInfo) -> Value {
        [
            "id": id(item.id), "task": task(item.task), "day": day(item.day),
            "start": optional(item.startMinute) { .string(MCPDateText.text(minute: $0, on: item.day)) },
            "minutes": .int(item.minutes), "outcome": .string(item.outcome.rawValue),
        ]
    }

    static func goal(_ goal: GoalInfo) -> Value {
        [
            "id": id(goal.id), "title": .string(goal.title), "notes": .string(goal.notes),
            "horizon": .string(goal.horizon.rawValue), "period_start": optional(goal.periodStart, day),
            "period_end": optional(goal.periodEnd, day), "tasks_done": .int(goal.progress.done),
            "tasks_total": .int(goal.progress.total), "status": .string(goal.status.rawValue),
            "timing": optional(goal.timing) { .string($0.rawValue) }, "parent": optional(goal.parent, reference),
        ]
    }

    /// The minutes are `null` where they mean nothing: 0 free minutes would
    /// read as fully booked.
    static func dayPlan(_ plan: DayPlan, clock: Value) -> Value {
        let hours: Value = switch plan.capacity.hours {
        case .open: "open"
        case .over: "over"
        case .hidden: "not_shown"
        }
        return [
            "day": day(plan.day), "is_past": .bool(plan.isPast), "items": .array(plan.items.map(planItem)),
            "working_hours": hours,
            "planned_minutes": plan.isPast ? .null : .int(plan.capacity.plannedMinutes),
            "free_minutes": plan.isPast || hours != "open" ? .null : .int(plan.capacity.freeMinutes),
            "events_counted": .bool(plan.eventsCounted), "may_be_outdated": .bool(plan.mayBeOutdated), "clock": clock,
        ]
    }

    /// What the app takes for now, so an agent needn't guess what "today" and
    /// a day left out mean.
    static func clock(
        now: Date, today: CalendarDay, timelineToday: CalendarDay, settings: PlannerSettings, calendar: Calendar = .current
    ) -> Value {
        [
            "now": .string(MCPDateText.text(minute: TimelineGeometry.minute(of: now, calendar: calendar), on: today)),
            "time_zone": .string(calendar.timeZone.identifier), "today": day(today), "timeline_today": day(timelineToday),
            "day_starts_at": .string(String(format: "%02d:00", settings.timeline.start)),
            "default_plan_day": day(PlanDay.standard(now: now, evening: settings.evening, calendar: calendar)),
        ]
    }

    static func day(_ day: CalendarDay) -> Value { .string(day.description) }

    private static func id(_ id: UUID) -> Value { .string(id.uuidString) }
    private static func reference(_ goal: GoalInfo) -> Value { ["id": id(goal.id), "title": .string(goal.title)] }
    private static func optional<T>(_ value: T?, _ body: (T) -> Value) -> Value { value.map(body) ?? .null }
}

nonisolated extension CallTool.Result {
    /// `object` as structured content, and as JSON in a text block for
    /// clients that read only that.
    init(object: Value, isError: Bool = false) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let text = String(decoding: try encoder.encode(object), as: UTF8.self)
        self.init(content: [.text(text)], structuredContent: Optional(object), isError: isError)
    }

    init(_ error: MCPToolError) throws {
        try self.init(object: ["code": .string(error.code), "message": .string(error.message)], isError: true)
    }
}
#endif
