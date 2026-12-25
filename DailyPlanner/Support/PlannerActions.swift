import Foundation
import os
import SwiftData

/// A task as the actions hand it out: a value, never the live model, so
/// Siri, Shortcuts and the MCP server map it to their own shapes.
nonisolated struct TaskInfo: Sendable, Equatable {
    var id: UUID
    var title: String
    var notes: String
    /// nil means "not estimated yet".
    var estimateMinutes: Int?
    var status: TaskStatus
    /// The day the evening review's Tomorrow marked it for, while that still
    /// counts (`Todo.activePreferredDay`).
    var markedFor: CalendarDay?
    var goal: GoalInfo?
}

/// The first tasks of the backlog, and how many it holds in all.
nonisolated struct BacklogPage: Sendable, Equatable {
    var tasks: [TaskInfo]
    /// Every task in the backlog, however many `tasks` keeps.
    var total: Int
    /// Other devices' latest changes may not be here yet (`PlannerSync`).
    var mayBeOutdated = false

    /// What Siri says: the whole backlog's count, and five names at most.
    var spokenSummary: LocalizedStringResource {
        let named = tasks.prefix(5).map(\.title)
        let list = ListFormatter.localizedString(byJoining: named)
        let summary: LocalizedStringResource = switch (total, named.count) {
        case (0, _): "Your backlog is empty."
        case (1, 0): "1 task in your backlog."
        case (_, 0): "\(total) tasks in your backlog."
        case (1, _): "1 task in your backlog: \(list)."
        case (named.count, _): "\(total) tasks in your backlog: \(list)."
        default: "\(total) tasks in your backlog, starting with \(list)."
        }
        return summary.saying(mayBeOutdated: mayBeOutdated)
    }
}

/// Where a task stands on the actions' `today`.
nonisolated enum TaskStatus: String, CaseIterable, Sendable {
    /// Open, with no open block today or later.
    case backlog
    /// Open, with an open block today or later.
    case planned
    case done
    case cancelled
}

/// What became of a planned block, for Shortcuts.
nonisolated enum PlanItemOutcome: String, CaseIterable, Sendable {
    /// Not reviewed yet.
    case open
    case done
    case moved
    case backlog
    case dropped
    /// An outcome a newer build wrote that this one doesn't know.
    case unknown

    init(_ block: some DayBlock) {
        self = if block.isOpen {
            .open
        } else {
            block.outcome.flatMap { PlanItemOutcome(rawValue: $0.rawValue) } ?? .unknown
        }
    }
}

/// A block as the actions hand it out: a value, like `TaskInfo`.
nonisolated struct PlanItemInfo: Sendable, Equatable {
    var id: UUID
    var task: TaskInfo
    /// The timeline day it belongs to, even when it starts after midnight.
    var day: CalendarDay
    /// Wall-clock minutes of `day`, 1440 and over after midnight; nil means
    /// anytime.
    var startMinute: Int?
    /// `startMinute` as an instant: a block at 1470 starts at 00:30 on the
    /// date after `day`.
    var start: Date?
    var minutes: Int
    var outcome: PlanItemOutcome

    /// What Siri says once Plan Task has planned it: "Planned “Write
    /// report” for Tuesday 8 December at 9:00.", "…, anytime.", or, after
    /// midnight, "…, at 0:30 on Wednesday."
    func spokenConfirmation(locale: Locale = .current, calendar: Calendar = .current) -> LocalizedStringResource {
        let dayName = SpokenDay.name(day, locale: locale, calendar: calendar)
        var resource: LocalizedStringResource = if let startMinute {
            startMinute >= 24 * 60
                ? "Planned “\(task.title)” for \(dayName), \(SpokenDay.at(startMinute, on: day, locale: locale, calendar: calendar))."
                : "Planned “\(task.title)” for \(dayName) \(SpokenDay.at(startMinute, on: day, locale: locale, calendar: calendar))."
        } else {
            "Planned “\(task.title)” for \(dayName), anytime."
        }
        resource.locale = locale
        return resource
    }
}

/// What Complete Task did: ticked an open block off on the Timeline's today
/// (`tickedOn`), or completed a backlog task (nil).
nonisolated struct CompletedTask: Sendable, Equatable {
    var task: TaskInfo
    var tickedOn: CalendarDay?

    /// What Siri says once Complete Task has done it: "Ticked off “Write
    /// report” on Tuesday 8 December." or "Completed “Write report”." After
    /// midnight, "… in Tuesday's plan.": the tick is made now, on the
    /// evening's day, not dated back to it. `today` is the calendar date now
    /// when nil.
    func spokenConfirmation(
        today: CalendarDay? = nil, locale: Locale = .current, calendar: Calendar = .current
    ) -> LocalizedStringResource {
        let today = today ?? CalendarDay(.now, calendar: calendar)
        var resource: LocalizedStringResource = if let tickedOn, tickedOn < today {
            "Ticked off “\(task.title)” in \(SpokenDay.weekday(tickedOn, locale: locale, calendar: calendar))'s plan."
        } else if let tickedOn {
            "Ticked off “\(task.title)” on \(SpokenDay.name(tickedOn, locale: locale, calendar: calendar))."
        } else {
            "Completed “\(task.title)”."
        }
        resource.locale = locale
        return resource
    }
}

/// How a goal ended, for Shortcuts: open, or its `effectiveOutcome`.
nonisolated enum GoalStatus: String, CaseIterable, Sendable {
    case open
    case achieved
    case continued
    case returned
    case dropped
    /// An outcome a newer build wrote that this one doesn't know. Or, in the
    /// answer to a write, one that couldn't be read once it was saved.
    case unknown
}

/// Where a goal's week or month lies against today (`Goal.Timing`, which
/// has no raw value to store in a shortcut).
nonisolated enum GoalTiming: String, CaseIterable, Sendable {
    case current
    case upcoming
    case past
}

/// A goal as the actions hand it out: a value, like `TaskInfo`.
nonisolated struct GoalInfo: Sendable, Equatable {
    var id: UUID
    var title: String
    var notes: String
    var horizon: Horizon
    /// The first and last day of its week or month; nil for a project.
    var periodStart: CalendarDay?
    var periodEnd: CalendarDay?
    /// Its tasks and its sub-goals' (`Goal.progress`).
    var progress: GoalProgress
    var status: GoalStatus
    /// Nil for a project.
    var timing: GoalTiming?
    /// Boxed: a struct can't hold itself. Empty, or the parent alone.
    private var parentBox: [GoalInfo]

    /// The goal it sits under, two levels up at most, and never one already
    /// lower in the chain (a loop in synced data).
    var parent: GoalInfo? {
        get { parentBox.first }
        set { parentBox = newValue.map { [$0] } ?? [] }
    }

    init(
        id: UUID, title: String, notes: String, horizon: Horizon, periodStart: CalendarDay?,
        periodEnd: CalendarDay?, progress: GoalProgress, status: GoalStatus, timing: GoalTiming?,
        parent: GoalInfo?
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.horizon = horizon
        self.periodStart = periodStart
        self.periodEnd = periodEnd
        self.progress = progress
        self.status = status
        self.timing = timing
        parentBox = parent.map { [$0] } ?? []
    }
}

/// Goals as Get Goals lists them, in the Goals tab's groups.
nonisolated struct GoalsPage: Sendable, Equatable {
    enum Group: Sendable, Equatable {
        case thisWeek, thisMonth, projects, upcoming, overdue, closed
    }

    struct Section: Sendable, Equatable {
        var group: Group
        var goals: [GoalInfo]
    }

    /// The groups that hold a goal: open ones current first, then projects,
    /// those still to come, those left open from earlier; closed ones last.
    var sections: [Section]
    /// The horizon asked for; nil for all.
    var horizon: Horizon?
    /// Other devices' latest changes may not be here yet (`PlannerSync`).
    var mayBeOutdated = false

    var goals: [GoalInfo] { sections.flatMap(\.goals) }

    /// What Siri says, in the device's language.
    var spokenSummary: LocalizedStringResource { spokenSummary() }

    /// "This week: Ship v1, 2 of 5 tasks done; Write docs, no tasks.
    /// Projects: Launch, 1 of 1 task done. And 2 more.": five goals at most,
    /// under their groups' names.
    func spokenSummary(locale: Locale = .current) -> LocalizedStringResource {
        var left = 5
        var parts: [String] = []
        for section in sections where left > 0 {
            let named = section.goals.prefix(left).map { goal in
                "\(goal.title), \(goal.progress.total == 0 ? "no tasks" : goal.progress.spoken)"
            }
            left -= named.count
            parts.append("\(section.group.spokenName): \(named.joined(separator: "; ")).")
        }
        let more = goals.count - 5
        if more > 0 { parts.append("And \(more) more.") }
        var resource: LocalizedStringResource = if parts.isEmpty {
            switch horizon {
            case nil: "You have no open goals."
            case .week: "You have no open weekly goals."
            case .month: "You have no open monthly goals."
            case .project: "You have no open projects."
            }
        } else {
            "\(parts.joined(separator: " "))"
        }
        resource.locale = locale
        return resource.saying(mayBeOutdated: mayBeOutdated)
    }
}

nonisolated private extension GoalsPage.Group {
    var spokenName: String {
        switch self {
        case .thisWeek: "This week"
        case .thisMonth: "This month"
        case .projects: "Projects"
        case .upcoming: "Coming up"
        case .overdue: "Still open from earlier"
        case .closed: "Closed"
        }
    }
}

/// How Close Goal ends a goal: `Goal.Outcome`'s cases, under the raw values
/// it stores.
nonisolated enum GoalCloseOutcome: String, CaseIterable, Sendable {
    case achieved
    case continued
    case returned
    case dropped
}

/// What closing a goal would do, for Close Goal to confirm before it does
/// it: where the goal's open tasks and open sub-goals go.
nonisolated struct ClosePreview: Sendable, Equatable {
    enum Destination: Sendable, Equatable {
        /// Out from under any goal (achieved without a parent, dropped).
        case noGoal
        /// The parent's id and title (achieved, back to the parent).
        case goal(UUID, String)
        /// A new goal of the same title for the week or month from `start`:
        /// this one when `isCurrent`, else the next. It goes under the
        /// closed goal's parent (`parentID`), which the question doesn't
        /// name.
        case continuation(Horizon, start: CalendarDay, isCurrent: Bool, parentID: UUID?)
    }

    var goalID: UUID
    var title: String
    var outcome: GoalCloseOutcome
    var openTasks: Int
    var openSubGoals: Int
    var destination: Destination
    /// A close whose save failed: the goal already reads closed so, and
    /// Close Goal saves it again without asking.
    var isPending = false

    /// What the user said yes to: the same goal, outcome and consequences.
    func confirms(_ other: ClosePreview) -> Bool {
        var mine = self, theirs = other
        mine.isPending = false
        theirs.isPending = false
        return mine == theirs
    }

    /// "Close “Ship v1” as achieved? Its 2 open tasks move to “Q4 launch”."
    func spokenQuestion(locale: Locale = .current) -> LocalizedStringResource {
        let question: String = switch (outcome, destination) {
        case (.continued, .continuation(let horizon, _, let isCurrent, _)):
            "Close “\(title)” and continue it \(isCurrent ? "this" : "next") \(horizon.title.lowercased())?"
        case (.returned, .goal(_, let parent)): "Close “\(title)” and hand its work back to “\(parent)”?"
        case (.dropped, _): "Drop “\(title)”?"
        default: "Close “\(title)” as achieved?"
        }
        var resource: LocalizedStringResource = "\(question)\(consequence)"
        resource.locale = locale
        return resource
    }

    /// What Siri says once it's done: "Closed “Ship v1” as achieved."
    func spokenResult(locale: Locale = .current) -> LocalizedStringResource {
        var resource: LocalizedStringResource = switch (outcome, destination) {
        case (.continued, .continuation(let horizon, _, let isCurrent, _)):
            "Continued “\(title)” into \(isCurrent ? "this" : "next") \(horizon.title.lowercased())."
        case (.returned, .goal(_, let parent)): "Handed “\(title)” back to “\(parent)”."
        case (.dropped, _): "Dropped “\(title)”."
        default: "Closed “\(title)” as achieved."
        }
        resource.locale = locale
        return resource
    }

    /// " Its 2 open tasks move to “Q4 launch”.", or nothing with no open work.
    private var consequence: String {
        var parts: [String] = []
        if openTasks > 0 { parts.append(openTasks == 1 ? "open task" : "\(openTasks) open tasks") }
        if openSubGoals > 0 { parts.append(openSubGoals == 1 ? "open goal under it" : "\(openSubGoals) open goals under it") }
        guard !parts.isEmpty else { return "" }
        let one = openTasks + openSubGoals == 1
        let work = "Its \(parts.joined(separator: " and "))"
        return switch destination {
        case .noGoal: " \(work) \(one ? "stays" : "stay") open, without a goal."
        case .goal(_, let parent): " \(work) \(one ? "moves" : "move") to “\(parent)”."
        case .continuation: " \(work) \(one ? "moves" : "move") with it."
        }
    }
}

/// A day's plan, as the Timeline shows it, with Plan's capacity.
nonisolated struct DayPlan: Sendable, Equatable {
    var day: CalendarDay
    /// Timed blocks by start, then anytime ones in backlog order; open or
    /// done.
    var items: [PlanItemInfo]
    var capacity: DayCapacity
    /// Whether calendar events were taken off the free time: only with full
    /// access, which an intent never asks for.
    var eventsCounted: Bool
    /// Before the calendar's today: its working hours are over.
    var isPast: Bool
    /// Other devices' latest changes may not be here yet (`PlannerSync`).
    var mayBeOutdated = false

    /// What Siri says, in the device's language.
    var spokenSummary: LocalizedStringResource { spokenSummary() }

    /// "Tuesday 8 December: Write report at 9:00, Call the bank at 11:30 and
    /// Groceries. 2 hours planned, 2 hours 30 minutes free.": five titles at
    /// most, then the capacity bar's words, then whether calendar events
    /// were left out of a free-time figure.
    func spokenSummary(locale: Locale = .current, calendar: Calendar = .current) -> LocalizedStringResource {
        let dayName = SpokenDay.name(day, locale: locale, calendar: calendar)
        let named = items.prefix(5).map { item in
            item.startMinute.map { "\(item.task.title) \(SpokenDay.at($0, on: day, locale: locale, calendar: calendar))" }
                ?? item.task.title
        }
        let formatter = ListFormatter()
        formatter.locale = locale
        var list = formatter.string(from: named.count < items.count ? named + ["\(items.count - named.count) more"] : named)
            ?? named.joined(separator: ", ")
        let capacityWords: String
        if isPast {
            if items.isEmpty { list = "Nothing planned" }
            capacityWords = "Working hours are over."
        } else if items.isEmpty {
            list = capacity.spokenLabel
            capacityWords = ""
        } else {
            capacityWords = capacity.spokenLabel + "."
        }
        let note = capacity.hours == .open && !isPast && !eventsCounted
            ? " Calendar events aren't counted: Daily Planner can't read your calendar." : ""
        let tail = capacityWords.isEmpty ? note : " " + capacityWords + note
        var resource: LocalizedStringResource = "\(dayName): \(list).\(tail)"
        resource.locale = locale
        return resource.saying(mayBeOutdated: mayBeOutdated)
    }
}

/// The days the evening review still has to see, oldest first.
nonisolated struct UnreviewedDays: Sendable, Equatable {
    var days: [CalendarDay]
    /// Other devices' latest changes may not be here yet (`PlannerSync`).
    var mayBeOutdated = false

    /// What Siri says: "2 days to review: Monday 7 December and Tuesday 8
    /// December."
    var spokenSummary: LocalizedStringResource {
        let names = ListFormatter.localizedString(byJoining: days.map { SpokenDay.name($0) })
        let summary: LocalizedStringResource = switch days.count {
        case 0: "Every day is reviewed."
        case 1: "1 day to review: \(names)."
        default: "\(days.count) days to review: \(names)."
        }
        return summary.saying(mayBeOutdated: mayBeOutdated)
    }
}

nonisolated private extension LocalizedStringResource {
    /// With a last sentence for data that may be old: a read never waits for
    /// iCloud, as a write does.
    func saying(mayBeOutdated: Bool) -> LocalizedStringResource {
        guard mayBeOutdated else { return self }
        var resource: LocalizedStringResource = "\(self) Your other devices' latest changes may not be here yet."
        resource.locale = locale
        return resource
    }
}

/// How Siri says days and times.
nonisolated enum SpokenDay {
    /// "Tuesday 8 December" (en_GB), "Tuesday, December 8" (en_US).
    static func name(_ day: CalendarDay, locale: Locale = .current, calendar: Calendar = .current) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(locale)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return day.start(in: calendar).formatted(style)
    }

    /// "at 9:00", or "at 0:30 on Wednesday" for a minute after `day`'s
    /// midnight, which falls on the next date.
    static func at(_ minute: Int, on day: CalendarDay, locale: Locale = .current, calendar: Calendar = .current) -> String {
        let time = TimelineHours.label(forMinute: minute, locale: locale)
        guard minute >= 24 * 60 else { return "at \(time)" }
        return "at \(time) on \(weekday(day.adding(days: minute / (24 * 60)), locale: locale, calendar: calendar))"
    }

    /// "Tuesday".
    static func weekday(_ day: CalendarDay, locale: Locale = .current, calendar: Calendar = .current) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.wide).locale(locale)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return day.start(in: calendar).formatted(style)
    }
}

/// The per-device Settings the actions read, afresh on every call: the
/// timeline's day, the working hours, the evening start and the planning day.
nonisolated struct PlannerSettings: Sendable, Equatable {
    var timeline: TimelineHours
    var working: WorkingHours
    var evening: EveningTime
    /// Which goal week and month a goal is in.
    var planningDay: PlanningDay = .default

    /// As `DayPage`'s `@AppStorage` reads them, defaults included.
    static func stored(in defaults: UserDefaults = .standard) -> PlannerSettings {
        PlannerSettings(
            timeline: .stored(in: defaults),
            working: WorkingHours(
                start: defaults.object(forKey: WorkingHours.startKey) as? Int ?? WorkingHours.defaultStart,
                end: defaults.object(forKey: WorkingHours.endKey) as? Int ?? WorkingHours.defaultEnd
            ),
            evening: .stored(in: defaults),
            planningDay: .stored(in: defaults)
        )
    }
}

/// The calendar as the actions see it: `CalendarEventStore` in the app.
/// `access` is read on every call, so a grant made meanwhile counts; it
/// never asks for access.
struct PlannerCalendar {
    var access: () -> CalendarAccess
    /// The events of a day's hours, as `CalendarEventStore.events(on:hours:)`.
    var events: (CalendarDay, TimelineHours) -> [CalendarEvent]

    static let unavailable = PlannerCalendar(access: { .notDetermined }, events: { _, _ in [] })
}

/// iCloud as the actions see it: the app's `StoreSyncRefresher`, in the builds
/// that sync.
struct PlannerSync {
    /// Asks iCloud for other devices' changes, unless the store heard from it
    /// in the last minute. A write then waits for them (`isImportHolding`).
    var refresh: () -> Void
    /// Whether other devices' latest changes may not be here yet.
    var isBehind: () -> Bool
}

extension PlannerSync {
    /// With no refresher, in a build that doesn't sync, there are no other
    /// devices to hear from.
    init(_ refresher: StoreSyncRefresher?) {
        refresh = { refresher?.askIfDue() }
        isBehind = { refresher?.isBehind ?? false }
    }
}

/// The parts of a goal read that cost the most, each done once per call
/// however many goals or tasks it returns. The app uses these defaults;
/// tests count them.
struct GoalReads {
    /// Walks the goal's sub-goals and all their tasks.
    var progress: (Goal) -> GoalProgress = { $0.progress }
    /// Every goal that isn't gone, in one fetch: `isGone` for a whole list.
    /// Unlike a fetch of the goals themselves, it leaves out one whose
    /// insert was undone after a failed save.
    var present: (ModelContext) throws -> Set<PersistentIdentifier> = {
        Set(try $0.fetchIdentifiers(FetchDescriptor<Goal>()))
    }
}

/// What an action refuses with, worded for Siri to say. Associated values
/// rather than text, so callers compare them whatever the device's language.
nonisolated enum PlannerError: Error, Equatable, CustomLocalizedStringResourceConvertible {
    /// The store didn't open (`AppStore`), so there's nothing to read or
    /// write; checked before anything else.
    case storeUnavailable
    case blankTitle
    case notSaved
    /// No such task, or it was deleted.
    case taskNotFound
    /// Done (`done`) or cancelled; the task's title.
    case taskClosed(String, done: Bool)
    /// The task's title, and the day of its earliest open block today or later.
    case alreadyPlanned(String, on: CalendarDay)
    /// A day before the calendar's today.
    case dayOver(CalendarDay)
    /// The day asked for, and the timeline day the start falls in.
    case dayMismatch(CalendarDay, startDay: CalendarDay)
    /// A start outside the day's 24 hours from its day start.
    case outsideDay(CalendarDay, TimelineHours)
    /// A block that would end after the day does.
    case runsPastDayEnd(CalendarDay, TimelineHours)
    /// A start before now, on today.
    case startPassed(minute: Int)
    /// A length outside a minute to a day.
    case invalidMinutes
    /// No length given and no estimate: the intent asks, never guesses.
    case needsMinutes
    /// `Todo.plan` refused for a reason no check names.
    case notPlanned
    /// The task's title, and the day of its earliest open block after the
    /// Timeline's today: later days have no checkbox.
    case plannedLater(String, on: CalendarDay)
    /// `Todo.complete` refused for a reason no check names.
    case notCompleted
    /// No such goal, or it was deleted.
    case goalNotFound
    /// Achieved, continued, sent back or dropped; the goal's title. A
    /// closed goal's finished tasks are its record, so nothing joins it.
    case goalClosed(String)
    case blankGoalTitle
    /// A week or month New Goal doesn't offer (`GoalPeriod.choices`).
    case periodNotOffered(Horizon)
    /// The parent's title: not of a longer horizon, or its month starts after
    /// the goal's week ends (`Goal.parentCandidates(for:period:from:planningDay:)`).
    case parentDoesntFit(String)
    case goalNotSaved
    /// The goal's title: a project has no next week or month.
    case cannotContinueProject(String)
    /// The goal's title.
    case noParentToReturnTo(String)
    /// `Goal.close` refused for a reason no check names.
    case goalNotClosed
    /// The goal's title: what Close Goal asked about changed before the
    /// write (sync), so the yes doesn't cover it.
    case closeChanged(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .storeUnavailable: "Daily Planner couldn't open your data. Open the app, then try again."
        case .blankTitle: "A task needs a title."
        case .notSaved: "Daily Planner couldn't save the task. Try again."
        case .taskNotFound: "That task isn't in Daily Planner any more."
        case .taskClosed(let title, done: true): "“\(title)” is already done."
        case .taskClosed(let title, done: false): "“\(title)” was cancelled."
        case .alreadyPlanned(let title, let day): "“\(title)” is already planned on \(SpokenDay.name(day))."
        case .dayOver(let day): "\(SpokenDay.name(day)) is over. Plan on today or a later day."
        case .dayMismatch(let day, let startDay):
            "That time is on \(SpokenDay.name(startDay)), not \(SpokenDay.name(day))."
        case .outsideDay(let day, let hours):
            """
            That time isn't in \(SpokenDay.name(day)), which runs from \(TimelineHours.label(forHour: hours.start)) \
            to \(TimelineHours.label(forHour: hours.end)).
            """
        case .runsPastDayEnd(let day, let hours):
            "That would run past the end of \(SpokenDay.name(day)) at \(TimelineHours.label(forHour: hours.end))."
        case .startPassed(let minute): "\(TimelineHours.label(forMinute: minute)) has already passed."
        case .invalidMinutes: "A block lasts from 1 minute to 24 hours."
        case .needsMinutes: "How many minutes will it take?"
        case .notPlanned: "Daily Planner couldn't plan the task."
        case .plannedLater(let title, let day):
            "“\(title)” is planned for \(SpokenDay.name(day)), so it can't be ticked off yet. You can tick it off that day."
        case .notCompleted: "Daily Planner couldn't complete the task."
        case .goalNotFound: "That goal isn't in Daily Planner any more."
        case .goalClosed(let title): "“\(title)” is already closed."
        case .blankGoalTitle: "A goal needs a title."
        case .periodNotOffered(.week): "A weekly goal can be for this week or next week."
        case .periodNotOffered(.month): "A monthly goal can be for this month or one of the next two."
        case .periodNotOffered(.project): "A project has no week or month."
        case .parentDoesntFit(let title): "“\(title)” can't hold a goal for that period."
        case .goalNotSaved: "Daily Planner couldn't save the goal. Try again."
        case .cannotContinueProject(let title): "“\(title)” is a project, so it has no next week or month to continue in."
        case .noParentToReturnTo(let title): "“\(title)” isn't under another goal, so its work can't go back to one."
        case .goalNotClosed: "Daily Planner couldn't close the goal."
        case .closeChanged(let title): "“\(title)” changed meanwhile. Try again."
        }
    }
}

/// The reads and writes Siri, Shortcuts and (later) the Mac's MCP server make,
/// through the app's own model calls, so they keep the app's rules.
///
/// Works on the main context, whose saves run `SyncRepair`. Save policy:
/// save what the model call doesn't (`Todo.capture` saves itself); never
/// `rollback()`, which would discard every other pending edit in the shared
/// context; on a failed save, log the operation and the error's domain and
/// code, never a title, and throw `.notSaved`.
///
/// Every model call gets `clock.today`, the calendar date, never
/// `timelineToday`, after `clock.refresh()`: a background intent gets no
/// `scenePhase` change. The one exception is Plan Task with a start on
/// `timelineToday` (`today(for:startMinute:)`).
@MainActor
final class PlannerActions {
    private let openContext: () -> ModelContext?
    private let clock: DayClock
    private let isImportHolding: () -> Bool
    private let sleep: (Duration) async throws -> Void
    private let settings: () -> PlannerSettings
    private let calendar: PlannerCalendar
    private let sync: PlannerSync
    private let goalReads: GoalReads
    /// The tasks whose completion is pending in memory after a failed save,
    /// with the day a block was ticked off on (nil: from the backlog). Empty
    /// again once the context saves, whoever saves it (`forgetRetries`).
    private var unsavedCompletions: [UUID: CalendarDay?] = [:]
    private var saveObserver: NSObjectProtocol?
    /// The goals whose close is pending in memory after a failed save, with
    /// what that close was and when it was made. Emptied the same way.
    private var unsavedCloses: [UUID: (preview: ClosePreview, closedAt: Date?)] = [:]
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "PlannerActions")

    /// The store's context, or `.storeUnavailable` while it isn't open. Each
    /// public method reads it first, so that error comes before any about the
    /// request.
    private var context: ModelContext {
        get throws {
            guard let context = openContext() else { throw PlannerError.storeUnavailable }
            return context
        }
    }

    /// `context` is read on every call, so the one instance registered at
    /// launch works once a retry opens the store. `isImportHolding` is
    /// `LaunchImportWatch`'s hold or `StoreSyncRefresher`'s in the app; `sleep`
    /// and `goalReads` are for tests.
    init(
        context: @autoclosure @escaping () -> ModelContext?, clock: DayClock, isImportHolding: @escaping () -> Bool,
        sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        settings: @escaping () -> PlannerSettings = { .stored() }, calendar: PlannerCalendar = .unavailable,
        sync: PlannerSync = PlannerSync(nil), goalReads: GoalReads = GoalReads()
    ) {
        openContext = context
        self.clock = clock
        self.isImportHolding = isImportHolding
        self.sleep = sleep
        self.settings = settings
        self.calendar = calendar
        self.sync = sync
        self.goalReads = goalReads
    }

    // MARK: Writes

    /// Adds a task to the end of the backlog, with its notes and its goal in
    /// the same save. A blank title is refused before the write gate, so Siri
    /// asks again at once rather than after a held import; the goal is
    /// checked after it, since it can arrive in the import: it must be open.
    func addTask(title: String, estimateMinutes: Int?, notes: String?, goalID: UUID? = nil) async throws -> TaskInfo {
        let context = try self.context
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PlannerError.blankTitle }
        try await prepareWrite()
        let goal = try goalID.map(openGoal)
        let todo: Todo?
        do {
            todo = try Todo.capture(
                title: title, estimateMinutes: estimateMinutes, notes: notes ?? "", goal: goal, in: context
            )
        } catch {
            logFailure("add task", error)
            throw PlannerError.notSaved
        }
        guard let todo else { throw PlannerError.blankTitle }
        return try info(todo, blocks: [])
    }

    /// Ticks a task off as the app's own checkboxes do. An open block on the
    /// Timeline's today (the evening's day at 00:30) is marked done, the
    /// first in the Timeline's order if a stale plan left two; a backlog
    /// task is completed through `Todo.complete`, which leaves a missed
    /// block on an earlier day open for its review. A task planned on a
    /// later day is refused, naming the day: later days have no checkbox.
    /// Its blocks are those on any copy of it (`taskBlocks`).
    ///
    /// A failed save leaves the completion pending in memory, where the task
    /// now reads as done; a retry for that task, while it still reads as done
    /// and nothing else has saved it, tries the save again rather than
    /// calling it already done.
    func completeTask(id: UUID) async throws -> CompletedTask {
        let context = try self.context
        try await prepareWrite()
        let fetched = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { $0.id == id }))
        guard let todo = try canonical(fetched.filter { !$0.isGone }).first else { throw PlannerError.taskNotFound }
        let blocks = try taskBlocks([id])[id, default: []]
        // Retried only while the task still reads as done: a later save may
        // have stored the completion and the task been reopened or cancelled
        // since, and then this is a fresh Complete.
        if unsavedCompletions[id] != nil, todo.completedAt == nil || todo.cancelledAt != nil {
            unsavedCompletions.removeValue(forKey: id)
        } else if let tickedOn = unsavedCompletions[id] {
            do {
                try context.save()
            } catch {
                logFailure("complete task", error)
                throw PlannerError.notSaved
            }
            unsavedCompletions.removeValue(forKey: id)
            return CompletedTask(task: try info(todo, blocks: blocks), tickedOn: tickedOn)
        }
        if todo.cancelledAt != nil { throw PlannerError.taskClosed(todo.title, done: false) }
        if todo.completedAt != nil { throw PlannerError.taskClosed(todo.title, done: true) }
        let timelineToday = clock.timelineToday
        let open = blocks.filter(\.isOpen)
        if let merged = (MergedBlock.timeline(on: timelineToday, from: open) + MergedBlock.anytime(on: timelineToday, from: open)).first {
            // Ticked where it was read: on the day and at the time the copies
            // merge to, which the copy that stays may not hold yet.
            merged.apply()
            merged.block.markDone(at: clock.currentDate)
            // `markDone` completes the copy of the task the block hangs on,
            // which may be another.
            if todo.completedAt == nil { todo.completedAt = clock.currentDate }
            do {
                try context.save()
            } catch {
                logFailure("complete task", error)
                keepForRetry(completionOf: id, tickedOn: timelineToday, in: context)
                throw PlannerError.notSaved
            }
            return CompletedTask(task: try info(todo, blocks: blocks), tickedOn: timelineToday)
        }
        if let later = open.map(\.day).filter({ $0 > timelineToday }).min() {
            throw PlannerError.plannedLater(todo.title, on: later)
        }
        let putBack = try settleCopies(of: todo, today: clock.today)
        let completed: Bool
        do {
            completed = try todo.complete(today: clock.today, now: clock.currentDate, in: context)
        } catch {
            logFailure("complete task", error)
            keepForRetry(completionOf: id, tickedOn: nil, in: context)
            throw PlannerError.notSaved
        }
        guard completed else {
            putBack()
            throw PlannerError.notCompleted
        }
        return CompletedTask(task: try info(todo, blocks: blocks), tickedOn: nil)
    }

    /// Keeps a completion whose save failed, so a retry saves it and says
    /// the day it was ticked on.
    private func keepForRetry(completionOf id: UUID, tickedOn: CalendarDay?, in context: ModelContext) {
        unsavedCompletions.updateValue(tickedOn, forKey: id)
        forgetRetries(onceSaved: context)
    }

    /// Keeps failed writes for a retry only until `context` next saves: any
    /// save, such as an edit's in the app, stores them with it, and then the
    /// task is already done and the goal already closed.
    private func forgetRetries(onceSaved context: ModelContext) {
        guard saveObserver == nil else { return }
        saveObserver = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: .main) {
            [weak self] _ in
            MainActor.assumeIsolated {
                self?.unsavedCompletions.removeAll()
                self?.unsavedCloses.removeAll()
            }
        }
    }

    /// Puts an open task under an open goal, or under none with nil, through
    /// `Todo.setGoal`, then saves, which `setGoal` doesn't. A closed goal is
    /// refused: its finished tasks are its record. A task already on that
    /// goal is a success. Saves whenever the context holds changes, so a
    /// retry after a failed save saves the pending change rather than
    /// reporting it done.
    func setTaskGoal(taskID: UUID, goalID: UUID?) async throws -> TaskInfo {
        let context = try self.context
        try await prepareWrite()
        let fetched = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { $0.id == taskID }))
        guard let todo = try canonical(fetched.filter { !$0.isGone }).first else { throw PlannerError.taskNotFound }
        if todo.cancelledAt != nil { throw PlannerError.taskClosed(todo.title, done: false) }
        if todo.completedAt != nil { throw PlannerError.taskClosed(todo.title, done: true) }
        let goal = try goalID.map(openGoal)
        let blocks = try taskBlocks([taskID])[taskID, default: []]
        todo.setGoal(goal)
        if context.hasChanges {
            do {
                try context.save()
            } catch {
                logFailure("set task goal", error)
                throw PlannerError.notSaved
            }
        }
        return try info(todo, blocks: blocks)
    }

    /// Creates a goal through `Goal.create`, which saves, as New Goal does.
    /// A week or month is one New Goal offers (`GoalPeriod.choices`), the one
    /// holding `period`, or with none the one holding the standard day, so on
    /// the planning-day evening it's the week being planned. A project has no
    /// period, and ignores one given. A parent must be open and fit the
    /// period (`Goal.parentCandidates`), or it's refused rather than left
    /// out, as `Goal.create` would.
    ///
    /// The title and the period are checked before the write gate, so a bad
    /// request is refused at once; the period is worked out again after it,
    /// since the planning day and the evening start sync and can arrive in
    /// the import, and that one is written. Writes no `PeriodPlan`: a weekly
    /// session due stays due, and lists the goal as made for it ahead.
    func createGoal(title: String, horizon: Horizon, period: CalendarDay?, parentID: UUID?) async throws -> GoalInfo {
        let context = try self.context
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PlannerError.blankGoalTitle }
        clock.refresh()
        _ = try goalPeriod(horizon, holding: period, settings: settings())
        try await prepareWrite()
        // Read again: the planning day and the evening start sync, and can
        // arrive in the import.
        let settings = settings()
        let planningDay = settings.planningDay
        let period = try goalPeriod(horizon, holding: period, settings: settings)
        var parent: Goal?
        if let parentID {
            let candidate = try openGoal(id: parentID)
            let all = try canonicalGoals(context.fetch(FetchDescriptor<Goal>()))
            let fits = Goal.parentCandidates(for: horizon, period: period, from: all, planningDay: planningDay)
            guard fits.contains(where: { $0 === candidate }) else { throw PlannerError.parentDoesntFit(candidate.title) }
            parent = candidate
        }
        let goal: Goal?
        do {
            goal = try Goal.create(
                title: title, horizon: horizon, periodStart: period?.lowerBound, parent: parent, in: context
            )
        } catch {
            logFailure("create goal", error)
            throw PlannerError.goalNotSaved
        }
        guard let goal else { throw PlannerError.blankGoalTitle }
        return try goalInfoBuilder(afterSave: true).info(goal)
    }

    /// The week or month of `horizon` holding `day`, or the standard day,
    /// if New Goal offers it today; nil for a project.
    private func goalPeriod(
        _ horizon: Horizon, holding day: CalendarDay?, settings: PlannerSettings
    ) throws -> Range<CalendarDay>? {
        let day = day ?? PlanDay.standard(now: clock.currentDate, evening: settings.evening)
        guard let period = GoalPeriod.period(of: horizon, containing: day, planningDay: settings.planningDay) else {
            return nil
        }
        let offered = GoalPeriod.choices(for: horizon, today: clock.today, planningDay: settings.planningDay)
        guard offered.contains(period) else { throw PlannerError.periodNotOffered(horizon) }
        return period
    }

    /// What closing the goal with `outcome` would do, for Close Goal to ask
    /// about. Refuses a closed goal, Continue on a project, and Back to
    /// Parent without a parent, which `Goal.close` would only report as
    /// refused. A close whose save failed reads as pending, not refused.
    func closePreview(goalID: UUID, outcome: GoalCloseOutcome) throws -> ClosePreview {
        clock.refresh()
        let goal = try existingGoal(id: goalID)
        if let pending = pendingClose(goal, outcome) { return pending }
        return try closePreview(goal, outcome: outcome, planningDay: settings().planningDay)
    }

    /// Closes the goal as `confirmed` said, through `Goal.close`, which
    /// saves; Continue goes where the Goal screen's does
    /// (`Goal.continuationStart(today:planningDay:)`). After the write gate
    /// every check runs again and the preview is made afresh: if what was
    /// confirmed changed meanwhile (sync), it's refused, so a yes applies
    /// only to what it named.
    ///
    /// A failed save leaves the close pending in memory, where the goal now
    /// reads closed; closing it again with that outcome, while it still
    /// reads so, saves again.
    func closeGoal(_ confirmed: ClosePreview) async throws -> GoalInfo {
        let context = try self.context
        try await prepareWrite()
        let goal = try existingGoal(id: confirmed.goalID)
        if pendingClose(goal, confirmed.outcome) != nil {
            do {
                try context.save()
            } catch {
                logFailure("close goal", error)
                throw PlannerError.goalNotSaved
            }
            unsavedCloses.removeValue(forKey: goal.id)
            return try goalInfoBuilder(afterSave: true).info(goal)
        }
        let planningDay = settings().planningDay
        let preview = try closePreview(goal, outcome: confirmed.outcome, planningDay: planningDay)
        guard preview.confirms(confirmed) else { throw PlannerError.closeChanged(goal.title) }
        let closing: Goal.Closing
        do {
            closing = try goal.close(
                Goal.Outcome(confirmed.outcome),
                continuingAt: goal.continuationStart(today: clock.today, planningDay: planningDay),
                now: clock.currentDate, in: context
            )
        } catch {
            logFailure("close goal", error)
            unsavedCloses[goal.id] = (preview, goal.closedAt)
            forgetRetries(onceSaved: context)
            throw PlannerError.goalNotSaved
        }
        guard closing != .refused else { throw PlannerError.goalNotClosed }
        return try goalInfoBuilder(afterSave: true).info(goal)
    }

    /// The close of `goal` with `outcome` whose save failed. It's forgotten
    /// once a save stores it (`forgetRetries`), or once the goal no longer
    /// reads closed by it (reopened, or closed again since), and a close is
    /// then a fresh one. Asking about another outcome leaves it, so the one
    /// that failed can still be saved.
    private func pendingClose(_ goal: Goal, _ outcome: GoalCloseOutcome) -> ClosePreview? {
        guard let unsaved = unsavedCloses[goal.id] else { return nil }
        guard goal.outcomeRaw == unsaved.preview.outcome.rawValue, goal.closedAt == unsaved.closedAt else {
            unsavedCloses.removeValue(forKey: goal.id)
            return nil
        }
        guard unsaved.preview.outcome == outcome else { return nil }
        var pending = unsaved.preview
        pending.isPending = true
        return pending
    }

    private func closePreview(_ goal: Goal, outcome: GoalCloseOutcome, planningDay: PlanningDay) throws -> ClosePreview {
        guard goal.isOpen else { throw PlannerError.goalClosed(goal.title) }
        let destination: ClosePreview.Destination
        switch outcome {
        case .achieved:
            destination = goal.parent.map { .goal($0.id, $0.title) } ?? .noGoal
        case .returned:
            guard let parent = goal.parent else { throw PlannerError.noParentToReturnTo(goal.title) }
            destination = .goal(parent.id, parent.title)
        case .dropped:
            destination = .noGoal
        case .continued:
            guard goal.horizon != .project,
                  let start = goal.continuationStart(today: clock.today, planningDay: planningDay)
            else { throw PlannerError.cannotContinueProject(goal.title) }
            let current = GoalPeriod.period(of: goal.horizon, containing: clock.today, planningDay: planningDay)
            destination = .continuation(
                goal.horizon, start: start, isCurrent: start == current?.lowerBound, parentID: goal.parent?.id
            )
        }
        return ClosePreview(
            goalID: goal.id, title: goal.title, outcome: outcome,
            openTasks: (goal.todos ?? []).filter(\.isOpen).count,
            openSubGoals: (goal.children ?? []).filter(\.isOpen).count,
            destination: destination
        )
    }

    /// The lengths a block may have, given or from the estimate.
    static let minutesRange = 1...(24 * 60)

    /// Turns an intent's dates into `planTask`'s day and minute, with this
    /// device's day start: `start`'s day is the timeline day holding it,
    /// and its minute counts from that day's midnight (00:30 after a 6:00
    /// day is 1470). `day` is the calendar date of its `Date`; given with a
    /// start, the two must agree. With no start, the minute is nil (anytime).
    /// Reads no task, but says first when there's no store to plan in.
    func placement(day: Date?, start: Date?) throws -> (day: CalendarDay?, startMinute: Int?) {
        _ = try context
        let date = day.map { CalendarDay($0) }
        guard let start else { return (date, nil) }
        let startDay = settings().timeline.day(containing: start)
        let minute = TimelineGeometry.minute(of: start, on: startDay) ?? TimelineGeometry.minute(of: start)
        if let date, date != startDay { throw PlannerError.dayMismatch(date, startDay: startDay) }
        return (startDay, minute)
    }

    /// Plans an open task on `day` (the standard day when nil), at
    /// `startMinute` or anytime, for `minutes` or else its estimate, through
    /// `Todo.plan`, which saves. Never writes an estimate it wasn't given:
    /// with neither, it throws `.needsMinutes` for the intent to ask.
    ///
    /// Refuses what the app wouldn't place: a day before today, a start
    /// outside the day's 24 hours from its day start or before now on today,
    /// where today is still the evening's day for a start on it between
    /// midnight and the day start (`today(for:startMinute:)`); a block running
    /// past the day's end, a length outside a minute to a day, and a task that
    /// is gone, closed or already planned. The request's own checks run before
    /// the write gate too, so a bad one is refused at once; the task's only
    /// after it, since the task or its estimate can arrive in the import the
    /// gate waits for.
    func planTask(id: UUID, on requested: CalendarDay?, startMinute: Int?, minutes: Int?) async throws -> PlanItemInfo {
        let context = try self.context
        clock.refresh()
        _ = try checkedDay(requested, startMinute: startMinute, minutes: minutes, settings: settings())
        try await prepareWrite()
        // Read again: the evening start syncs, and can arrive in the import.
        let settings = settings()
        let (todo, blocks, day, length, today) = try checked(
            id: id, on: requested, startMinute: startMinute, minutes: minutes, settings: settings
        )
        let putBack = try settleCopies(of: todo, today: today)
        let block: Block?
        do {
            block = try todo.plan(on: day, startMinute: startMinute, minutes: length, today: today, in: context)
        } catch {
            putBack()
            logFailure("plan task", error)
            throw PlannerError.notSaved
        }
        if block == nil { putBack() }
        guard let block else {
            // Says why, if a check can; the state may have moved meanwhile.
            _ = try checked(id: id, on: requested, startMinute: startMinute, minutes: minutes, settings: settings)
            throw PlannerError.notPlanned
        }
        // One copy looks nothing up, so this can't fail after the save.
        let planned = (try? MergedBlock(copies: [block])).map { blocks + [$0] } ?? blocks
        return planItem(block, task: try info(todo, today: today, blocks: planned))
    }

    /// The request's checks, which read no task: the length if given, the
    /// day, and the start within the day's hours. Returns the day, and the
    /// `today` it was checked against.
    private func checkedDay(
        _ requested: CalendarDay?, startMinute: Int?, minutes: Int?, settings: PlannerSettings
    ) throws -> (day: CalendarDay, today: CalendarDay) {
        if let minutes, !Self.minutesRange.contains(minutes) { throw PlannerError.invalidMinutes }
        let day = requested ?? PlanDay.standard(now: clock.currentDate, evening: settings.evening)
        let today = today(for: day, startMinute: startMinute)
        guard day >= today else { throw PlannerError.dayOver(day) }
        let hours = settings.timeline
        if let startMinute, !(hours.startMinute..<hours.endMinute).contains(startMinute) {
            throw PlannerError.outsideDay(day, hours)
        }
        return (day, today)
    }

    /// The "today" a Plan Task request is checked and planned with. Between
    /// midnight and the day start the night still belongs to the evening's
    /// day, as on the Today page, so a start on that day counts from it.
    /// Anything else counts from the calendar date, so an anytime task on the
    /// evening's day is refused: that day is over.
    private func today(for day: CalendarDay, startMinute: Int?) -> CalendarDay {
        startMinute != nil && day == clock.timelineToday ? day : clock.today
    }

    /// Every check, in order: the request's, then the task's, then the
    /// block's end and, on today, its start against now. Returns the task's
    /// blocks (`taskBlocks`) for the answer (`info`), and `today`
    /// (`today(for:startMinute:)`) for `Todo.plan` to use the same one.
    private func checked(
        id: UUID, on requested: CalendarDay?, startMinute: Int?, minutes: Int?, settings: PlannerSettings
    ) throws -> (todo: Todo, blocks: [MergedBlock], day: CalendarDay, minutes: Int, today: CalendarDay) {
        let (day, today) = try checkedDay(requested, startMinute: startMinute, minutes: minutes, settings: settings)
        let fetched = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { $0.id == id }))
        guard let todo = try canonical(fetched.filter { !$0.isGone }).first else { throw PlannerError.taskNotFound }
        if todo.cancelledAt != nil { throw PlannerError.taskClosed(todo.title, done: false) }
        if todo.completedAt != nil { throw PlannerError.taskClosed(todo.title, done: true) }
        let blocks = try taskBlocks([id])[id, default: []]
        if let planned = plannedDay(blocks, today: today) {
            throw PlannerError.alreadyPlanned(todo.title, on: planned)
        }
        guard let length = minutes ?? todo.estimateMinutes else { throw PlannerError.needsMinutes }
        guard Self.minutesRange.contains(length) else { throw PlannerError.invalidMinutes }
        if let startMinute {
            // Subtracted, not added, as `Todo.plan` does.
            guard length <= settings.timeline.endMinute - startMinute else {
                throw PlannerError.runsPastDayEnd(day, settings.timeline)
            }
            if day == today, let nowMinute = TimelineGeometry.minute(of: clock.currentDate, on: day),
               startMinute < nowMinute {
                throw PlannerError.startPassed(minute: startMinute)
            }
        }
        return (todo, blocks, day, length, today)
    }

    /// The earliest day an open one of an open task's `blocks` (`taskBlocks`)
    /// holds it on; nil when it's in the backlog. Goes beyond
    /// `Todo.isPlannable`: between midnight and the day start, a timed block
    /// on the evening's day holds its task until it ends, or a second plan
    /// for the new date would leave two open blocks. A missed one, or one for
    /// any time that day, doesn't: that day is over.
    private func plannedDay(_ blocks: [MergedBlock], today: CalendarDay) -> CalendarDay? {
        let evening = clock.timelineToday
        let nowMinute = TimelineGeometry.minute(of: clock.currentDate, on: evening)
        return blocks.filter { block in
            guard block.isOpen else { return false }
            if block.day >= today { return true }
            guard block.day == evening, let nowMinute, let startMinute = block.startMinute else { return false }
            // No sum with the start: a corrupt synced one can be huge.
            return startMinute > nowMinute - block.clampedPlannedMinutes
        }.map(\.day).min()
    }

    /// Before `Todo.plan` or `Todo.complete` on a task the checks found in the
    /// backlog: gives the copies of its blocks that are still open on `today`
    /// or later the values they merge to, as the repair will. Those two read
    /// the copies as stored, so one the repair hasn't merged yet, or won't
    /// (one `copyID`), would have them refuse. Saved with the write that
    /// follows; returns how to take it back when there's none.
    private func settleCopies(of todo: Todo, today: CalendarDay) throws -> () -> Void {
        guard !todo.isPlannable(today: today) else { return {} }
        var takeBack: [() -> Void] = []
        let copies = (todo.blocks ?? []).filter { $0.isOpen && $0.day >= today }
        let merged = Dictionary(grouping: try canonicalBlocks(ids: copies.map(\.id)), by: \.id)
        for copy in copies {
            let stored = try MergedBlock(copies: [copy])
            merged[copy.id]?.first?.apply(to: copy)
            takeBack.append { stored?.apply() }
        }
        return { for undo in takeBack { undo() } }
    }

    // MARK: Reads

    /// For a read whose result Siri says or an agent gets, not one that fills
    /// a picker: whether to say that the data may be old. It doesn't wait,
    /// but asks as a write does, so the next read or write has the changes.
    private func mayBeOutdated() -> Bool {
        sync.refresh()
        return sync.isBehind()
    }

    /// `day`'s plan, the Timeline's today when nil, with Plan's capacity on
    /// the calendar's `today`: a timeline day before it (the evening's day at
    /// 00:30) is over, with no free time. Calendar events take free time
    /// only with full access; without it they aren't read at all.
    func dayPlan(on requested: CalendarDay?) throws -> DayPlan {
        let context = try self.context
        let mayBeOutdated = mayBeOutdated()
        clock.refresh()
        let settings = settings()
        let day = requested ?? clock.timelineToday
        let today = clock.today
        let dayNumber = day.number
        let onDay = try context.fetch(FetchDescriptor<Block>(predicate: #Predicate { $0.dayNumber == dayNumber }))
        let blocks = try canonicalBlocks(ids: onDay.map(\.id)).filter { $0.day == day }
        let items = try planItems(MergedBlock.timeline(on: day, from: blocks) + MergedBlock.anytime(on: day, from: blocks))
        let isPast = day < today
        let eventsCounted = calendar.access() == .granted
        let capacity: DayCapacity
        if isPast {
            let counted = settings.working.counted(within: settings.timeline)
            capacity = DayCapacity(planned: [], counting: counted, from: counted.upperBound)
        } else {
            let busy = eventsCounted
                ? DayEvents(events: calendar.events(day, settings.timeline), on: day, hours: settings.timeline).busy : []
            capacity = MergedBlock.capacity(
                on: day, from: blocks, today: today, now: clock.currentDate, timeline: settings.timeline,
                working: settings.working, busy: busy
            )
        }
        return DayPlan(
            day: day, items: items, capacity: capacity, eventsCounted: eventsCounted, isPast: isPast,
            mayBeOutdated: mayBeOutdated
        )
    }

    /// The blocks with these ids, in the order of `ids`, whatever their
    /// outcome (a saved shortcut may hold one reviewed since); unknown and
    /// deleted ones left out, and one per id: the copy `SyncRepair` keeps.
    func planItems(ids: [UUID]) throws -> [PlanItemInfo] {
        clock.refresh()
        let byID = Dictionary(try canonicalBlocks(ids: ids).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return try planItems(ids.compactMap { byID[$0] })
    }

    /// One block per id, merged from every copy of it on any day as
    /// `SyncRepair` will merge them (`MergedBlock`), so a block sync copied
    /// onto two days is on one only, with the outcome and the time it keeps.
    /// Deleted ones dropped first, as `canonical(_:)` does for tasks.
    private func canonicalBlocks(ids: [UUID]) throws -> [MergedBlock] {
        let context = try self.context
        let copies = try context.fetch(FetchDescriptor<Block>(predicate: #Predicate { ids.contains($0.id) }))
        let unsaved = context.hasChanges
        let present = copies.filter { !$0.isDeleted && !(unsaved && $0.isGone) }
        return try Dictionary(grouping: present, by: \.id).values.compactMap { try MergedBlock(copies: $0) }
    }

    /// The blocks of the tasks with these ids, by the task's id, each merged
    /// from its copies (`canonicalBlocks`).
    ///
    /// **Whose a block is, when a task has copies too:** it belongs to the
    /// task whose id its own task has, so to the copy of that task
    /// `canonical(_:)` keeps, whichever copy it hangs on. By id and not by
    /// the relationship, since devices can keep different copies: Undo
    /// restores a task with its old creation date too, and that tie goes by
    /// `persistentModelID`, which each device makes its own.
    ///
    /// Complete Task, Plan Task, what Siri suggests, the backlog and a task's
    /// status all read a task's blocks here, never `Todo.blocks`, so they
    /// can't disagree on whether it's planned.
    private func taskBlocks(_ ids: [UUID]) throws -> [UUID: [MergedBlock]] {
        let copies = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { ids.contains($0.id) }))
        let blockIDs = copies.filter { !$0.isDeleted }.flatMap { ($0.blocks ?? []).map(\.id) }
        var owned: [UUID: [MergedBlock]] = [:]
        for block in try canonicalBlocks(ids: blockIDs) {
            guard let id = block.todo?.id else { continue }
            owned[id, default: []].append(block)
        }
        return owned
    }

    /// The backlog as planning lists it: the tasks marked for a day first, by
    /// that day, then the rest in backlog order. `limit` keeps the first ones
    /// (nil: all). With `goalID`, only that open goal's own tasks, as its
    /// Goal screen lists them (not its sub-goals').
    func backlog(limit: Int?, goalID: UUID? = nil) throws -> BacklogPage {
        _ = try context
        let mayBeOutdated = mayBeOutdated()
        let goal = try goalID.map(openGoal)
        let open = try openTodos()
        let blocks = try taskBlocks(open.map(\.id))
        var ordered = suggested(from: open, blocks: blocks)
        if let goal { ordered = ordered.filter { $0.goal?.id == goal.id } }
        let tasks = try infos(ordered.prefix(max(0, limit ?? ordered.count)), blocks: blocks)
        return BacklogPage(tasks: tasks, total: ordered.count, mayBeOutdated: mayBeOutdated)
    }

    /// The tasks with these ids, in the order of `ids`; unknown and deleted
    /// ones left out. A duplicated id gives one task: the copy
    /// `canonical(_:)` keeps.
    func tasks(ids: [UUID]) throws -> [TaskInfo] {
        let context = try self.context
        clock.refresh()
        let fetched = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { ids.contains($0.id) }))
        let byID = Dictionary(
            try canonical(fetched.filter { !$0.isGone }).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
        )
        return try infos(ids.compactMap { byID[$0] }, blocks: try taskBlocks(ids))
    }

    /// Open tasks whose title contains `text`, case and diacritics aside:
    /// the suggested ones first, in their order, then the planned ones in
    /// backlog order.
    func tasks(matching text: String) throws -> [TaskInfo] {
        let open = try openTodos()
        let blocks = try taskBlocks(open.map(\.id))
        let first = suggested(from: open, blocks: blocks)
        let firstIDs = Set(first.map(\.id))
        let others = open.filter { !firstIDs.contains($0.id) }.sorted(by: Todo.isInBacklogOrder)
        return try infos((first + others).filter { $0.title.localizedStandardContains(text) }, blocks: blocks)
    }

    /// What Shortcuts and Siri offer to pick from, so the tasks you'd tick
    /// off come first: every open task once, in its first group of today's
    /// plan (an open block on the Timeline's today, in the Timeline's
    /// order), the backlog (in Get Backlog's order), and the later days' (by
    /// their earliest open block's day, then in backlog order).
    func suggestedTasks() throws -> [TaskInfo] {
        let open = try openTodos()
        let byID = Dictionary(open.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let timelineToday = clock.timelineToday
        let owned = try taskBlocks(open.map(\.id))
        let blocks = owned.values.joined().filter { $0.isOpen && $0.day >= timelineToday }
        let planned = (MergedBlock.timeline(on: timelineToday, from: blocks) + MergedBlock.anytime(on: timelineToday, from: blocks))
            .compactMap { $0.todo.flatMap { byID[$0.id] } }
        var earliest: [UUID: CalendarDay] = [:]
        for block in blocks where block.day > timelineToday {
            guard let id = block.todo?.id else { continue }
            earliest[id] = min(earliest[id] ?? block.day, block.day)
        }
        let later = earliest.compactMap { byID[$0.key] }.sorted { lhs, rhs in
            let (left, right) = (earliest[lhs.id]!, earliest[rhs.id]!)
            return left != right ? left < right : Todo.isInBacklogOrder(lhs, rhs)
        }
        var listed = Set<UUID>()
        let tasks = (planned + suggested(from: open, blocks: owned) + later).filter { listed.insert($0.id).inserted }
        return try infos(tasks, blocks: owned)
    }

    /// The backlog among `open`, marked tasks first (`Todo.preferredSplit`),
    /// going by their `blocks` (`taskBlocks`). Read the date first:
    /// `openTodos()` does.
    private func suggested(from open: [Todo], blocks: [UUID: [MergedBlock]]) -> [Todo] {
        let today = clock.today
        let backlog = open.filter { plannedDay(blocks[$0.id, default: []], today: today) == nil }
            .sorted(by: Todo.isInBacklogOrder)
        let split = Todo.preferredSplit(backlog) {
            $0.activePreferredDay(today: today, blocks: blocks[$0.id, default: []])
        }
        return split.marked + split.rest
    }

    /// Every open task, one per id, read on a fresh date. The copy that is
    /// the task is picked among all copies of its id, closed ones too, and
    /// kept only if it is open: lookup by id picks the same copy, so a task
    /// never shows open here and closed there. Closed copies of open ids
    /// are rare (an undo restoring a task another device closed), so the
    /// second fetch is mostly empty.
    private func openTodos() throws -> [Todo] {
        let context = try self.context
        clock.refresh()
        let open = try context.fetch(Todo.openDescriptor)
        let ids = open.map(\.id)
        let closedCopies = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate {
            ids.contains($0.id) && ($0.completedAt != nil || $0.cancelledAt != nil)
        }))
        return try canonical(open + closedCopies).filter { $0.completedAt == nil && $0.cancelledAt == nil }
    }

    /// The step every query's fetch goes through before anything else: drops
    /// models deleted in this context and keeps one copy per id, the earliest
    /// created, ties broken by `persistentModelID`. Duplicates come from
    /// `BacklogUndo` restoring a deleted task under its old id while another
    /// device still has the original.
    ///
    /// While the context has unsaved changes, a fetch can return a fresh,
    /// undeleted instance of a model deleted in it: probed, the first fetch
    /// after a failed `capture` returns its insert so, even once pending
    /// changes are processed (which empties `deletedModelsArray`). Only
    /// `isGone`, a fetch of its own per model, tells; it runs only then.
    private func canonical(_ todos: [Todo]) throws -> [Todo] {
        let unsaved = try context.hasChanges
        var kept: [UUID: Todo] = [:]
        var order: [UUID] = []
        for todo in todos where !todo.isDeleted && !(unsaved && todo.isGone) {
            if let current = kept[todo.id] {
                if (todo.createdAt, todo.persistentModelID) < (current.createdAt, current.persistentModelID) {
                    kept[todo.id] = todo
                }
            } else {
                kept[todo.id] = todo
                order.append(todo.id)
            }
        }
        return order.compactMap { kept[$0] }
    }

    // MARK: Goal reads

    /// Every open goal, in `GoalList`'s groups: this week's, this month's,
    /// projects, those still to come, then those left open from earlier;
    /// of `horizon` only when given. With `includeClosed`, closed goals
    /// follow, the latest closed first.
    func goals(horizon: Horizon?, includeClosed: Bool) throws -> GoalsPage {
        _ = try context
        let mayBeOutdated = mayBeOutdated()
        var page = try goals(horizon: horizon, includeClosed: includeClosed, titleContaining: nil)
        page.mayBeOutdated = mayBeOutdated
        return page
    }

    /// `goals(horizon:includeClosed:)`, of the goals whose title contains
    /// `text` when given: matched before their infos are built, since
    /// progress walks each goal's sub-goals.
    private func goals(horizon: Horizon?, includeClosed: Bool, titleContaining text: String?) throws -> GoalsPage {
        let context = try self.context
        clock.refresh()
        let all = try canonicalGoals(context.fetch(FetchDescriptor<Goal>()))
        let list = GoalList(goals: all, today: clock.today, planningDay: settings().planningDay)
        var groups: [(GoalsPage.Group, [Goal])] = [
            (.thisWeek, list.thisWeek.filter(\.isOpen)), (.thisMonth, list.thisMonth.filter(\.isOpen)),
            (.projects, list.projects), (.upcoming, list.upcoming), (.overdue, list.overdue),
        ]
        if includeClosed {
            let closed = all.filter { !$0.isOpen }.sorted {
                ($0.closedAt ?? .distantPast, $0.id.uuidString) > ($1.closedAt ?? .distantPast, $1.id.uuidString)
            }
            groups.append((.closed, closed))
        }
        let builder = try goalInfoBuilder()
        let sections = try groups.compactMap { group, goals -> GoalsPage.Section? in
            let kept = goals.filter {
                (horizon == nil || $0.horizon == horizon) && text.map($0.title.localizedStandardContains) != false
            }
            return kept.isEmpty ? nil : GoalsPage.Section(group: group, goals: try kept.map(builder.info))
        }
        return GoalsPage(sections: sections, horizon: horizon)
    }

    /// The days the evening review still has to see, oldest first: every
    /// past day with a block left unreviewed, and today from the evening
    /// start, as the evening session lists them (`PlanStep`, whose rule for
    /// planning today has no day to apply to here).
    func unreviewedDays() throws -> UnreviewedDays {
        let context = try self.context
        let mayBeOutdated = mayBeOutdated()
        clock.refresh()
        let today = clock.today
        let includingToday = PlanDay.standard(now: clock.currentDate, evening: settings().evening) > today
        let reviews = try context.fetch(FetchDescriptor<DayReview>())
        let blocks = try Block.reviewCandidates(before: includingToday ? today.next : today, reviews: reviews)
            .flatMap { try context.fetch(FetchDescriptor(predicate: $0)) }
        return UnreviewedDays(
            days: DayReview.unreviewedDays(blocks: blocks, reviews: reviews, today: today, includingToday: includingToday),
            mayBeOutdated: mayBeOutdated
        )
    }

    /// What Shortcuts offers to pick from: every open goal, in Get Goals'
    /// order.
    func suggestedGoals() throws -> [GoalInfo] {
        try goals(horizon: nil, includeClosed: false, titleContaining: nil).goals
    }

    /// Goals whose title contains `text`, case and diacritics aside: open
    /// ones in Get Goals' order, then closed ones.
    func goals(matching text: String) throws -> [GoalInfo] {
        try goals(horizon: nil, includeClosed: true, titleContaining: text).goals
    }

    /// The goals with these ids, in the order of `ids`, open or closed;
    /// unknown and deleted ones left out, and one per id
    /// (`canonicalGoals(_:)`).
    func goals(ids: [UUID]) throws -> [GoalInfo] {
        clock.refresh()
        let byID = Dictionary(
            try canonicalGoals(ids: ids).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
        )
        let builder = try goalInfoBuilder()
        return try ids.compactMap { byID[$0] }.map(builder.info)
    }

    /// The goal with `id`, which must be there and open.
    private func openGoal(id: UUID) throws -> Goal {
        let goal = try existingGoal(id: id)
        guard goal.isOpen else { throw PlannerError.goalClosed(goal.title) }
        return goal
    }

    private func existingGoal(id: UUID) throws -> Goal {
        guard let goal = try canonicalGoals(ids: [id]).first else { throw PlannerError.goalNotFound }
        return goal
    }

    /// Every copy of `ids`, one per id.
    private func canonicalGoals(ids: [UUID]) throws -> [Goal] {
        try canonicalGoals(context.fetch(FetchDescriptor<Goal>(predicate: #Predicate { ids.contains($0.id) })))
    }

    /// One copy per id, as `canonical(_:)` picks a task's: deleted ones
    /// dropped, then the earliest created, ties broken by
    /// `persistentModelID`. That is the copy `SyncRepair.mergeDuplicateGoals`
    /// keeps, so every device names the same one.
    private func canonicalGoals(_ goals: [Goal]) throws -> [Goal] {
        let context = try self.context
        // As in `canonical(_:)`, but one fetch for all of them.
        let present = context.hasChanges ? try goalReads.present(context) : nil
        var kept: [UUID: Goal] = [:]
        var order: [UUID] = []
        for goal in goals where !goal.isDeleted && present?.contains(goal.persistentModelID) != false {
            if let current = kept[goal.id] {
                if (goal.createdAt, goal.persistentModelID) < (current.createdAt, current.persistentModelID) {
                    kept[goal.id] = goal
                }
            } else {
                kept[goal.id] = goal
                order.append(goal.id)
            }
        }
        return order.compactMap { kept[$0] }
    }

    /// For one call: reads the date and planning day once. `afterSave` for
    /// the answer to a write (`GoalInfoBuilder.afterSave`).
    private func goalInfoBuilder(afterSave: Bool = false) throws -> GoalInfoBuilder {
        GoalInfoBuilder(
            context: try context, today: clock.today, planningDay: settings().planningDay, reads: goalReads,
            afterSave: afterSave
        )
    }

    // MARK: Write gate

    /// How often a write checks whether the import watch still holds.
    static let pollInterval: Duration = .milliseconds(250)
    /// How long a write waits at most: the hold's own cap lets go first; this
    /// bounds a hold that somehow doesn't.
    static let longestWait: Duration = LaunchImport.cap + .seconds(1)

    /// Runs before every write, which writes nothing until it returns: asks
    /// iCloud for changes if the store hasn't heard from it lately (`sync`),
    /// waits while it's still hearing from it, after that or after launch, so
    /// a write doesn't land on data an import is about to change, then reads
    /// the date afresh. Polls rather than observes: `isHolding` compares the
    /// time with the cap itself. A cancelled request (Siri or a shortcut giving
    /// up) throws out of the wait, and is checked once more before the write.
    private func prepareWrite() async throws {
        // A store that isn't open hears nothing from iCloud.
        _ = try context
        sync.refresh()
        var waited: Duration = .zero
        while isImportHolding(), waited < Self.longestWait {
            try await sleep(Self.pollInterval)
            waited += Self.pollInterval
        }
        clock.refresh()
        try Task.checkCancellation()
    }

    // MARK: Helpers

    /// In their order, each with the task it belongs to (`taskBlocks`), read
    /// once for the list; one whose task hasn't arrived yet is left out.
    private func planItems(_ blocks: [some DayBlock]) throws -> [PlanItemInfo] {
        let ids = blocks.compactMap { $0.todo?.id }
        let copies = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { ids.contains($0.id) }))
        let tasks = Dictionary(try canonical(copies).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let owned = try taskBlocks(ids)
        let goals = try goalInfoBuilder()
        return try blocks.compactMap { block in
            guard let hanging = block.todo else { return nil }
            return planItem(block, task: try info(tasks[hanging.id] ?? hanging, goals: goals, blocks: owned[hanging.id, default: []]))
        }
    }

    private func planItem(_ block: some DayBlock, task: TaskInfo) -> PlanItemInfo {
        PlanItemInfo(
            id: block.id, task: task, day: block.day, startMinute: block.startMinute,
            start: block.startMinute.map { TimelineGeometry.instant(minute: $0, on: block.day) },
            minutes: block.clampedPlannedMinutes, outcome: PlanItemOutcome(block)
        )
    }

    /// One builder for the list, so tasks sharing a goal build it once.
    /// `blocks` are the tasks' own (`taskBlocks`).
    private func infos(_ todos: some Sequence<Todo>, blocks: [UUID: [MergedBlock]]) throws -> [TaskInfo] {
        let goals = try goalInfoBuilder()
        return try todos.map { try info($0, goals: goals, blocks: blocks[$0.id, default: []]) }
    }

    /// `blocks` are the task's own (`taskBlocks`). A write reads them before
    /// it saves: afterwards an error would say the write failed, and SwiftData
    /// traps on a block it has to read again and can't. `goals` is the call's
    /// builder; a single task, the answer to a write, makes its own. `today`
    /// decides the status, the calendar date when nil.
    private func info(
        _ todo: Todo, goals: GoalInfoBuilder? = nil, today: CalendarDay? = nil, blocks: [MergedBlock]
    ) throws -> TaskInfo {
        let today = today ?? clock.today
        let status: TaskStatus = if todo.cancelledAt != nil {
            .cancelled
        } else if todo.completedAt != nil {
            .done
        } else if plannedDay(blocks, today: today) == nil {
            .backlog
        } else {
            .planned
        }
        return TaskInfo(
            id: todo.id, title: todo.title, notes: todo.notes, estimateMinutes: todo.estimateMinutes,
            status: status, markedFor: todo.activePreferredDay(today: today, blocks: blocks),
            goal: try todo.goal.flatMap { goal in
                let goals = try goals ?? goalInfoBuilder(afterSave: true)
                return try goals.isGone(goal) ? nil : goals.info(goal)
            }
        )
    }

    /// The operation and the error's domain and code, public so a
    /// sysdiagnose can say what failed; never a title.
    private func logFailure(_ operation: String, _ error: any Error) {
        let error = error as NSError
        Self.logger.error("""
            Saving \(operation, privacy: .public) failed: \(error.domain, privacy: .public) \
            \(error.code, privacy: .public)
            """)
    }
}

/// Makes `GoalInfo`s for one call: fetches which goals are continued, and
/// with unsaved changes which are still there, once, when first needed. It
/// builds each goal's info and its progress once, so tasks sharing a goal,
/// and goals sharing a parent, walk its sub-goals once.
@MainActor
private final class GoalInfoBuilder {
    /// How far up the parent chain goes: a week, its month, their project.
    static let parentLevels = 2

    private let context: ModelContext
    private let today: CalendarDay
    private let planningDay: PlanningDay
    private let reads: GoalReads
    /// What it describes is saved already: a status that can't be read is
    /// then unknown, since an error would say the write failed. In a read it
    /// throws.
    private let afterSave: Bool
    private var continuedIDs: Set<UUID>?
    private var present: Set<PersistentIdentifier>?
    private var built: [PersistentIdentifier: GoalInfo] = [:]
    /// Apart from `built`, which a parent isn't in: how far up its own chain
    /// goes depends on the goal it's shown over.
    private var progress: [PersistentIdentifier: GoalProgress] = [:]

    init(context: ModelContext, today: CalendarDay, planningDay: PlanningDay, reads: GoalReads, afterSave: Bool) {
        self.context = context
        self.today = today
        self.planningDay = planningDay
        self.reads = reads
        self.afterSave = afterSave
    }

    /// Whether a task's goal was deleted. As in `canonical(_:)`, one can look
    /// as if it were there only while the context has unsaved changes.
    func isGone(_ goal: Goal) throws -> Bool {
        if goal.isDeleted { return true }
        guard context.hasChanges else { return false }
        let present = try self.present ?? reads.present(context)
        self.present = present
        return !present.contains(goal.persistentModelID)
    }

    func info(_ goal: Goal) throws -> GoalInfo {
        if let info = built[goal.persistentModelID] { return info }
        let info = try make(goal, below: [], levels: Self.parentLevels)
        built[goal.persistentModelID] = info
        return info
    }

    /// `below` holds the goals already in the chain, so a loop in synced
    /// data ends rather than recursing for ever.
    private func make(_ goal: Goal, below: Set<UUID>, levels: Int) throws -> GoalInfo {
        let chain = below.union([goal.id])
        var parent: GoalInfo?
        if levels > 0, let up = goal.parent, !chain.contains(up.id), !up.isDeleted {
            parent = try make(up, below: chain, levels: levels - 1)
        }
        let period = goal.period(planningDay: planningDay)
        return GoalInfo(
            id: goal.id, title: goal.title, notes: goal.notes, horizon: goal.horizon,
            periodStart: period?.lowerBound, periodEnd: period?.upperBound.previous, progress: progress(goal),
            status: try status(goal), timing: goal.timing(today: today, planningDay: planningDay).map(GoalTiming.init),
            parent: parent
        )
    }

    private func progress(_ goal: Goal) -> GoalProgress {
        if let progress = progress[goal.persistentModelID] { return progress }
        let progress = reads.progress(goal)
        self.progress[goal.persistentModelID] = progress
        return progress
    }

    /// Without knowing which goals were continued, a closed goal's stored
    /// outcome can be the wrong one (`Goal.effectiveOutcome`), so it's never
    /// given then.
    private func status(_ goal: Goal) throws -> GoalStatus {
        if goal.isOpen { return .open }
        let continued: Set<UUID>
        do {
            continued = try continuedIDs ?? Goal.continuedIDs(among: context.fetch(FetchDescriptor<Goal>()))
        } catch where afterSave {
            return .unknown
        }
        continuedIDs = continued
        return goal.effectiveOutcome(continuedIDs: continued).flatMap { GoalStatus(rawValue: $0.rawValue) } ?? .unknown
    }
}

private extension Goal.Outcome {
    init(_ outcome: GoalCloseOutcome) {
        self = switch outcome {
        case .achieved: .achieved
        case .continued: .continued
        case .returned: .returned
        case .dropped: .dropped
        }
    }
}

private extension GoalTiming {
    init(_ timing: Goal.Timing) {
        self = switch timing {
        case .current: .current
        case .upcoming: .upcoming
        case .past: .past
        }
    }
}
