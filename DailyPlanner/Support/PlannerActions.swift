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
}

/// The first tasks of the backlog, and how many it holds in all.
nonisolated struct BacklogPage: Sendable, Equatable {
    var tasks: [TaskInfo]
    /// Every task in the backlog, however many `tasks` keeps.
    var total: Int

    /// What Siri says: the whole backlog's count, and five names at most.
    var spokenSummary: LocalizedStringResource {
        let named = tasks.prefix(5).map(\.title)
        let list = ListFormatter.localizedString(byJoining: named)
        return switch (total, named.count) {
        case (0, _): "Your backlog is empty."
        case (1, 0): "1 task in your backlog."
        case (_, 0): "\(total) tasks in your backlog."
        case (1, _): "1 task in your backlog: \(list)."
        case (named.count, _): "\(total) tasks in your backlog: \(list)."
        default: "\(total) tasks in your backlog, starting with \(list)."
        }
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

    init(_ block: Block) {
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
    /// report” on Tuesday 8 December." or "Completed “Write report”."
    func spokenConfirmation(locale: Locale = .current, calendar: Calendar = .current) -> LocalizedStringResource {
        var resource: LocalizedStringResource = if let tickedOn {
            "Ticked off “\(task.title)” on \(SpokenDay.name(tickedOn, locale: locale, calendar: calendar))."
        } else {
            "Completed “\(task.title)”."
        }
        resource.locale = locale
        return resource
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
        var weekday = Date.FormatStyle.dateTime.weekday(.wide).locale(locale)
        weekday.calendar = calendar
        weekday.timeZone = calendar.timeZone
        return "at \(time) on \(day.adding(days: minute / (24 * 60)).start(in: calendar).formatted(weekday))"
    }
}

/// The per-device Settings the actions read, afresh on every call: the
/// timeline's day, the working hours and the evening start.
nonisolated struct PlannerSettings: Sendable, Equatable {
    var timeline: TimelineHours
    var working: WorkingHours
    var evening: EveningTime

    /// As `DayPage`'s `@AppStorage` reads them, defaults included.
    static func stored(in defaults: UserDefaults = .standard) -> PlannerSettings {
        PlannerSettings(
            timeline: .stored(in: defaults),
            working: WorkingHours(
                start: defaults.object(forKey: WorkingHours.startKey) as? Int ?? WorkingHours.defaultStart,
                end: defaults.object(forKey: WorkingHours.endKey) as? Int ?? WorkingHours.defaultEnd
            ),
            evening: .stored(in: defaults)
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

/// What an action refuses with, worded for Siri to say. Associated values
/// rather than text, so callers compare them whatever the device's language.
nonisolated enum PlannerError: Error, Equatable, CustomLocalizedStringResourceConvertible {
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

    var localizedStringResource: LocalizedStringResource {
        switch self {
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
        case .startPassed(let minute): "\(TimelineHours.label(forMinute: minute)) has already passed today."
        case .invalidMinutes: "A block lasts from 1 minute to 24 hours."
        case .needsMinutes: "How many minutes will it take?"
        case .notPlanned: "Daily Planner couldn't plan the task."
        case .plannedLater(let title, let day): "“\(title)” is planned for \(SpokenDay.name(day)), so it can't be ticked off yet."
        case .notCompleted: "Daily Planner couldn't complete the task."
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
/// `scenePhase` change.
@MainActor
final class PlannerActions {
    private let context: ModelContext
    private let clock: DayClock
    private let isImportHolding: () -> Bool
    private let sleep: (Duration) async throws -> Void
    private let settings: () -> PlannerSettings
    private let calendar: PlannerCalendar
    /// The tasks whose completion is pending in memory after a failed save,
    /// with the day a block was ticked off on (nil: from the backlog).
    private var unsavedCompletions: [UUID: CalendarDay?] = [:]
    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "PlannerActions")

    /// `isImportHolding` is `LaunchImportWatch.shared.isHolding` in the app;
    /// `sleep` is for tests.
    init(
        context: ModelContext, clock: DayClock, isImportHolding: @escaping () -> Bool,
        sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        settings: @escaping () -> PlannerSettings = { .stored() }, calendar: PlannerCalendar = .unavailable
    ) {
        self.context = context
        self.clock = clock
        self.isImportHolding = isImportHolding
        self.sleep = sleep
        self.settings = settings
        self.calendar = calendar
    }

    // MARK: Writes

    /// Adds a task to the end of the backlog, with its notes in the same save.
    /// A blank title is refused before the write gate, so Siri asks again at
    /// once rather than after a held import.
    func addTask(title: String, estimateMinutes: Int?, notes: String?) async throws -> TaskInfo {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PlannerError.blankTitle }
        try await prepareWrite()
        let todo: Todo?
        do {
            todo = try Todo.capture(
                title: title, estimateMinutes: estimateMinutes, notes: notes ?? "", in: context
            )
        } catch {
            logFailure("add task", error)
            throw PlannerError.notSaved
        }
        guard let todo else { throw PlannerError.blankTitle }
        return info(todo)
    }

    /// Ticks a task off as the app's own checkboxes do. An open block on the
    /// Timeline's today (the evening's day at 00:30) is marked done, the
    /// first in the Timeline's order if a stale plan left two; a backlog
    /// task is completed through `Todo.complete`, which leaves a missed
    /// block on an earlier day open for its review. A task planned on a
    /// later day is refused, naming the day: later days have no checkbox.
    ///
    /// A failed save leaves the completion pending in memory, where the task
    /// now reads as done; a retry for that task, while it still reads as done,
    /// tries the save again rather than calling it already done.
    func completeTask(id: UUID) async throws -> CompletedTask {
        try await prepareWrite()
        let fetched = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { $0.id == id }))
        guard let todo = canonical(fetched.filter { !$0.isGone }).first else { throw PlannerError.taskNotFound }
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
            return CompletedTask(task: info(todo), tickedOn: tickedOn)
        }
        if todo.cancelledAt != nil { throw PlannerError.taskClosed(todo.title, done: false) }
        if todo.completedAt != nil { throw PlannerError.taskClosed(todo.title, done: true) }
        let timelineToday = clock.timelineToday
        let open = try canonicalBlocks(ids: (todo.blocks ?? []).map(\.id)).filter { $0.isOpen && $0.todo?.id == id }
        if let block = (Block.timeline(on: timelineToday, from: open) + Block.anytime(on: timelineToday, from: open)).first {
            block.markDone(at: clock.currentDate)
            do {
                try context.save()
            } catch {
                logFailure("complete task", error)
                unsavedCompletions.updateValue(timelineToday, forKey: id)
                throw PlannerError.notSaved
            }
            return CompletedTask(task: info(todo), tickedOn: timelineToday)
        }
        if let later = open.map(\.day).filter({ $0 > timelineToday }).min() {
            throw PlannerError.plannedLater(todo.title, on: later)
        }
        let completed: Bool
        do {
            completed = try todo.complete(today: clock.today, now: clock.currentDate, in: context)
        } catch {
            logFailure("complete task", error)
            unsavedCompletions.updateValue(nil, forKey: id)
            throw PlannerError.notSaved
        }
        guard completed else { throw PlannerError.notCompleted }
        return CompletedTask(task: info(todo), tickedOn: nil)
    }

    /// The lengths a block may have, given or from the estimate.
    static let minutesRange = 1...(24 * 60)

    /// Turns an intent's dates into `planTask`'s day and minute, with this
    /// device's day start: `start`'s day is the timeline day holding it,
    /// and its minute counts from that day's midnight (00:30 after a 6:00
    /// day is 1470). `day` is the calendar date of its `Date`; given with a
    /// start, the two must agree. With no start, the minute is nil (anytime).
    func placement(day: Date?, start: Date?) throws -> (day: CalendarDay?, startMinute: Int?) {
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
    /// a block running past the day's end, a length outside a minute to a
    /// day, and a task that is gone, closed or already planned. The request's
    /// own checks run before the write gate too, so a bad one is refused at
    /// once; the task's only after it, since the task or its estimate can
    /// arrive in the import the gate waits for.
    func planTask(id: UUID, on requested: CalendarDay?, startMinute: Int?, minutes: Int?) async throws -> PlanItemInfo {
        clock.refresh()
        _ = try checkedDay(requested, startMinute: startMinute, minutes: minutes, settings: settings())
        try await prepareWrite()
        // Read again: the evening start syncs, and can arrive in the import.
        let settings = settings()
        let (todo, day, length) = try checked(id: id, on: requested, startMinute: startMinute, minutes: minutes, settings: settings)
        let block: Block?
        do {
            block = try todo.plan(on: day, startMinute: startMinute, minutes: length, today: clock.today, in: context)
        } catch {
            logFailure("plan task", error)
            throw PlannerError.notSaved
        }
        guard let block, let item = planItem(block) else {
            // Says why, if a check can; the state may have moved meanwhile.
            _ = try checked(id: id, on: requested, startMinute: startMinute, minutes: minutes, settings: settings)
            throw PlannerError.notPlanned
        }
        return item
    }

    /// The request's checks, which read no task: the length if given, the
    /// day, and the start within the day's hours. Returns the day.
    private func checkedDay(
        _ requested: CalendarDay?, startMinute: Int?, minutes: Int?, settings: PlannerSettings
    ) throws -> CalendarDay {
        if let minutes, !Self.minutesRange.contains(minutes) { throw PlannerError.invalidMinutes }
        let day = requested ?? PlanDay.standard(now: clock.currentDate, evening: settings.evening)
        guard day >= clock.today else { throw PlannerError.dayOver(day) }
        let hours = settings.timeline
        if let startMinute, !(hours.startMinute..<hours.endMinute).contains(startMinute) {
            throw PlannerError.outsideDay(day, hours)
        }
        return day
    }

    /// Every check, in order: the request's, then the task's, then the
    /// block's end and, on today, its start against now.
    private func checked(
        id: UUID, on requested: CalendarDay?, startMinute: Int?, minutes: Int?, settings: PlannerSettings
    ) throws -> (todo: Todo, day: CalendarDay, minutes: Int) {
        let day = try checkedDay(requested, startMinute: startMinute, minutes: minutes, settings: settings)
        let today = clock.today
        let fetched = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { $0.id == id }))
        guard let todo = canonical(fetched.filter { !$0.isGone }).first else { throw PlannerError.taskNotFound }
        if todo.cancelledAt != nil { throw PlannerError.taskClosed(todo.title, done: false) }
        if todo.completedAt != nil { throw PlannerError.taskClosed(todo.title, done: true) }
        if let planned = (todo.blocks ?? []).filter({ $0.isOpen && $0.day >= today }).map(\.day).min() {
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
        return (todo, day, length)
    }

    // MARK: Reads

    /// `day`'s plan, the Timeline's today when nil, with Plan's capacity on
    /// the calendar's `today`: a timeline day before it (the evening's day at
    /// 00:30) is over, with no free time. Calendar events take free time
    /// only with full access; without it they aren't read at all.
    func dayPlan(on requested: CalendarDay?) throws -> DayPlan {
        clock.refresh()
        let settings = settings()
        let day = requested ?? clock.timelineToday
        let today = clock.today
        let dayNumber = day.number
        let onDay = try context.fetch(FetchDescriptor<Block>(predicate: #Predicate { $0.dayNumber == dayNumber }))
        let blocks = try canonicalBlocks(ids: onDay.map(\.id)).filter { $0.day == day }
        let items = (Block.timeline(on: day, from: blocks) + Block.anytime(on: day, from: blocks)).compactMap(planItem)
        let isPast = day < today
        let eventsCounted = calendar.access() == .granted
        let capacity: DayCapacity
        if isPast {
            let counted = settings.working.counted(within: settings.timeline)
            capacity = DayCapacity(planned: [], counting: counted, from: counted.upperBound)
        } else {
            let busy = eventsCounted
                ? DayEvents(events: calendar.events(day, settings.timeline), on: day, hours: settings.timeline).busy : []
            capacity = Block.capacity(
                on: day, from: blocks, today: today, now: clock.currentDate, timeline: settings.timeline,
                working: settings.working, busy: busy
            )
        }
        return DayPlan(day: day, items: items, capacity: capacity, eventsCounted: eventsCounted, isPast: isPast)
    }

    /// The blocks with these ids, in the order of `ids`, whatever their
    /// outcome (a saved shortcut may hold one reviewed since); unknown and
    /// deleted ones left out, and one per id: the copy `SyncRepair` keeps.
    func planItems(ids: [UUID]) throws -> [PlanItemInfo] {
        clock.refresh()
        let byID = Dictionary(try canonicalBlocks(ids: ids).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byID[$0] }.compactMap(planItem)
    }

    /// One block per id among every copy of `ids` on any day: the one with
    /// the smallest `copyID`, which `SyncRepair` keeps, so a block sync
    /// copied onto two days is on one only. Deleted ones dropped first, as
    /// `canonical(_:)` does for tasks.
    private func canonicalBlocks(ids: [UUID]) throws -> [Block] {
        let copies = try context.fetch(FetchDescriptor<Block>(predicate: #Predicate { ids.contains($0.id) }))
        let unsaved = context.hasChanges
        var kept: [UUID: Block] = [:]
        for block in copies where !block.isDeleted && !(unsaved && block.isGone) {
            if let current = kept[block.id], current.copyID.uuidString <= block.copyID.uuidString { continue }
            kept[block.id] = block
        }
        return Array(kept.values)
    }

    /// The backlog as planning lists it: the tasks marked for a day first, by
    /// that day, then the rest in backlog order. `limit` keeps the first ones
    /// (nil: all).
    func backlog(limit: Int?) throws -> BacklogPage {
        let ordered = suggested(from: try openTodos())
        let tasks = ordered.prefix(max(0, limit ?? ordered.count)).map(info)
        return BacklogPage(tasks: tasks, total: ordered.count)
    }

    /// The tasks with these ids, in the order of `ids`; unknown and deleted
    /// ones left out. A duplicated id gives one task: the copy
    /// `canonical(_:)` keeps.
    func tasks(ids: [UUID]) throws -> [TaskInfo] {
        clock.refresh()
        let fetched = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate { ids.contains($0.id) }))
        let byID = Dictionary(
            canonical(fetched.filter { !$0.isGone }).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
        )
        return ids.compactMap { byID[$0] }.map(info)
    }

    /// Open tasks whose title contains `text`, case and diacritics aside:
    /// the suggested ones first, in their order, then the planned ones in
    /// backlog order.
    func tasks(matching text: String) throws -> [TaskInfo] {
        let open = try openTodos()
        let first = suggested(from: open)
        let firstIDs = Set(first.map(\.id))
        let others = open.filter { !firstIDs.contains($0.id) }.sorted(by: Todo.isInBacklogOrder)
        return (first + others).filter { $0.title.localizedStandardContains(text) }.map(info)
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
        let dayNumber = timelineToday.number
        let ahead = try context.fetch(FetchDescriptor<Block>(predicate: #Predicate {
            $0.dayNumber >= dayNumber && $0.outcomeRaw == nil
        }))
        let blocks = try canonicalBlocks(ids: ahead.map(\.id)).filter {
            $0.isOpen && $0.day >= timelineToday && $0.todo.map { byID[$0.id] != nil } == true
        }
        let planned = (Block.timeline(on: timelineToday, from: blocks) + Block.anytime(on: timelineToday, from: blocks))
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
        return (planned + suggested(from: open) + later).filter { listed.insert($0.id).inserted }.map(info)
    }

    /// The backlog among `open`, marked tasks first (`Todo.preferredSplit`).
    /// Read the date first: `openTodos()` does.
    private func suggested(from open: [Todo]) -> [Todo] {
        let today = clock.today
        let split = Todo.preferredSplit(Todo.backlog(from: open, today: today), today: today)
        return split.marked + split.rest
    }

    /// Every open task, one per id, read on a fresh date. The copy that is
    /// the task is picked among all copies of its id, closed ones too, and
    /// kept only if it is open: lookup by id picks the same copy, so a task
    /// never shows open here and closed there. Closed copies of open ids
    /// are rare (an undo restoring a task another device closed), so the
    /// second fetch is mostly empty.
    private func openTodos() throws -> [Todo] {
        clock.refresh()
        let open = try context.fetch(Todo.openDescriptor)
        let ids = open.map(\.id)
        let closedCopies = try context.fetch(FetchDescriptor<Todo>(predicate: #Predicate {
            ids.contains($0.id) && ($0.completedAt != nil || $0.cancelledAt != nil)
        }))
        return canonical(open + closedCopies).filter { $0.completedAt == nil && $0.cancelledAt == nil }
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
    private func canonical(_ todos: [Todo]) -> [Todo] {
        let unsaved = context.hasChanges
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

    // MARK: Write gate

    /// How often a write checks whether the import watch still holds.
    static let pollInterval: Duration = .milliseconds(250)
    /// How long a write waits at most: the hold's own cap lets go first; this
    /// bounds a hold that somehow doesn't.
    static let longestWait: Duration = LaunchImport.cap + .seconds(1)

    /// Runs before every write, which writes nothing until it returns: waits
    /// while the store is still hearing from iCloud after launch, so a write
    /// doesn't land on data an import is about to change, then reads the date
    /// afresh. Polls rather than observes: `isHolding` compares the time with
    /// the cap itself. A cancelled request (Siri or a shortcut giving up)
    /// throws out of the wait, and is checked once more before the write.
    private func prepareWrite() async throws {
        var waited: Duration = .zero
        while isImportHolding(), waited < Self.longestWait {
            try await sleep(Self.pollInterval)
            waited += Self.pollInterval
        }
        clock.refresh()
        try Task.checkCancellation()
    }

    // MARK: Helpers

    /// Nil for a block whose task hasn't arrived yet.
    private func planItem(_ block: Block) -> PlanItemInfo? {
        guard let todo = block.todo else { return nil }
        return PlanItemInfo(
            id: block.id, task: info(todo), day: block.day, startMinute: block.startMinute,
            start: block.startMinute.map { TimelineGeometry.instant(minute: $0, on: block.day) },
            minutes: block.clampedPlannedMinutes, outcome: PlanItemOutcome(block)
        )
    }

    private func info(_ todo: Todo) -> TaskInfo {
        let today = clock.today
        let status: TaskStatus = if todo.cancelledAt != nil {
            .cancelled
        } else if todo.completedAt != nil {
            .done
        } else if todo.isPlannable(today: today) {
            .backlog
        } else {
            .planned
        }
        return TaskInfo(
            id: todo.id, title: todo.title, notes: todo.notes, estimateMinutes: todo.estimateMinutes,
            status: status, markedFor: todo.activePreferredDay(today: today)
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
