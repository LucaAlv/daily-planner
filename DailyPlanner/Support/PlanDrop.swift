import CoreTransferable
import Foundation
import os

/// What a drag onto a day carries: a backlog task, or an anytime block
/// dragged from the strip. A drop target declares the kinds it takes, and
/// refuses the rest.
nonisolated enum PlanDragKind: Hashable, Sendable {
    case task
    case anytimeBlock
}

/// A drop as its target saw it: the decoded payload, where it landed and the
/// day shown, both captured when the drop was performed, before the payload
/// decodes.
nonisolated struct Landing: Sendable {
    /// Nil when the payload didn't decode.
    let item: PlanDragItem?
    /// The unsnapped minute on the timeline; nil on the Anytime strip.
    let minute: Double?
    let day: CalendarDay
}

/// The drop rules Plan's timeline and its Anytime strip share, apart from
/// the views so hostless tests reach them.
nonisolated enum PlanDrop {
    nonisolated enum Route: Equatable, Sendable {
        /// Plan this backlog todo.
        case plan(UUID)
        /// Give this open anytime block a time.
        case makeTimed(UUID)
        /// Move this open anytime block here from another day.
        case moveHere(UUID)
        case ignore(Reason)
    }

    /// Why a drop did nothing, for the handlers' debug log.
    nonisolated enum Reason: Equatable, Sendable {
        /// The payload didn't decode (foreign bytes).
        case undecodable
        /// The day shown changed between the drop and its decode (midnight).
        case otherDay
        /// The target doesn't take this kind of payload.
        case notAccepted
        /// The id names nothing the drop could act on any more: the task was
        /// planned or closed meanwhile.
        case staleID
    }

    /// Where on a day a drag is.
    nonisolated enum Target: Sendable {
        case grid, strip
    }

    private static let logger = Logger(subsystem: "de.lucaveh.DailyPlanner", category: "Plan")

    /// Whether `target` on `day` takes `drag`: the one rule the hover, the
    /// empty strip and the drop itself ask, in every window. A backlog task,
    /// unless that page's `today` says it's still planned: between midnight
    /// and the day start Plan lists last night's tasks again, but the
    /// Timeline doesn't. An Anytime row goes on its own day's grid, for a
    /// time, not back on its strip; and on another day's grid or strip, which
    /// moves it there, unless its own day has passed by that page's `today`
    /// (the review has it then) or its task is open on `day` already
    /// (`taskIsOpenHere`): `SyncRepair.mergeSameDayPlans` would delete one
    /// of the two. `Block.moveAnytime` checks the block itself again.
    static func takes(
        _ drag: PlanDragSession.Drag?, on target: Target, day: CalendarDay, today: CalendarDay, taskIsOpenHere: Bool
    ) -> Bool {
        guard let drag else { return false }
        switch drag.kind {
        case .task: return drag.lastOpenDay.map { $0 < today } ?? true
        case .anytimeBlock:
            guard let own = drag.day else { return false }
            return own == day ? target == .grid : own >= today && !taskIsOpenHere
        }
    }

    /// What a drop should do: plan a backlog task, or give one of the shown
    /// day's open anytime blocks (`anytimeIDs`) a time, or move one here from
    /// another day (`movableID`, the dragged block if the target takes it).
    static func route(
        _ landing: Landing, shown: CalendarDay, backlogIDs: Set<UUID>, anytimeIDs: Set<UUID> = [],
        movableID: UUID? = nil, accepts: Set<PlanDragKind>
    ) -> Route {
        guard let item = landing.item else { return .ignore(.undecodable) }
        guard landing.day == shown else {
            return .ignore(.otherDay)
        }
        guard accepts.contains(item.kind) else { return .ignore(.notAccepted) }
        switch item.source {
        case .task(let id):
            return backlogIDs.contains(id) ? .plan(id) : .ignore(.staleID)
        case .anytimeBlock(let id):
            if anytimeIDs.contains(id) { return .makeTimed(id) }
            return id == movableID ? .moveHere(id) : .ignore(.staleID)
        }
    }

    /// Where a drop at `minute` starts what's dragged, on `hours`. A backlog
    /// task lands where it's put, before now too (plan-today D7). An anytime
    /// block lands no earlier than `earliest`, the first grid line at or
    /// after now on today, so it never starts out missed; nil when it can't
    /// fit between there and the day's end, and it stays anytime
    /// (anytime-blocks D4).
    static func start(
        of kind: PlanDragKind, atMinute minute: Double, minutes: Int, hours: TimelineHours, earliest: Int?
    ) -> Int? {
        switch kind {
        case .task: BlockDrag.placedStart(atMinute: minute, minutes: minutes, hours: hours)
        case .anytimeBlock: BlockDrag.placedStartIfFits(atMinute: minute, minutes: minutes, hours: hours, earliest: earliest)
        }
    }

    /// Whether a drop that decoded `now` can still give `day` a time: not
    /// once the day has passed (midnight came while it decoded), by the
    /// page's `today` or by `liveToday`, today as `now` has it by the page's
    /// rule, which the first can lag (`DayClock` hears of a new day by a
    /// notification); nor on today while the clock hasn't caught up
    /// (`TimelineGeometry.clockIsBehind`).
    static func takesTimedDrop(
        on day: CalendarDay, today: CalendarDay, liveToday: CalendarDay, now: Date, calendar: Calendar = .current
    ) -> Bool {
        day >= today && day >= liveToday
            && !TimelineGeometry.clockIsBehind(day: day, today: today, now: now, calendar: calendar)
    }

    /// The earliest start a drop that decoded `now` can give `day`: now's
    /// next grid line when `day` is today by the page's `today` (its night
    /// after included) or by `liveToday`, which the first can lag; none on a
    /// later day.
    static func earliestStart(
        on day: CalendarDay, today: CalendarDay, liveToday: CalendarDay, now: Date, calendar: Calendar = .current
    ) -> Int? {
        guard day == today || day == liveToday else { return nil }
        return TimelineGeometry.minute(of: now, on: day, calendar: calendar).map(BlockDrag.firstLine(atOrAfter:))
    }

    /// The one decode path both drop delegates use. `perform` gets a
    /// `Landing` on the main actor in every case, its item nil when the bytes
    /// didn't decode (logged with the error's domain and code), so the
    /// handler can still clean up after a drop it can't act on.
    static func load(
        _ provider: NSItemProvider, minute: Double?, day: CalendarDay, perform: @escaping @MainActor (Landing) -> Void
    ) {
        _ = provider.loadTransferable(type: PlanDragItem.self) { result in
            var item: PlanDragItem?
            switch result {
            case .success(let decoded):
                item = decoded
            case .failure(let error):
                let error = error as NSError
                logger.error("""
                    A plan drop's payload didn't decode: \(error.domain, privacy: .public) \
                    \(error.code, privacy: .public)
                    """)
            }
            let landing = Landing(item: item, minute: minute, day: day)
            Task { @MainActor in perform(landing) }
        }
    }
}
