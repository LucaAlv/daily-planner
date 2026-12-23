import SwiftUI
import UniformTypeIdentifiers

/// A scrollable vertical day timeline, like Calendar's day view: one labelled
/// hour line per hour of `hours`, both ends included, with `blocks` laid out in
/// columns, `events` in a lane of their own and a now-line when `nowMinute`
/// falls inside `hours`. Blocks are missed or current by `nowMinute` either way.
///
/// Reusable for Plan: on tomorrow `nowMinute` is nil, so there's no
/// now-line, no "missed" style and no scroll to now.
///
/// Not named `TimelineView`, which is SwiftUI's periodic-update view.
struct DayTimeline: View {
    /// The day shown; a new day scrolls to now again.
    let day: CalendarDay
    let hours: TimelineHours
    /// The Settings range `hours` widens. A start change that comes with a
    /// new start here is drawn at once; one from the blocks alone keeps the
    /// hours the view can't scroll by while they're on screen
    /// (`TimelineHold`, R9). Nil draws every change at once.
    var settings: TimelineHours?
    /// Timed blocks to draw, e.g. from `Block.timeline(on:from:)`.
    var blocks: [Block] = []
    /// Read-only calendar events, clipped to `hours`. Blocks give up width for
    /// their lane only when one is visible.
    var events: [DayEvents.Timed] = []
    /// Wall-clock minute of now when showing today, else nil.
    var nowMinute: Int?
    /// Ticks a block. Nil draws no checkboxes: Plan passes none, where a tick
    /// on tomorrow would complete the task early.
    var onToggle: ((Block) -> Void)?
    /// A drop's new start; returns whether it saved a change.
    var onMove: (Block, Int) -> Bool = { _, _ in false }
    /// A drop's new length; returns whether it saved a change.
    var onResize: (Block, Int) -> Bool = { _, _ in false }
    /// Opens a block's task on a tap. Nil leaves the body untappable. Both
    /// tabs pass one, on either day.
    var onOpen: ((Block) -> Void)?
    /// Offered on open blocks when set: Plan's Remove from …, the Timeline's
    /// Delete Task. On the Mac it's in the block's menu, on iOS a VoiceOver
    /// action; the detail a tap opens has it for touch.
    var removal: BlockRemoval?
    /// "Move to Anytime", offered where it `allows`; both tabs pass one.
    var anytimeMove: AnytimeMove?
    /// Accepts backlog tasks dragged onto the grid when set; Today doesn't pass one.
    var drop: TimelineDrop?
    /// Told when a block is lifted (true) and when it's dropped or the drag is
    /// cancelled (false). Not for `drop`'s system drags. Plan lowers its
    /// drawer with it, so the lifted block stays in sight; Today doesn't pass one.
    var onBlockDrag: ((Bool) -> Void)?
    /// Opens an event's details on a tap. Timeline and Plan pass true.
    var opensEvents = false
    /// Creates a task where a hold on empty grid lets go, or over the range
    /// a drag sizes (a double-click or a drag on the Mac). Nil where nothing
    /// is created: past days.
    var create: TimelineCreate?
    /// Adds the Now button to the toolbar while now is out of sight. The
    /// Timeline tab's pages beside the front one pass false, since a page
    /// laid out off screen still adds its toolbar items.
    var showsNowButton = true
    /// A block a menu action just placed (Add to …, Move to Timeline), by
    /// id. Once it's drawn, the timeline scrolls just enough to show it,
    /// and sets this back to nil.
    var revealing: Binding<UUID?> = .constant(nil)
    /// Pulling past either end flows into the day before or after
    /// (`DayFlow`). Only the Timeline tab passes one.
    var flow: TimelineFlow?

    var body: some View {
        TimelineScroller(
            day: day, hours: hours, settings: settings, blocks: blocks, events: events, nowMinute: nowMinute,
            onToggle: onToggle, onMove: onMove, onResize: onResize, onOpen: onOpen, removal: removal,
            anytimeMove: anytimeMove, drop: drop, onBlockDrag: onBlockDrag, opensEvents: opensEvents,
            create: create, showsNowButton: showsNowButton, revealing: revealing, flow: flow
        )
            // Everything inside scales with the labels, so it shares their cap;
            // otherwise the gutter would outgrow the capped labels.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// The dynamic timeline flow (`DayFlow`): pulling past the top and letting
/// go turns to the day before, past the bottom to the day after.
struct TimelineFlow {
    /// How a page was reached by a flow. The page starts at the end the pull
    /// came through: the top of the day after, the bottom of the day before.
    struct Landing: Equatable {
        var turn: DayFlow.Turn
        /// Tells two landings the same way apart.
        var id = UUID()
    }

    /// "Yesterday", "Tomorrow" or the weekday, for the hint.
    var previousName: String
    var nextName: String
    var landing: Landing?
    var onTurn: (DayFlow.Turn) -> Void
}

/// How a timeline creates a task in empty space, as Calendar creates an
/// event: a hold drops a "New Task" ghost under the finger, and letting go
/// in place asks for the title and a length. Dragging on after the hold
/// sizes the task from the held cell to the finger, up or down, and
/// letting go asks only for the title (`HoldCreate.range`). The Mac
/// double-clicks for the first and drags for the second. The ghost stays
/// at `pending` while it's asked.
struct TimelineCreate {
    /// The new task's slot while its title is asked for.
    var pending: (start: Int, minutes: Int)?
    /// The pending slot saves as work already done (its sheet's Done is on),
    /// so its ghost has the done look.
    var pendingLogs = false
    /// Whether a slot made now would start as a log (`Todo.logDefault`),
    /// for the ghost's look while it's sized. False where nothing logs.
    var logs: (_ start: Int, _ minutes: Int) -> Bool = { _, _ in false }
    /// Asks for the new task: at a start, and either a sized length or nil
    /// for a hold let go in place, whose length the sheet's chips pick.
    var begin: (_ start: Int, _ minutes: Int?) -> Void
}

/// How a timeline takes tasks dragged in from outside it. A system drag and
/// drop, unlike a block's own move and resize gestures, so it stays out of
/// `isDragging`: the scroll view has to keep running to auto-scroll near its
/// edges. The system does that, except at the Mac's top edge, which the
/// timeline scrolls itself (`EdgeAutoScroll.backlogDrag`).
struct TimelineDrop {
    /// A task on its way onto the grid, drawn as a dashed block.
    struct Ghost: Equatable {
        var title: String
        /// Nil for a task with no estimate yet: the strip shows no length,
        /// and the grid draws a guess (`drawingMinutes`).
        var minutes: Int?
        /// What's being dragged, which each target checks against what it takes.
        var kind: PlanDragKind = .task

        /// The length the grid draws.
        var drawingMinutes: Int { minutes ?? PlanStyle.unknownEstimateGhostMinutes }
    }

    /// What's being dragged, from this window or another
    /// (`PlanDragSession`). Nil refuses the drag. Drags that aren't a
    /// `PlanDragItem` are refused by type before this is asked.
    var hover: Ghost?
    /// The slot a drop is waiting on while its estimate prompt is open.
    var pending: (ghost: Ghost, start: Int)?
    /// The estimate prompt for `pending`, when it's a popover (Mac,
    /// regular-width iPad). Nil while it's a sheet, which the page shows.
    var prompt: DropPrompt?
    /// Whether the blocks and events take clicks: not while a popover drop
    /// waits (`EstimatePromptStyle.dayTakesClicks`).
    var takesClicks = true
    /// What the grid takes now: the page gives the dragged kind when the
    /// grid takes this drag (`PlanDrop.takes`), else nothing.
    var accepts: Set<PlanDragKind> = [.task]
    /// On today, the first grid line at or after now: an anytime block
    /// dropped above it lands there, and one that can't fit after it is
    /// refused (`PlanDrop.start`). Nil on other days.
    var earliest: Int?
    /// Told when a task starts hovering over the grid (its ghost appears) and
    /// when it leaves or the drop is refused. Not told on an accepted drop:
    /// the drop's own handler says when it has landed, so Plan's empty-day
    /// hint doesn't flash back while the payload loads.
    var onHover: (Bool) -> Void = { _ in }
    /// A drop's payload (nil when it didn't decode), its unsnapped minute and
    /// the day shown when it happened, captured before the payload decodes.
    /// Main-actor isolated, which makes it Sendable, so the payload's
    /// completion handler can carry it back to the main actor.
    var perform: @MainActor (Landing) -> Void
}

extension TimelineDrop.Ghost {
    init(_ drag: PlanDragSession.Drag) {
        self.init(title: drag.title, minutes: drag.minutes, kind: drag.kind)
    }
}

/// The estimate prompt as a popover at the drop slot (plan-tomorrow D14),
/// for the grid (`TimelineDrop.prompt`) and the Anytime strip
/// (`AnytimeDrop.prompt`). The page owns the waiting drop; the target only
/// hangs the popover where the task was dropped.
struct DropPrompt {
    /// True while its drop waits. Set to false by a click or tap outside,
    /// Esc or VoiceOver's dismiss, which cancels the drop.
    var isPresented: Binding<Bool>
    var content: AnyView
    /// The grid's drop slot in minutes, which the popover points at. Fixed
    /// when the drop happens, at the waiting ghost's guessed length: near the
    /// range's end a longer Custom length moves the ghost's start earlier, and
    /// the popover mustn't climb with it (eng review R5). Nil on the strip,
    /// which points at its block column.
    var slot: Range<Int>?
}

/// The scroll view and its scroll-to-now logic. Lives below `DayTimeline` so
/// its `@ScaledMetric`s read the capped Dynamic Type size, and the scroll
/// math uses the same values as the drawing.
private struct TimelineScroller: View {
    let day: CalendarDay
    /// The range asked for; `drawn` is the one on screen.
    let hours: TimelineHours
    let settings: TimelineHours?
    let blocks: [Block]
    let events: [DayEvents.Timed]
    let nowMinute: Int?
    let onToggle: ((Block) -> Void)?
    let onMove: (Block, Int) -> Bool
    let onResize: (Block, Int) -> Bool
    let onOpen: ((Block) -> Void)?
    let removal: BlockRemoval?
    let anytimeMove: AnytimeMove?
    let drop: TimelineDrop?
    let onBlockDrag: ((Bool) -> Void)?
    let opensEvents: Bool
    let create: TimelineCreate?
    let showsNowButton: Bool
    @Binding var revealing: UUID?
    let flow: TimelineFlow?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var gutterWidth = TimelineStyle.gutterWidth
    /// Room above the first and below the last hour line for half a label,
    /// since labels are centred on their lines. Scroll-content y of a minute is
    /// therefore `verticalInset + geometry.y(forMinute:)`.
    @ScaledMetric(relativeTo: .caption) private var verticalInset = 12
    /// Grows with the block text, so short blocks keep room for their title.
    @ScaledMetric(relativeTo: .subheadline) private var pointsPerHour = Spacing.hour

    @State private var position = ScrollPosition(edge: .top)
    @State private var viewport = Viewport()
    /// The day the user last scrolled by hand. Until then the timeline keeps
    /// aiming at now as its layout settles; after that, their scrolling wins.
    @State private var userScrolledDay: CalendarDay?
    @State private var isNowVisible = true
    /// A block is lifted, so the finger or pointer moves it instead of the
    /// timeline, which then scrolls only by itself near its edges.
    @State private var isDragging = false
    /// Where the visible area starts, kept out of view state so following it
    /// doesn't redraw the timeline on every scroll frame.
    @State private var offset = ScrollOffset()
    /// The range on screen and the request it was settled for, so a
    /// change can still see what was drawn before it (`TimelineHold`).
    /// Nil until the view first appears.
    @State private var shown: TimelineHold.Shown?
    /// A pull past an end while the finger or trackpad holds the view, for
    /// the flow's hint. Nil inside the day, and without a flow.
    @State private var pull: DayFlow.Pull?
    @State private var isInteracting = false
    /// Slides a page a flow reached in from the end it came through.
    @State private var landingShift: CGFloat = 0
    /// The end a flow landed this page at, aimed at again as the layout
    /// settles (a page never shown yet drops its first scroll) until the
    /// user scrolls.
    @State private var landedEdge: DayFlow.Turn?
    /// While a block is lifted, and for a moment after, a change in the
    /// visible height keeps the grid where it is on screen. The empty
    /// Anytime strip shows above the timeline for a lift and goes after it
    /// (`AnytimeMove.onCarry`): pushed down under the finger, the grid would
    /// jump, and the held block would land an hour off.
    @State private var holdsGridInPlace = false

    /// The content's y at the top of the visible area, as `scrollTo(y:)`
    /// measures it. A class, so writing it invalidates nothing.
    final class ScrollOffset {
        var y: CGFloat = 0
        /// How far the visible top has moved down on screen with the grid
        /// held in place (`holdsGridInPlace`) since the lift began, which
        /// zeroes it: the empty strip's height while it shows for the lift.
        /// A finger the strip slid in under hasn't moved onto it (`LiftToAnytime`).
        var held: CGFloat = 0
    }

    /// What moves the view when it changes: a new day aims at now again, and a
    /// new start hour moves every time on the grid by whole hours.
    struct Anchor: Equatable {
        var day: CalendarDay
        var startHour: Int
    }

    /// The block `revealing` names and its drawn span in content y.
    struct RevealTarget: Equatable {
        var id: UUID
        var span: ClosedRange<CGFloat>
    }

    /// What the scroll math needs from the scroll view, in content coordinates.
    struct Viewport: Equatable {
        /// Height not covered by bars: `containerSize` already excludes the
        /// content insets, on iOS and on the Mac.
        var visibleHeight: CGFloat = 0
        var contentHeight: CGFloat = 0

        /// The largest content y at the top of the visible area.
        var maxY: CGFloat { max(0, contentHeight - visibleHeight) }

        /// `y` is the content's y at the top of the visible area: `scrollTo(y:)`
        /// measures from below the top inset, unlike `contentOffset`.
        func clamped(_ y: CGFloat) -> CGFloat {
            min(max(y, 0), maxY)
        }
    }

    private var request: TimelineHold.Request {
        TimelineHold.Request(day: day, hours: hours, settingsStart: settings?.start)
    }

    /// The range on screen: `hours`, with a start held after a block change
    /// (R9) until those hours scroll out of sight or the view goes away.
    private var drawn: TimelineHours { TimelineHold.drawn(request, shown: shown) }

    private var geometry: TimelineGeometry {
        TimelineGeometry(hours: drawn, pointsPerHour: pointsPerHour)
    }

    /// `nowMinute` when it falls inside the hour range, so there's a line to show.
    private var visibleNowMinute: Int? {
        guard let nowMinute, (drawn.startMinute...drawn.endMinute).contains(nowMinute) else { return nil }
        return nowMinute
    }

    private func contentY(forMinute minute: Int) -> CGFloat {
        verticalInset + geometry.y(forMinute: minute)
    }

    /// The largest content y at the top of the visible area, from the drawn
    /// range: `viewport` only has the new content height once the scroll
    /// view has laid it out, after a change that widened the range.
    private var maxOffset: CGFloat {
        max(0, geometry.contentHeight + 2 * verticalInset - viewport.visibleHeight)
    }

    /// Where the block `revealing` names is drawn, once all of it is
    /// (`TimelineReveal.readySpan`). Nil until then, or with no view yet.
    private var revealTarget: RevealTarget? {
        guard let revealing, let block = blocks.first(where: { $0.id == revealing }),
              let span = TimelineReveal.readySpan(
                  start: block.startMinute, minutes: block.plannedMinutes, drawn: drawn,
                  visibleHeight: viewport.visibleHeight
              )
        else { return nil }
        return RevealTarget(id: revealing, span: contentY(forMinute: span.lowerBound)...contentY(forMinute: span.upperBound))
    }

    var body: some View {
        ScrollView(.vertical) {
            TimelineContent(
                day: day, geometry: geometry, gutterWidth: gutterWidth, verticalInset: verticalInset,
                blocks: blocks, events: events, placementHours: hours,
                nowMinute: nowMinute, nowLineMinute: visibleNowMinute, viewport: viewport,
                onToggle: onToggle, onMove: onMove, onResize: onResize, onOpen: onOpen, removal: removal,
                anytimeMove: anytimeMove, drop: drop,
                opensEvents: opensEvents, create: create, isDragging: $isDragging, scrollOffset: offset, onAutoScroll: autoScroll(to:),
                onReveal: { reveal($0, animated: false) }
            )
            // A new start hour moves everything on the grid; `keepTopTime`
            // moves the view by as much at once, so animating the content
            // would slide it past and back. `disablesAnimations` also stops
            // the ghosts' and pill's own `.animation(_:value:)`.
            .transaction(value: drawn.start) {
                $0.animation = nil
                $0.disablesAnimations = true
            }
            // Just past the content's ends, so a hint rides into the space a
            // pull opens, clear of bars and insets over the scroll view.
            .overlay(alignment: .top) {
                flowHint(.previous).alignmentGuide(VerticalAlignment.top) { $0[VerticalAlignment.bottom] }
            }
            .overlay(alignment: .bottom) {
                flowHint(.next).alignmentGuide(VerticalAlignment.bottom) { $0[VerticalAlignment.top] }
            }
        }
        // Still while a drop waits on its estimate too: the modal sheet kept
        // it still, and a popover lets the Mac's scroll wheel through, which
        // would carry the slot out from under its arrow. The popover turns
        // scrolling back on for its own chip row.
        .scrollDisabled(isDragging || drop?.pending != nil)
        // The view's top moves when the strip comes or goes: scroll by as
        // much, so the grid stays where it is on screen.
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { old, new in
            guard holdsGridInPlace, new != old else { return }
            offset.held += new - old
            position.scrollTo(y: max(0, offset.y + new - old))
        }
        .onChange(of: isDragging) { _, dragging in
            if dragging {
                holdsGridInPlace = true
            } else {
                // Let go once the strip the lift showed has gone.
                Task { @MainActor in
                    try? await Task.sleep(for: TimelineStyle.gridHoldRelease)
                    holdsGridInPlace = isDragging
                }
            }
            onBlockDrag?(dragging)
            if !dragging { letGoOfHiddenHours() }
        }
        // The timeline can be thrown away mid-lift (Plan rebuilds it when the
        // day flips between today and tomorrow, and on a layout change), which
        // never reports the end of the lift; the owner would think it went on.
        .onDisappear {
            if isDragging { onBlockDrag?(false) }
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: Viewport.self) { scroll in
            Viewport(
                visibleHeight: scroll.containerSize.height, contentHeight: scroll.contentSize.height
            )
        } action: { old, new in
            viewport = new
            // A flow's landing aims again on every pass until the user
            // scrolls, its bottom edge on content changes too. The height
            // settles over several passes as the bars and the all-day row
            // arrive, and a scroll fired earlier (e.g. in onAppear) can be
            // dropped, so each aims again; the Evening card coming or going
            // changes it too. A popover waiting on a drop counts as a lift:
            // the slot its arrow points at mustn't move (eng review R7).
            switch TimelineAim.afterGeometryChange(
                heightChanged: new.visibleHeight != old.visibleHeight,
                contentChanged: new.contentHeight != old.contentHeight,
                landed: landedEdge != nil, isDragging: isDragging || drop?.prompt != nil,
                holdsGrid: holdsGridInPlace
            ) {
            case .landedEdge: if let landedEdge { scrollToLandedEdge(landedEdge) }
            case .now: scrollToNowUntilUserScrolls()
            case nil: break
            }
        }
        .onScrollGeometryChange(for: CGFloat.self) { scroll in
            scroll.contentOffset.y + scroll.contentInsets.top
        } action: { [offset] _, y in
            offset.y = y
        }
        .onScrollPhaseChange { old, phase in
            if phase == .interacting {
                userScrolledDay = day
                landedEdge = nil
            }
            if phase == .idle { letGoOfHiddenHours() }
            isInteracting = phase == .interacting
            // Let go past an end, far enough: flow into the next day.
            if old == .interacting, phase != .interacting, let flow, !isDragging,
               let turn = DayFlow.turn(lettingGoAt: offset.y, maxY: viewport.maxY) {
                pull = nil
                flow.onTurn(turn)
            }
        }
        .onScrollGeometryChange(for: DayFlow.Pull?.self) { [hasFlow = flow != nil] scroll in
            guard hasFlow else { return nil }
            let maxY = max(0, scroll.contentSize.height - scroll.containerSize.height)
            return DayFlow.pull(y: scroll.contentOffset.y + scroll.contentInsets.top, maxY: maxY)
        } action: { _, new in
            pull = new
        }
        #if os(iOS)
        .sensoryFeedback(.impact(weight: .light), trigger: isInteracting && pull?.isArmed == true) { _, armed in armed }
        #endif
        .offset(y: landingShift)
        .onAppear { land(flow?.landing) }
        .onChange(of: flow?.landing) { _, landing in land(landing) }
        .onScrollGeometryChange(for: Bool.self) { [visibleNowMinute] scroll in
            guard let visibleNowMinute else { return true }
            let y = contentY(forMinute: visibleNowMinute)
            let top = scroll.contentOffset.y + scroll.contentInsets.top
            return (top...(top + scroll.containerSize.height)).contains(y)
        } action: { _, visible in
            isNowVisible = visible
        }
        .onAppear { if shown == nil { shown = TimelineHold.Shown(request) } }
        // Out of sight, a held start can go without its jump being seen,
        // which `keepTopTime` can't scroll away.
        .onDisappear { shown = TimelineHold.Shown(request) }
        .onChange(of: request) { _, request in
            shown = TimelineHold.settled(
                request, shown: shown, offset: offset.y, verticalInset: verticalInset, pointsPerHour: pointsPerHour
            )
        }
        .onChange(of: Anchor(day: day, startHour: drawn.start)) { old, new in
            if new.day != old.day {
                // Geometry doesn't change at midnight, so the new day needs its own trigger.
                scrollToNowUntilUserScrolls()
            } else {
                keepTopTime(startMovedBy: new.startHour - old.startHour)
            }
        }
        .onChange(of: revealTarget) { _, target in
            guard let target else { return }
            reveal(target.span, animated: true)
            revealing = nil
        }
        // A request whose block doesn't come keeps nothing waiting: the
        // block was removed before the fetch brought it, or the timeline
        // moved to another day (Plan's Today · Tomorrow, midnight). It
        // would otherwise fire whenever that block drew here again.
        .onChange(of: blocks.map(\.id)) { _, ids in
            if let revealing, !ids.contains(revealing) { self.revealing = nil }
        }
        .onChange(of: day) { revealing = nil }
        .toolbar {
            if showsNowButton, visibleNowMinute != nil, !isNowVisible {
                ToolbarItem {
                    Button("Now", systemImage: "clock") {
                        withAnimation { scrollToNow() }
                    }
                }
            }
        }
    }

    /// "Pull for Tomorrow", then "Release for Tomorrow" once letting go
    /// turns, just past the end the pull is on.
    @ViewBuilder
    private func flowHint(_ turn: DayFlow.Turn) -> some View {
        if let flow, isInteracting, let pull, pull.turn == turn {
            let name = turn == .previous ? flow.previousName : flow.nextName
            let arrow = turn == .previous ? "arrow.up" : "arrow.down"
            Label(pull.isArmed ? "Release for \(name)" : "Pull for \(name)", systemImage: pull.isArmed ? "\(arrow).circle.fill" : arrow)
                .font(TypeScale.footnote.weight(.medium))
                .foregroundStyle(pull.isArmed ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .padding(.vertical, Spacing.m)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .transition(.opacity)
        }
    }

    /// A page a flow reached starts at the end the pull came through, and
    /// slides in from it (not under Reduce Motion). Counts as the user's
    /// scrolling, so a late layout pass doesn't aim at now instead.
    private func land(_ landing: TimelineFlow.Landing?) {
        guard let landing else { return }
        userScrolledDay = day
        landedEdge = landing.turn
        scrollToLandedEdge(landing.turn)
        if !reduceMotion {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { landingShift = landing.turn == .next ? 48 : -48 }
        }
        guard !reduceMotion else { return }
        Task { @MainActor in
            withAnimation(Motion.settle) { landingShift = 0 }
        }
    }

    /// The top of the day after a pull from the day before's bottom, the
    /// bottom of the day before after a pull from the day after's top.
    private func scrollToLandedEdge(_ turn: DayFlow.Turn) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            position.scrollTo(y: turn == .next ? 0 : maxOffset)
        }
    }

    /// Scrolls by the hours the drawn range gained or lost at its start, so
    /// the time at the top of the view stays there instead of the grid
    /// jumping by those hours: when Settings changes the start while the
    /// timeline shows, when a drop or removal shrinks the range widened
    /// around an early block, and when a held start lets go.
    ///
    /// Two limits. A view at the top stays there when the start moves
    /// earlier, so the added hours show, e.g. a long task placed above the
    /// range (`BlockDrag.placedStart`). And a shrink can't scroll above the
    /// top: after a block change, the hours it can't scroll by stay drawn
    /// (`TimelineHold`), but a Settings change moves the grid up by what was
    /// visible of them.
    private func keepTopTime(startMovedBy hours: Int) {
        guard !(hours < 0 && offset.y <= 0.5) else { return }
        // `geometry` already has the new start; `viewport` still has the old content height.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            position.scrollTo(y: min(max(0, offset.y - CGFloat(hours) * pointsPerHour), maxOffset))
        }
    }

    /// Draws the hours a held start kept once they've scrolled out of sight
    /// (`TimelineHold.settled`), asked when scrolling stops and a drag ends. Not while a block is
    /// lifted: its drag follows the pointer in content y, which a shorter
    /// content would shift under it.
    private func letGoOfHiddenHours() {
        guard !isDragging, let shown, shown.hours != hours else { return }
        let next = TimelineHold.settled(
            request, shown: shown, offset: offset.y, verticalInset: verticalInset, pointsPerHour: pointsPerHour
        )
        if next != shown { self.shown = next }
    }

    /// Scrolls just enough to show `span` (content y), with a margin where
    /// it fits, or not at all when it already shows
    /// (`TimelineReveal.scrollOffset`). A key step follows at once, as a
    /// drag does; a block a menu action placed glides into view, or jumps
    /// with Reduce Motion. Either counts as the user's scrolling, so a late
    /// layout pass doesn't aim back at now.
    private func reveal(_ span: ClosedRange<CGFloat>, animated: Bool) {
        guard let y = TimelineReveal.scrollOffset(
            revealing: span, from: offset.y, visibleHeight: viewport.visibleHeight,
            maxOffset: maxOffset, margin: TimelineStyle.revealMargin
        ) else { return }
        guard animated, !reduceMotion else { return autoScroll(to: y) }
        if userScrolledDay != day { userScrolledDay = day }
        withAnimation { position.scrollTo(y: y) }
    }

    /// Moves the view for a block drag held near an edge, one frame at a time.
    /// Counts as the user's scrolling, so a late layout pass doesn't aim back
    /// at now.
    private func autoScroll(to y: CGFloat) {
        if userScrolledDay != day { userScrolledDay = day }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            position.scrollTo(y: y)
        }
    }

    private func scrollToNowUntilUserScrolls() {
        guard viewport.visibleHeight > 0, userScrolledDay != day else { return }
        scrollToNow()
    }

    /// Puts now a third of the way down the visible area. When now is past
    /// the range's end (a Settings range that ends before the evening), shows
    /// the end of the day, the edge nearest now. Otherwise, without a
    /// now-line, shows the first block near the top, or else the top of the day.
    private func scrollToNow() {
        let target: CGFloat
        if let visibleNowMinute {
            target = contentY(forMinute: visibleNowMinute) - viewport.visibleHeight / 3
        } else if let nowMinute, nowMinute > hours.endMinute {
            target = .infinity
        } else if let first = blocks.compactMap(\.startMinute).min() {
            target = geometry.y(forMinute: max(first, hours.startMinute))
        } else {
            target = 0
        }
        position.scrollTo(y: viewport.clamped(target))
    }
}

/// The scroll content: hour grid, block and event fills, now-line, then block
/// and event content.
private struct TimelineContent: View {
    let day: CalendarDay
    let geometry: TimelineGeometry
    let gutterWidth: CGFloat
    let verticalInset: CGFloat
    let blocks: [Block]
    let events: [DayEvents.Timed]
    /// The range blocks and dropped tasks are placed in: the caller's, as
    /// it places them. `geometry` may draw more, hours held after a block
    /// change (R9), but nothing moves or drops into them, so a drag, a key
    /// step, a VoiceOver step and a backlog drop all stop at the same start.
    let placementHours: TimelineHours
    /// Now, for which blocks are missed or current, even outside the hour range.
    let nowMinute: Int?
    /// Now when it's inside the hour range, so there's a line to draw.
    let nowLineMinute: Int?
    /// The visible and content heights. A timeline that takes drops fills at
    /// least the visible height, so a short range doesn't leave a dead area
    /// below its last line; edge auto-scroll reads both.
    let viewport: TimelineScroller.Viewport
    let onToggle: ((Block) -> Void)?
    let onMove: (Block, Int) -> Bool
    let onResize: (Block, Int) -> Bool
    let onOpen: ((Block) -> Void)?
    let removal: BlockRemoval?
    let anytimeMove: AnytimeMove?
    let drop: TimelineDrop?
    let opensEvents: Bool
    let create: TimelineCreate?
    @Binding var isDragging: Bool
    /// The scroll view's live offset, for edge auto-scroll.
    let scrollOffset: TimelineScroller.ScrollOffset
    /// Scrolls the view to a content y at its top, for edge auto-scroll.
    let onAutoScroll: (CGFloat) -> Void
    /// Scrolls just enough to show a span in content y, for key steps.
    let onReveal: (ClosedRange<CGFloat>) -> Void

    typealias Lift = BlockLift<ObjectIdentifier>

    /// A drag's pointer and edge auto-scroll, for a lifted block or, on the
    /// Mac, a backlog task over the grid. A class, so following every touch
    /// sample and scroll frame doesn't redraw the timeline; only the
    /// preview's or drop ghost's grid steps do.
    final class DragTracker {
        /// The pointer of the block whose drag began last, and its edge
        /// zones. Kept past the drag's end, for the Mac's drop rebuild; edge
        /// auto-scroll reads it only while that block is lifted.
        var pointer: LiftPointer<ObjectIdentifier>?
        /// The same for a backlog task over the grid, which scrolls only while
        /// no block is lifted. Never fed on iOS, where the system scrolls.
        var backlog = BacklogDragScroll()
        /// The same for a drag sizing a new task on empty grid.
        var create: EdgeAutoScroll?
        /// The offset auto-scroll last asked for. Frames build on it rather
        /// than on `ScrollOffset.y`, which may not have caught up yet, unless
        /// something else moved the view (`EdgeAutoScroll.frameBase`).
        var scrollY: CGFloat = 0
        /// When the last auto-scroll frame ran.
        var lastFrame: Date?
        /// The scroll content's width, which the strip above shares: a
        /// pointer beside it isn't over the strip (`LiftToAnytime`).
        var width: CGFloat = 0
    }

    /// The lifted block and where it would land, fed by both platforms'
    /// gestures. Cleared on drop and cancel, and when its block leaves the
    /// placed, movable blocks mid-drag (midnight, sync), since its gesture
    /// may go with it without reporting the end.
    @State private var lift = Lift()
    private var preview: Lift.Preview? { lift.preview }

    #if os(macOS)
    /// True while the Mac's drag runs. A `@GestureState`, so it also resets
    /// when the drag is cancelled, which `onEnded` doesn't report.
    @GestureState private var isMacDragging = false
    #else
    /// The selected block, like a selected event in Calendar: the last one
    /// a hold lifted, kept after the drop, or a done block a hold selected
    /// without lifting. An open one shows its resize grabber, so a block too
    /// short for the 12 pt resize zone is held, let go and then resized by
    /// it. A selected block too narrow for its title shows the title in
    /// place of its checkbox, and a tap opens it (`BlockTap`). A tap anywhere
    /// on the timeline clears it, and so does the block leaving the drawn
    /// blocks or being ticked or unticked (`BlockTap.keepsSelection`). The
    /// Mac's pointer has resize zones on every block and a context menu with
    /// Open, so it has none.
    @State private var selectedID: ObjectIdentifier?
    /// Counts holds that selected a done block without lifting it, for the
    /// selection haptic.
    @State private var doneSelections = 0
    #endif
    /// The block just dropped: it lands at its new frame without animating,
    /// while the other blocks' columns settle around it.
    @State private var droppedID: ObjectIdentifier?
    /// Counts saved drops, for the drop haptic.
    @State private var drops = 0
    /// The Anytime strip is lit for the lifted block, whose pointer is over
    /// it (`LiftPointer.isOverStrip`, which this follows for drawing): its
    /// ghost and pill hide (the strip shows it instead), and a drop there
    /// makes it an anytime block.
    @State private var isOverAnytime = false
    /// Where a task dragged over the grid would land.
    @State private var hoverStart: Int?
    @State private var tracker = DragTracker()
    /// The lifted block's or backlog drag's pointer holds in an edge zone, and
    /// the view can still scroll that way, so a frame clock runs.
    @State private var isAutoScrolling = false
    /// A hold or, on the Mac, a drag on empty grid that's making a new task.
    @State private var holdGhost: HoldGhost?
    /// Counts holds that dropped a new-task ghost, for the haptic.
    @State private var holdStarts = 0
    #if os(macOS)
    /// True while the Mac's drag on empty grid sizes a new task. Its own
    /// state, not `isMacDragging`, whose end cancels a block's lift.
    @GestureState private var isMacSizing = false
    #endif

    /// The new task a hold is making: where the hold touched (the anchor of
    /// a sized range), and the slot its ghost shows.
    struct HoldGhost: Equatable {
        /// The minute the hold touched, unsnapped.
        var anchor: Double
        /// The touch's y, from which the finger's travel is measured.
        var touchY: CGFloat
        var start: Int
        var minutes: Int
        /// The finger has travelled `HoldCreate.sizingThreshold` since the hold, so
        /// the drag sizes the task; until then it's a plain hold.
        var isRanged = false
        /// The finger is above the anchor, so the drag moves the start.
        var movesStart = false
        /// The finger is past the hours a task can take, so the range stops.
        var isAtLimit = false
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where `BlockMoveTip` points; only Today sets it.
    @Environment(\.blockMoveTipAnchor) private var moveTipAnchor
    /// The block with keyboard focus, for `BlockKeyCommand`.
    @FocusState private var focusedBlock: ObjectIdentifier?
    #if os(macOS)
    /// Whether the window is key, which a held key's lift ends without.
    @Environment(\.controlActiveState) private var controlActiveState
    #else
    @Environment(\.scenePhase) private var scenePhase
    #endif

    /// A block with its frame in the "timeline" space.
    struct Placement: Identifiable {
        let block: Block
        let frame: CGRect
        let minutes: Int
        let state: BlockState
        var id: Block.ID { block.id }
    }

    /// An event with its frame in the "timeline" space.
    struct EventPlacement: Identifiable {
        let event: DayEvents.Timed
        let frame: CGRect
        let minutes: Int
        var id: String { event.id }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            HourGrid(day: day, geometry: geometry, gutterWidth: gutterWidth, nowMinute: nowLineMinute, dragMinute: pillPosition)
            // The content height is fixed, so reading the width here has no
            // layout feedback.
            GeometryReader { proxy in
                let lane = EventLane(events: events, hours: geometry.hours)
                let areas = areas(of: lane, width: proxy.size.width)
                let placements = placements(in: areas.blocks)
                let eventPlacements = eventPlacements(in: lane, area: areas.lane)
                ZStack(alignment: .topLeading) {
                    // Empty grid: under the blocks and events, so a hold on
                    // one of them never reaches it. Gone while a popover drop
                    // waits, like the blocks' clicks: on the Mac the click
                    // that dismisses it lands here, and a layer that kept
                    // it would make a second click a double-click.
                    if let create, drop?.takesClicks ?? true {
                        createLayer(create, size: proxy.size)
                    }
                    #if os(iOS)
                    // Lets a tap on the empty grid reach the tap that clears
                    // the selection; only there while something's selected.
                    if selectedID != nil {
                        Color.clear
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .contentShape(Rectangle())
                            .accessibilityHidden(true)
                    }
                    #endif

                    ForEach(placements) { placement in
                        BlockFill(
                            state: placement.state, isSelected: isSelected(placement.block),
                            isLeftover: placement.block.isLeftover
                        )
                            .frame(width: placement.frame.width, height: placement.frame.height)
                            .opacity(fillOpacity(placement.block))
                            .offset(x: placement.frame.minX, y: placement.frame.minY)
                            .transaction { if isDropped(placement.block) { $0.animation = nil } }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                    ForEach(eventPlacements) { placement in
                        EventFill(
                            color: placement.event.event.calendarColor,
                            isFree: placement.event.event.availability == .free
                        )
                            .frame(width: placement.frame.width, height: placement.frame.height)
                            .offset(x: placement.frame.minX, y: placement.frame.minY)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                    if let nowLineMinute {
                        NowLine(minute: nowLineMinute, gutterWidth: gutterWidth, hidesLabel: isDragPillNear(nowLineMinute))
                            .offset(y: geometry.y(forMinute: nowLineMinute))
                    }

                    ForEach(placements) { placement in
                        content(for: placement)
                            // Hidden but kept while lifted, so its gesture keeps running.
                            .opacity(isDragged(placement.block) ? 0 : 1)
                            .offset(x: placement.frame.minX, y: placement.frame.minY)
                            .transaction { if isDropped(placement.block) { $0.animation = nil } }
                    }
                    .allowsHitTesting(drop?.takesClicks ?? true)

                    ForEach(eventPlacements) { placement in
                        EventContent(
                            event: placement.event, size: placement.frame.size, minutes: placement.minutes,
                            opens: opensEvents
                        )
                            .offset(x: placement.frame.minX, y: placement.frame.minY)
                    }
                    // The click that dismisses the estimate popover only
                    // dismisses it: on the Mac it would also tick a block or
                    // open a task or event.
                    .allowsHitTesting(drop?.takesClicks ?? true)

                    if let anchor = placements.first(where: { $0.block.id == moveTipAnchor.blockID }) {
                        BlockMoveTipLayer(
                            blockFrame: anchor.frame,
                            obstacles: placements.filter { $0.id != anchor.id }.map(\.frame) + eventPlacements.map(\.frame),
                            contentHeight: geometry.contentHeight,
                            minX: gutterWidth + TimelineStyle.gutterSpacing,
                            width: TimelineStyle.contentWidth(proxy.size.width, gutterWidth: gutterWidth),
                            isLifted: preview != nil
                        )
                    }

                    #if os(iOS)
                    // Above the blocks, events and tip, which its target can
                    // reach over below the selected block.
                    if let selected = placements.first(where: { isSelected($0.block) }), selected.block.isReschedulable {
                        resizeHandle(for: selected)
                    }
                    #endif

                    if let preview, let ghost = ghost(for: preview, in: placements) {
                        BlockGhost(
                            block: ghost.block, kind: preview.kind, state: ghost.state,
                            size: ghost.frame.size, minutes: ghost.minutes,
                            span: preview.startMinute..<preview.endMinute, hasCheckbox: onToggle != nil,
                            opens: onOpen != nil
                        )
                        .offset(x: ghost.frame.minX, y: ghost.frame.minY)
                        .opacity(isOverAnytime ? 0 : 1)
                        // No step animation while the grid scrolls under it,
                        // where the steps come faster than it runs.
                        .animation(reduceMotion || isAutoScrolling ? nil : TimelineStyle.stepAnimation, value: ghost.frame)
                        .transition(.opacity)
                        .id(preview.id)
                    }

                    if let (ghost, start) = droppingTask,
                       let span = geometry.visibleSpan(start: start, minutes: ghost.drawingMinutes) {
                        let frame = frame(span: span, slot: BlockLayout.Slot(column: 0, columnCount: 1), in: areas.blocks)
                        TodoGhost(title: ghost.title, size: frame.size)
                            .offset(x: frame.minX, y: frame.minY)
                            // Not while the grid scrolls under it either.
                            .animation(reduceMotion || isAutoScrolling ? nil : TimelineStyle.stepAnimation, value: frame)
                            .transition(.opacity)
                    }

                    if let slot = creatingSlot,
                       let span = geometry.visibleSpan(start: slot.start, minutes: slot.minutes) {
                        let frame = frame(span: span, slot: BlockLayout.Slot(column: 0, columnCount: 1), in: areas.blocks)
                        // While a drag sizes it, its length shows on it;
                        // done look for one that would log work already done.
                        TodoGhost(
                            title: "New Task", minutes: holdGhost?.isRanged == true ? slot.minutes : nil,
                            size: frame.size, isLog: creatingLogs, pinsTitleTop: true
                        )
                            .offset(x: frame.minX, y: frame.minY)
                            .animation(reduceMotion ? nil : TimelineStyle.stepAnimation, value: frame)
                            .transition(.opacity)
                            .accessibilityHidden(true)
                    }

                    if let pillMinute, let pillPosition {
                        DragPill(minute: pillMinute, gutterWidth: gutterWidth)
                            .offset(y: geometry.y(forMinute: pillPosition))
                            .animation(reduceMotion || isAutoScrolling ? nil : TimelineStyle.stepAnimation, value: pillMinute)
                            .transition(.opacity)
                    }
                }
                // The size of the grid, so the slot's frame is in its space.
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                // On this stack, which is always here, not on the ghost: the
                // ghost appears with the drop, and a popover whose binding is
                // already true when its view appears may never show. Applied
                // whether or not a prompt waits, for the same reason (C1).
                .popover(
                    isPresented: drop?.prompt?.isPresented ?? .constant(false),
                    attachmentAnchor: .rect(promptAnchor(in: areas.blocks, size: proxy.size)),
                    arrowEdge: PlanStyle.gridPromptArrowEdge
                ) {
                    drop?.prompt?.content
                        // The timeline doesn't scroll while the prompt
                        // waits; its own chip row still must.
                        .environment(\.isScrollEnabled, true)
                }
                #if os(iOS)
                // Any tap on the timeline ends the selection: on the empty
                // grid, an event, or a block, which still ticks or opens. A
                // press on the grabber turns this tap down (`BlockHoldDrag`).
                .simultaneousGesture(TapGesture().onEnded { select(nil) }, isEnabled: selectedID != nil)
                #endif
            }
        }
        .background {
            if isAutoScrolling {
                TimelineView(.animation) { context in
                    Color.clear
                        .onChange(of: context.date, initial: true) { _, date in autoScrollFrame(at: date) }
                }
            }
        }
        .onChange(of: carriesToAnytime) { _, carries in
            anytimeMove?.onCarry?(carries)
        }
        // The strip sliding in moves the timeline's top without a drag event:
        // a still pointer already up where the strip now is lights it.
        .onChange(of: viewport.visibleHeight) {
            if lift.liftedID != nil, !lift.isStepping { followHeldTop() }
        }
        .onChange(of: preview != nil) { _, dragging in
            isDragging = dragging
            if !dragging {
                // `tracker.pointer` stays, for the Mac's drop rebuild.
                isAutoScrolling = false
                // However the lift ended: a drop, a cancel, or its block gone.
                hoverAnytime(nil)
            }
        }
        // A timeline thrown away mid-lift (see `DayTimeline`'s `onDisappear`)
        // never sees its preview end, and the strip would stay lit.
        .onDisappear {
            hoverAnytime(nil)
            if carriesToAnytime { anytimeMove?.onCarry?(false) }
        }
        // Without this, a lift whose gesture vanished would keep the timeline
        // unscrollable and turn every other hold down.
        .onChange(of: movableIDs) { _, ids in
            changeLift(animation: TimelineStyle.cancelAnimation) { $0.release(unlessAmong: ids) }
        }
        #if os(iOS)
        .onChange(of: drawnReschedulability) { was, now in
            if let selectedID, !BlockTap.keepsSelection(selectedID, was: was, now: now) { select(nil) }
        }
        .sensoryFeedback(.selection, trigger: doneSelections)
        #endif
        // A held key's lift drops on key up, which never comes once focus
        // or the window has gone elsewhere: drop it then instead.
        .onChange(of: focusedBlock) { _, id in
            if lift.isStepping, lift.liftedID != id { endSteps() }
        }
        #if os(macOS)
        .onChange(of: controlActiveState) { _, state in
            if state != .key { endSteps() }
        }
        #else
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { endSteps() }
        }
        #endif
        #if os(macOS)
        // Only clears: whether a drag drops is `onEnded`'s call, whichever
        // of the two runs first. The pointer hears the held top first, while
        // a strip that slid in after the last sample still shows, so a
        // release this cancel came before lands where its preview showed.
        .onChange(of: isMacDragging) { _, dragging in
            guard !dragging else { return }
            followHeldTop()
            changeLift(animation: TimelineStyle.cancelAnimation) { $0.cancel() }
        }
        // A sizing drag that ends clears its ghost in `onEnded`; one the
        // system cancels reports only this. No animation: on a release the
        // pending ghost takes its place in the same frame.
        .onChange(of: isMacSizing) { _, sizing in
            if !sizing {
                holdGhost = nil
                followCreate(toY: nil)
            }
        }
        .pointerStyle(preview.map { $0.kind == .move ? .grabActive : .frameResize(position: .bottom) })
        #endif
        .dragFeedback(preview: preview, drops: drops, isAutoScrolling: isAutoScrolling)
        .frame(
            maxWidth: .infinity,
            minHeight: geometry.contentHeight, maxHeight: geometry.contentHeight,
            alignment: .topLeading
        )
        // y in this space equals `geometry.y(forMinute:)` (the inset is outside it),
        // so drag locations map straight back to minutes.
        .coordinateSpace(.named("timeline"))
        .padding(.vertical, verticalInset)
        .padding(.leading, TimelineStyle.leadingInset)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { tracker.width = $0 }
        // A drop below the last line maps past the range's end, and placement
        // clamps it to the last slot.
        .frame(minHeight: drop == nil ? nil : viewport.visibleHeight, alignment: .top)
        // Outside the padding, so a drop in the inset still lands: a drag's
        // auto-scroll at the top can carry the first hour line below the pointer.
        .dropTarget(drop.map(dropDelegate))
        .onDisappear { if hoverStart != nil { drop?.onHover(false) } }
    }

    /// The bounds a lift moves and resizes in: `placementHours` at the drawn
    /// scale. A lift reads only heights from it otherwise, which don't
    /// depend on the start.
    private var placementGeometry: TimelineGeometry {
        TimelineGeometry(hours: placementHours, pointsPerHour: geometry.pointsPerHour)
    }

    private func dropDelegate(_ drop: TimelineDrop) -> TimelineDropDelegate {
        TimelineDropDelegate(
            drop: drop, day: day, geometry: geometry, placementHours: placementHours,
            verticalInset: verticalInset, hoverStart: $hoverStart, report: followDrop
        )
    }

    /// Where the estimate popover points: the drop slot, framed like the
    /// waiting ghost but fixed at its guessed length (`DropPrompt.slot`).
    /// Held to the visible part. Without one, the block column's visible
    /// bottom edge (`TimelinePromptAnchor.withoutSlot`).
    private func promptAnchor(in area: EventLane.Area, size: CGSize) -> Anchor<CGRect>.Source {
        let visibleTop = scrollOffset.y - verticalInset
        guard let slot = drop?.prompt?.slot,
              let span = geometry.visibleSpan(start: slot.lowerBound, minutes: slot.count)
        else {
            let column = CGRect(
                x: gutterWidth + TimelineStyle.gutterSpacing + area.x, y: 0, width: area.width, height: size.height
            )
            return .rect(TimelinePromptAnchor.withoutSlot(
                column: column, visibleTop: visibleTop, visibleHeight: viewport.visibleHeight
            ))
        }
        let frame = frame(span: span, slot: BlockLayout.Slot(column: 0, columnCount: 1), in: area)
        return .rect(TimelinePromptAnchor.inView(frame, visibleTop: visibleTop, visibleHeight: viewport.visibleHeight))
    }

    /// The task over the grid, or the one waiting on its estimate prompt.
    private var droppingTask: (ghost: TimelineDrop.Ghost, start: Int)? {
        if let hoverStart, let hover = drop?.hover { return (hover, hoverStart) }
        return drop?.pending
    }

    /// The edge a block drag moves, or where a dragged task would start.
    /// None over the Anytime strip, where a drop gives the block no time.
    private var pillMinute: Int? {
        if isOverAnytime { return nil }
        return preview?.movingEdge ?? droppingTask?.start ?? creatingEdge
    }

    /// The new task a hold is making, or the one waiting on its title.
    private var creatingSlot: (start: Int, minutes: Int)? {
        if let holdGhost { return (holdGhost.start, holdGhost.minutes) }
        return create?.pending
    }

    /// The new task's edge the pill shows: the one the finger moves while a
    /// drag sizes it (the end below the anchor, the start above), else the start.
    private var creatingEdge: Int? {
        if let holdGhost, holdGhost.isRanged, !holdGhost.movesStart {
            return BlockLength.end(start: holdGhost.start, minutes: holdGhost.minutes)
        }
        return creatingSlot?.start
    }

    /// Whether the new task's ghost has the done look: it would log work
    /// already done, or its sheet's Done is on.
    private var creatingLogs: Bool {
        guard let create else { return false }
        if let holdGhost { return create.logs(holdGhost.start, holdGhost.minutes) }
        return create.pending != nil && create.pendingLogs
    }

    /// `ghost` sized from its anchor to the pointer at `y`.
    private func sized(_ ghost: HoldGhost, toY y: CGFloat) -> HoldGhost {
        let finger = geometry.minute(forY: y)
        let range = HoldCreate.range(anchor: ghost.anchor, to: finger, hours: placementHours)
        var ghost = ghost
        ghost.isRanged = true
        ghost.start = range.start
        ghost.minutes = range.minutes
        ghost.movesStart = finger < (ghost.anchor / Double(TimeGrid.step)).rounded(.down) * Double(TimeGrid.step)
        let upper = min(placementHours.endMinute, TimelineHours.latestMinute)
        ghost.isAtLimit = finger < Double(placementHours.startMinute) || finger >= Double(upper)
        return ghost
    }

    /// The empty grid's hit area for making a task: a hold, then a drag
    /// that sizes it (touch), or a double-click or a drag (Mac). VoiceOver
    /// makes one from the timeline's actions instead, so the layer stays
    /// out of its way.
    private func createLayer(_ create: TimelineCreate, size: CGSize) -> some View {
        Color.clear
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            #if os(iOS)
            .gesture(BlockHoldDrag(isEnabled: preview == nil && create.pending == nil) { phase in
                holdCreate(phase, create)
            })
            .sensoryFeedback(.impact(weight: .medium), trigger: holdStarts)
            // As a block's drag: a tick per step the range changes, the
            // anchor crossed included, and a rigid tap at a limit.
            .sensoryFeedback(.selection, trigger: sizingStep) { (old: [Int]?, new: [Int]?) in
                old != nil && new != nil && old != new
            }
            .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.5), trigger: holdGhost?.isAtLimit ?? false) {
                (old: Bool, new: Bool) in !old && new
            }
            #else
            .onTapGesture(count: 2, coordinateSpace: .named("timeline")) { location in
                guard preview == nil, create.pending == nil else { return }
                create.begin(HoldCreate.start(atMinute: geometry.minute(forY: location.y), hours: placementHours), nil)
            }
            .gesture(macSizing(create))
            #endif
            .accessibilityHidden(true)
    }

    #if os(iOS)
    /// The sized range while a drag sizes it, for the step haptic.
    private var sizingStep: [Int]? {
        guard let holdGhost, holdGhost.isRanged else { return nil }
        return [holdGhost.start, holdGhost.minutes]
    }
    #endif

    #if os(macOS)
    /// A drag on empty grid sizes a new task straight away, from where it
    /// began to the pointer, and asks for its title on release. A wheel or
    /// trackpad scroll is another input, and a backlog drop a system drag,
    /// so neither competes with it.
    private func macSizing(_ create: TimelineCreate) -> some Gesture {
        DragGesture(minimumDistance: TimelineStyle.macDragThreshold, coordinateSpace: .named("timeline"))
            .updating($isMacSizing) { _, sizing, _ in sizing = true }
            .onChanged { value in
                guard preview == nil, create.pending == nil, lift.liftedID == nil else { return }
                let ghost = holdGhost ?? HoldGhost(
                    anchor: geometry.minute(forY: value.startLocation.y), touchY: value.startLocation.y,
                    start: 0, minutes: 0
                )
                holdGhost = sized(ghost, toY: value.location.y)
                followCreate(toY: value.location.y)
            }
            .onEnded { value in
                followCreate(toY: nil)
                // From the values, not `holdGhost`: the gesture state's
                // reset may already have cleared it.
                guard preview == nil, create.pending == nil, lift.liftedID == nil else { return }
                let anchor = geometry.minute(forY: value.startLocation.y)
                let ghost = sized(HoldGhost(anchor: anchor, touchY: value.startLocation.y, start: 0, minutes: 0),
                                  toY: value.location.y)
                holdGhost = nil
                create.begin(ghost.start, ghost.minutes)
            }
    }
    #endif

    #if os(iOS)
    /// A hold on empty grid: the ghost appears under the finger at the
    /// default length. Let go in place, it asks for the title and a length.
    /// Once the finger has travelled `HoldCreate.sizingThreshold`, the drag sizes
    /// the task from the held cell to the finger instead, and letting go
    /// asks only for the title. The grid doesn't scroll meanwhile
    /// (`isDragging`), and neither does Timeline's pager.
    private func holdCreate(_ phase: DragPhase, _ create: TimelineCreate) -> Bool {
        switch phase {
        case .began(let location):
            guard preview == nil else { return false }
            let minute = geometry.minute(forY: location.y)
            let start = HoldCreate.start(atMinute: minute, hours: placementHours)
            withAnimation(reduceMotion ? nil : TimelineStyle.liftAnimation) {
                holdGhost = HoldGhost(anchor: minute, touchY: location.y, start: start, minutes: HoldCreate.defaultMinutes)
            }
            holdStarts += 1
            isDragging = true
            return true
        case .changed(let location):
            let y = location.y
            guard let ghost = holdGhost, sizes(ghost, toY: y) else { return true }
            holdGhost = sized(ghost, toY: y)
            followCreate(toY: y)
        case .ended(let location):
            let y = location.y
            followCreate(toY: nil)
            if let ghost = holdGhost {
                if sizes(ghost, toY: y) {
                    let ranged = sized(ghost, toY: y)
                    create.begin(ranged.start, ranged.minutes)
                } else {
                    create.begin(ghost.start, nil)
                }
            }
            holdGhost = nil
            isDragging = false
        case .cancelled:
            followCreate(toY: nil)
            withAnimation(reduceMotion ? nil : TimelineStyle.cancelAnimation) { holdGhost = nil }
            isDragging = false
        }
        return true
    }

    /// Whether the finger at `y` sizes `ghost`: it has travelled
    /// `HoldCreate.sizingThreshold` from the touch, now or before, so a
    /// wobble or a drift at lift-off stays a plain hold.
    private func sizes(_ ghost: HoldGhost, toY y: CGFloat) -> Bool {
        ghost.isRanged || HoldCreate.sizes(travel: y - ghost.touchY)
    }
    #endif

    /// Where the pill is drawn: on the first line when a task too long for
    /// the range would start above it (`BlockDrag.placedStart`). Its label
    /// keeps the real start.
    private var pillPosition: Int? {
        pillMinute.map { max($0, geometry.hours.startMinute) }
    }

    /// A block's content with its drag gesture, its open tap and, on the Mac,
    /// its resize pointer zone. Done blocks keep their slot, and their checkbox
    /// and tap keep working.
    @ViewBuilder
    private func content(for placement: Placement) -> some View {
        let block = placement.block
        let bounds = placementHours.startMinute..<placementHours.endMinute
        // Every other write first ends the dropped block's no-animation
        // override, in the same event as its change, so ticks and VoiceOver
        // steps on it animate again.
        let reschedule = block.isReschedulable
            ? BlockContent.Reschedule(
                bounds: bounds,
                onMove: { droppedID = nil; return onMove(block, $0) },
                onResize: { droppedID = nil; return onResize(block, $0) }
            )
            : nil
        let openAction: (() -> Void)? = onOpen == nil ? nil : { open(block) }
        let content = BlockContent(
            block: block, state: placement.state, size: placement.frame.size, minutes: placement.minutes,
            span: block.minuteSpan ?? 0..<0, onToggle: onToggle.map { toggle in { droppedID = nil; toggle(block) } },
            reschedule: reschedule,
            removal: removal.flatMap { block.isOpen && $0.allows(block) ? $0 : nil },
            anytimeMove: anytimeMove.flatMap { $0.allows(block) ? $0 : nil },
            onOpen: openAction,
            // Not while lifted: its content is hidden then, and dropping the
            // checkbox mid-hold would change the view the hold runs on.
            isSelected: isSelected(block) && !isDragged(block),
            opens: openAction != nil
        )
        // Only a block that moves or opens takes focus: not a done block when `onOpen` is nil.
        .blockFocus(block.isReschedulable || openAction != nil)
        .focused($focusedBlock, equals: ObjectIdentifier(block))
        .onKeyPress(keys: [.upArrow, .downArrow, .return], phases: [.down, .repeat, .up]) { press in
            handleKey(press, for: block, bounds: bounds, open: openAction)
        }
        #if os(iOS)
        content
            // A done block's hold selects it, so a narrow one can be opened.
            .gesture(BlockHoldDrag(isEnabled: block.isReschedulable || openAction != nil) { phase in
                handle(phase, for: placement)
            })
            // Outside the gated drag, so done blocks open too. The checkbox
            // `Button` is a child, so its column still ticks.
            .openTap(openAction)
        #else
        content
            .overlay(alignment: .bottomTrailing) {
                // A child of the dragged view, so a drag starting here still
                // reaches the gesture. Hidden while dragging, so the moving
                // pointer doesn't switch to resize over other blocks.
                if block.isReschedulable, preview == nil {
                    Color.clear
                        .frame(
                            width: max(0, placement.frame.width - checkboxWidth),
                            height: TimelineStyle.resizeZoneHeight(blockHeight: placement.frame.height)
                        )
                        .contentShape(Rectangle())
                        .pointerStyle(.frameResize(position: .bottom))
                }
            }
            .gesture(macDrag(for: placement), including: block.isReschedulable ? .all : .subviews)
            // After the resize overlay, so a click in its zone opens too.
            .openTap(openAction)
        #endif
    }

    /// A key press on the focused block (`BlockKeyCommand`). A single press
    /// saves its step like a VoiceOver action; repeats step the drag preview
    /// instead, saved once on key up through the same drop as a drag. While
    /// a drag holds the lift, the keys do nothing. A step at a bound is
    /// still handled, so the scroll view doesn't take the key and jump away
    /// from the block.
    private func handleKey(
        _ press: KeyPress, for block: Block, bounds: Range<Int>, open: (() -> Void)?
    ) -> KeyPress.Result {
        let id = ObjectIdentifier(block)
        let key: BlockKeyCommand.Key
        switch press.key {
        case .upArrow: key = .up
        case .downArrow: key = .down
        case .return: key = .return
        default: return .ignored
        }
        // Whatever the modifiers by now: ⌥ may come up before the arrow.
        if press.phase == .up {
            guard key != .return, lift.isStepping, lift.liftedID == id else { return .ignored }
            endSteps()
            return .handled
        }
        guard let command = BlockKeyCommand(key: key, modifiers: .init(press.modifiers)) else { return .ignored }
        if lift.liftedID != nil, !lift.isStepping { return .handled }
        guard let step = command.step else {
            guard let open else { return .ignored }
            // A held return opens once.
            if press.phase == .down { open() }
            return .handled
        }
        let kind: Lift.Kind = step.isResize ? .resize : .move
        // Another block's steps, or this one's of the other kind (⇧ pressed
        // or let go mid-hold), drop first.
        if lift.isStepping, lift.liftedID != id || lift.preview?.kind != kind { endSteps() }
        // After that drop, which may have just moved this block.
        guard block.isReschedulable, let start = block.startMinute else { return .ignored }
        if press.phase == .down, !lift.isStepping {
            guard let change = command.change(start: start, minutes: block.plannedMinutes, bounds: bounds)
            else { return .handled }
            droppedID = nil
            let saved = switch change {
            case .move(let newStart): onMove(block, newStart)
            case .resize(let newMinutes): onResize(block, newMinutes)
            }
            if saved {
                announce(change.announcement(start: start, minutes: block.plannedMinutes))
                reveal(start: block.startMinute ?? start, minutes: block.plannedMinutes, kind: kind)
            }
            return .handled
        }
        if lift.liftedID == nil {
            droppedID = nil
            // A drag's leftovers mustn't steer this lift.
            tracker.pointer = nil
        }
        changeLift(animation: lift.liftedID == nil && !reduceMotion ? TimelineStyle.liftAnimation : nil) {
            _ = $0.step(id: id, kind: kind, by: step.direction, start: start, minutes: block.plannedMinutes, bounds: bounds)
        }
        if let preview { reveal(start: preview.startMinute, minutes: preview.minutes, kind: kind) }
        return .handled
    }

    /// Drops a held key's lift, saving it like a drag's drop and reading
    /// out where the block ended up. Does nothing for a drag's lift.
    private func endSteps() {
        guard lift.isStepping, let id = lift.liftedID else { return }
        var new = lift
        let drop = new.endSteps(id: id)
        withAnimation(drop == nil ? TimelineStyle.cancelAnimation : TimelineStyle.ghostFadeAnimation) { lift = new }
        guard let drop, commit(drop),
              let block = blocks.first(where: { ObjectIdentifier($0) == id }), let start = block.startMinute
        else { return }
        let change: BlockKeyCommand.Change = drop.kind == .move ? .move(to: drop.value) : .resize(to: drop.value)
        announce(change.announcement(start: start, minutes: block.plannedMinutes))
    }

    /// Scrolls just enough to show a block stepped by a key at `start` of
    /// `minutes`: all of it for a move, its end for a resize.
    private func reveal(start: Int, minutes: Int, kind: Lift.Kind) {
        let end = BlockLength.end(start: start, minutes: minutes)
        let bottom = contentY(geometry.y(forMinute: end))
        let top = kind == .move ? contentY(geometry.y(forMinute: start)) : bottom
        onReveal(top...bottom)
    }

    private func announce(_ message: String) {
        AccessibilityNotification.Announcement(message).post()
    }

    /// Opens a block's task, unless a block is lifted: a second finger
    /// mustn't push the detail mid-drag. Writes nothing to the timeline.
    private func open(_ block: Block) {
        guard lift.liftedID == nil else { return }
        onOpen?(block)
    }

    /// The lifted block's ghost frame: its stored column's x and width, at
    /// the preview's times, and its state at those times.
    private func ghost(for preview: Lift.Preview, in placements: [Placement]) -> Placement? {
        guard let placement = placements.first(where: { ObjectIdentifier($0.block) == preview.id }),
              let span = geometry.visibleSpan(start: preview.startMinute, minutes: preview.minutes)
        else { return nil }
        let frame = CGRect(
            x: placement.frame.minX, y: geometry.y(forMinute: span.lowerBound),
            width: placement.frame.width, height: geometry.height(forMinutes: span.count)
        )
        let state = BlockState(openAt: preview.startMinute..<preview.endMinute, nowMinute: nowMinute)
        return Placement(block: placement.block, frame: frame, minutes: span.count, state: state)
    }

    /// A move leaves the faded block behind; a resize grows the ghost in
    /// place, so there's nothing behind it.
    private func fillOpacity(_ block: Block) -> Double {
        guard let preview, preview.id == ObjectIdentifier(block) else { return 1 }
        return preview.kind == .move ? TimelineStyle.originOpacity : 0
    }

    private func isDropped(_ block: Block) -> Bool {
        droppedID == ObjectIdentifier(block)
    }

    /// The now pill fades when the drag pill would sit on it.
    private func isDragPillNear(_ minute: Int) -> Bool {
        guard let edge = pillPosition else { return false }
        return abs(edge - minute) <= TimelineStyle.nowLabelClearance
    }

    /// Each drawn block's reschedulability, which the touch selection
    /// follows: it ends when its block goes or is ticked or unticked.
    private var drawnReschedulability: [ObjectIdentifier: Bool] {
        var drawn: [ObjectIdentifier: Bool] = [:]
        for block in blocks {
            guard let start = block.startMinute,
                  geometry.visibleSpan(start: start, minutes: block.plannedMinutes) != nil
            else { continue }
            drawn[ObjectIdentifier(block)] = block.isReschedulable
        }
        return drawn
    }

    /// Blocks a drag may be lifting: drawn and reschedulable.
    private var movableIDs: [ObjectIdentifier] {
        blocks.compactMap { block in
            guard block.isReschedulable, let start = block.startMinute,
                  geometry.visibleSpan(start: start, minutes: block.plannedMinutes) != nil
            else { return nil }
            return ObjectIdentifier(block)
        }
    }

    /// One drag event on a placed block. At `.began`, returns whether the
    /// block lifts: one lifts at a time, so a hold that begins while another
    /// is lifted is turned down. `kind` fixes the drag's kind, for the
    /// grabber; nil picks it from where the press began. On touch, a block
    /// that lifts becomes the selected one.
    @discardableResult
    private func handle(_ phase: DragPhase, for placement: Placement, kind fixedKind: Lift.Kind? = nil) -> Bool {
        let block = placement.block
        let id = ObjectIdentifier(block)
        switch phase {
        case .began(let location):
            #if os(iOS)
            // A done block doesn't lift; the hold selects it, so a tap opens
            // it even where it's too narrow to tap past its checkbox.
            if !block.isReschedulable {
                guard lift.liftedID == nil else { return false }
                if selectedID != id { doneSelections += 1 }
                select(id)
                return false
            }
            #endif
            guard let start = block.startMinute else { return false }
            var new = lift
            let kind = fixedKind ?? kind(at: location, in: placement)
            guard new.begin(id: id, kind: kind, start: start, minutes: block.plannedMinutes)
            else { return false }
            droppedID = nil
            scrollOffset.held = 0
            tracker.pointer = LiftPointer(
                id: id, contentY: contentY(location.y), offset: scrollOffset.y,
                visibleHeight: viewport.visibleHeight
            )
            withAnimation(reduceMotion ? nil : TimelineStyle.liftAnimation) {
                lift = new
                #if os(iOS)
                selectedID = id
                #endif
            }
        case .changed(let location):
            let y = location.y
            followHeldTop()
            guard lift.liftedID == id, let travel = travel(to: y, for: id) else { break }
            changeLift { $0.update(id: id, translation: travel, geometry: placementGeometry) }
            tracker.pointer?.move(to: contentY(y), offset: scrollOffset.y, visibleHeight: viewport.visibleHeight)
            tracker.pointer?.hover(x: contentPoint(location).x, strip: strip(lifting: block))
            lightStrip()
            followEdge()
        case .ended(let location):
            let y = location.y
            followHeldTop()
            // Dropped on the lit strip: no move on the timeline, the block
            // becomes an anytime one.
            if lift.liftedID == id, let anytimeMove, let pointer = tracker.pointer, pointer.id == id,
               pointer.dropsOnStrip(at: contentPoint(location), offset: scrollOffset.y) {
                changeLift(animation: TimelineStyle.cancelAnimation) { $0.cancel(id: id) }
                if anytimeMove.perform(block).changed { drops += 1 }
                break
            }
            var new = lift
            // A lift always has its start; 0 drops in place if not.
            let drop = new.end(id: id, translation: travel(to: y, for: id) ?? 0, geometry: placementGeometry)
            // A drop lands in place under the ghost, whose shadow fades out;
            // a cancel or in-place drop fades the ghost and brings the origin back.
            withAnimation(drop == nil ? TimelineStyle.cancelAnimation : TimelineStyle.ghostFadeAnimation) { lift = new }
            if let drop { commit(drop) }
        case .cancelled:
            changeLift(animation: TimelineStyle.cancelAnimation) { $0.cancel(id: id) }
        }
        return true
    }

    /// The leading column a block's checkbox takes, where no resize starts.
    private var checkboxWidth: CGFloat { onToggle == nil ? 0 : TimelineStyle.checkboxHitWidth }

    /// Which drag a press at `location` (in the "timeline" space) starts.
    private func kind(at location: CGPoint, in placement: Placement) -> Lift.Kind {
        let frame = placement.frame
        return .at(
            CGPoint(x: location.x - frame.minX, y: location.y - frame.minY), in: frame.size,
            zoneHeight: TimelineStyle.resizeZoneHeight(blockHeight: frame.height),
            checkboxWidth: checkboxWidth
        )
    }

    /// Applies `change`, skipping the write when nothing changed: every touch
    /// sample lands here, but the preview only moves at a grid step.
    private func changeLift(animation: Animation? = nil, _ change: (inout Lift) -> Void) {
        var new = lift
        change(&new)
        guard new != lift else { return }
        withAnimation(animation) { lift = new }
    }

    /// A y in the "timeline" space as scroll-content y: that space starts
    /// `verticalInset` into the content.
    private func contentY(_ y: CGFloat) -> CGFloat {
        y + verticalInset
    }

    /// A location in the "timeline" space in the scroll content's: that space
    /// starts `leadingInset` in from the edge, too.
    private func contentPoint(_ location: CGPoint) -> CGPoint {
        CGPoint(x: location.x + TimelineStyle.leadingInset, y: contentY(location.y))
    }

    /// The pointer's travel since `id`'s drag began, to `y` in the "timeline"
    /// space, held inside the visible area (`LiftPointer`), as the preview
    /// has it. Nil when the last drag that began was another block's.
    private func travel(to y: CGFloat, for id: ObjectIdentifier) -> CGFloat? {
        guard let pointer = tracker.pointer, pointer.id == id else { return nil }
        return pointer.travel(to: contentY(y), offset: scrollOffset.y, visibleHeight: viewport.visibleHeight)
    }

    /// Tells the lifted block's pointer how far the strip sliding in has
    /// moved the visible top (`ScrollOffset.held`), so a still pointer the
    /// top moved past neither scrolls the grid nor moves the block
    /// (`LiftPointer.topHeld(_:)`). Lights the strip when that put it under a
    /// pointer already up there.
    private func followHeldTop() {
        tracker.pointer?.topHeld(scrollOffset.held)
        lightStrip()
    }

    /// The preview's span in scroll-content y once it can't follow the
    /// pointer any further (a bound, or a resize's shortest length), so
    /// auto-scroll doesn't leave it behind. Nil while it can.
    private var stuckSpan: ClosedRange<CGFloat>? {
        guard let preview, preview.isAtLimit else { return nil }
        return contentY(geometry.y(forMinute: preview.startMinute))...contentY(geometry.y(forMinute: preview.endMinute))
    }

    /// The Anytime strip as the lifted `block`'s pointer meets it. Nil unless
    /// it's moving (not resizing) a block the strip takes.
    private func strip(lifting block: Block) -> LiftToAnytime? {
        guard let anytimeMove, anytimeMove.onHover != nil, let preview, preview.id == ObjectIdentifier(block),
              preview.kind == .move, !lift.isStepping, anytimeMove.allows(block)
        else { return nil }
        return LiftToAnytime(reach: TimelineStyle.anytimeDropReach, width: tracker.width)
    }

    /// Whether the lift has started moving a block the strip would take, so
    /// a hidden strip shows for it (`AnytimeMove.onCarry`). Not for a hold
    /// that hasn't moved: the strip would slide in under a still finger.
    private var carriesToAnytime: Bool {
        guard lift.isMoving, let preview, let anytimeMove, anytimeMove.onCarry != nil,
              let block = blocks.first(where: { ObjectIdentifier($0) == preview.id })
        else { return false }
        return anytimeMove.allows(block)
    }

    /// Lights the strip while the lifted block's pointer is over it, by the
    /// pointer's own word (`LiftPointer.isOverStrip`), which its release
    /// drops by too. The pointer outlives its lift, so one from an earlier
    /// lift, or while keys move the block, doesn't count.
    private func lightStrip() {
        guard let pointer = tracker.pointer, pointer.isOverStrip, pointer.id == lift.liftedID, !lift.isStepping
        else { return hoverAnytime(nil) }
        hoverAnytime(blocks.first { ObjectIdentifier($0) == pointer.id })
    }

    /// Tells the strip which block hovers over it, or nil for none, once per change.
    private func hoverAnytime(_ block: Block?) {
        guard (block != nil) != isOverAnytime else { return }
        isOverAnytime = block != nil
        anytimeMove?.onHover?(block.map {
            TimelineDrop.Ghost(title: $0.todo?.title ?? "", minutes: $0.plannedMinutes)
        })
    }

    /// Follows a backlog task's system drag over the grid. On the Mac the
    /// timeline scrolls its top edge from here. The system scrolls the bottom
    /// one, and on iOS both, so this leaves `isDragging` off: the scroll view
    /// has to keep running.
    private func followDrop(_ event: DropEvent) {
        #if os(macOS)
        switch event {
        case .entered:
            tracker.backlog.enter()
        case .moved(let y):
            tracker.backlog.move(toContentY: y, offset: scrollOffset.y, visibleHeight: viewport.visibleHeight)
        case .left:
            tracker.backlog.leave()
        case .dropped:
            tracker.backlog.drop()
        }
        followEdge()
        #endif
    }

    /// Starts or stops edge auto-scroll for where the pointer is now: the
    /// lifted block's, or else a backlog drag's. Never over the lit strip: a
    /// lifted block is on its way to drop there, and the grid would run away
    /// under it (`EdgeAutoScroll.isPaused`).
    private func followEdge() {
        let canScroll = if let id = lift.liftedID {
            tracker.pointer?.id == id
                && (tracker.pointer?.edge.canScroll(from: scrollOffset.y, maxOffset: viewport.maxY, stuck: stuckSpan) ?? false)
        } else if holdGhost?.isRanged == true, let edge = tracker.create {
            edge.canScroll(from: scrollOffset.y, maxOffset: viewport.maxY)
        } else {
            tracker.backlog.edge?.canScroll(from: scrollOffset.y, maxOffset: viewport.maxY) ?? false
        }
        guard canScroll != isAutoScrolling else { return }
        if canScroll {
            tracker.scrollY = scrollOffset.y
            tracker.lastFrame = nil
        }
        isAutoScrolling = canScroll
    }

    /// One frame of edge auto-scroll, for whichever drag `followEdge` runs
    /// the clock for.
    private func autoScrollFrame(at date: Date) {
        if lift.liftedID != nil {
            blockScrollFrame(at: date)
        } else if tracker.create != nil {
            createScrollFrame(at: date)
        } else {
            dropScrollFrame(at: date)
        }
    }

    /// Scrolls for a lifted block, then moves the preview to the time now
    /// under the pointer, which stays put while the grid slides under it.
    /// Stops at the content's ends, once the pointer leaves its zone, or once
    /// the preview can't follow.
    private func blockScrollFrame(at date: Date) {
        followHeldTop()
        guard let pointer = tracker.pointer, let id = lift.liftedID, pointer.id == id else {
            isAutoScrolling = false
            return
        }
        guard let y = scroll(pointer.edge, at: date, stuck: stuckSpan) else { return }
        tracker.pointer?.scrolled(to: y)
        changeLift {
            $0.update(id: id, translation: pointer.edge.travel(from: pointer.startY, offset: y), geometry: placementGeometry)
        }
    }

    /// The same for a drag sizing a new task: scrolls, then stretches the
    /// range to the time now under the still pointer. Stops once the drag
    /// has ended or stopped sizing.
    private func createScrollFrame(at date: Date) {
        guard let edge = tracker.create, let ghost = holdGhost, ghost.isRanged else {
            isAutoScrolling = false
            return
        }
        guard let y = scroll(edge, at: date) else { return }
        holdGhost = sized(ghost, toY: edge.heldPointerY + y - verticalInset)
    }

    /// Feeds a sizing drag's pointer, at `y` in the "timeline" space, to
    /// edge auto-scroll; `nil` ends it.
    private func followCreate(toY y: CGFloat?) {
        if let y {
            let pointerY = contentY(y) - scrollOffset.y
            if tracker.create == nil {
                tracker.create = EdgeAutoScroll(pointerY: pointerY, visibleHeight: viewport.visibleHeight)
            } else {
                tracker.create?.move(to: pointerY, visibleHeight: viewport.visibleHeight)
            }
        } else {
            tracker.create = nil
        }
        followEdge()
    }

    /// The same for a backlog task over the grid: scrolls, then moves the drop
    /// ghost to where the still pointer now is. Stops at the top, and once the
    /// drag has left or ended (`hover` clears where the system reports a
    /// cancel, `DragEndReader`).
    private func dropScrollFrame(at date: Date) {
        guard let edge = tracker.backlog.edge, let drop, let hover = drop.hover else {
            isAutoScrolling = false
            return
        }
        guard let y = scroll(edge, at: date) else { return }
        hoverStart = dropDelegate(drop).start(of: hover, atContentY: edge.contentY(atOffset: y))
    }

    /// Scrolls at `edge`'s speed for the time since the last frame, and
    /// returns the new offset, or nil when the view didn't move. Stops the
    /// clock once `edge` can't scroll.
    private func scroll(_ edge: EdgeAutoScroll, at date: Date, stuck: ClosedRange<CGFloat>? = nil) -> CGFloat? {
        let base = EdgeAutoScroll.frameBase(requested: tracker.scrollY, actual: scrollOffset.y)
        guard edge.canScroll(from: base, maxOffset: viewport.maxY, stuck: stuck) else {
            isAutoScrolling = false
            return nil
        }
        let elapsed = tracker.lastFrame.map { date.timeIntervalSince($0) } ?? 0
        tracker.lastFrame = date
        let y = edge.offset(after: elapsed, from: base, maxOffset: viewport.maxY)
        tracker.scrollY = y
        guard y != base else { return nil }
        onAutoScroll(y)
        return y
    }

    /// Writes a drop, provided its block is still on the timeline (by
    /// identity) and still reschedulable. Returns whether it saved a change.
    @discardableResult
    private func commit(_ drop: Lift.Drop) -> Bool {
        guard let block = blocks.first(where: { ObjectIdentifier($0) == drop.id }), block.isReschedulable
        else { return false }
        droppedID = drop.id
        let saved = switch drop.kind {
        case .move: onMove(block, drop.value)
        case .resize: onResize(block, drop.value)
        }
        if saved { drops += 1 }
        return saved
    }

    #if os(macOS)
    /// A plain drag: a wheel or trackpad scroll doesn't compete with it. The
    /// locations are in the "timeline" space, so the block moving under the
    /// pointer doesn't feed back into it, while the grid auto-scrolling under
    /// it does.
    private func macDrag(for placement: Placement) -> some Gesture {
        DragGesture(minimumDistance: TimelineStyle.macDragThreshold, coordinateSpace: .named("timeline"))
            .updating($isMacDragging) { _, dragging, _ in dragging = true }
            .onChanged { value in
                if lift.liftedID == nil { handle(.began(value.startLocation), for: placement) }
                handle(.changed(value.location), for: placement)
            }
            .onEnded { value in
                let block = placement.block
                let id = ObjectIdentifier(block)
                if lift.liftedID == id {
                    handle(.ended(value.location), for: placement)
                    return
                }
                // The cancel path cleared the lift first: it lands where it's
                // released, by this drag's own pointer when it's the one
                // tracked, in the frame its preview last had (`LiftPointer`).
                let kind = kind(at: value.startLocation, in: placement)
                let release = tracker.pointer.flatMap { pointer in
                    pointer.id == id ? pointer.release(
                        began: contentY(value.startLocation.y), at: contentPoint(value.location)
                    ) : nil
                }
                let translation: CGFloat
                switch release {
                case .anytime:
                    if anytimeMove?.perform(block).changed == true { drops += 1 }
                    return
                case .moved(let travel): translation = travel
                case nil: translation = value.translation.height
                }
                if let start = block.startMinute,
                   let drop = Lift.drop(
                       id: id, kind: kind, start: start, minutes: block.plannedMinutes,
                       translation: translation, geometry: placementGeometry
                   ) {
                    commit(drop)
                }
            }
    }
    #endif

    private func isDragged(_ block: Block) -> Bool {
        preview?.id == ObjectIdentifier(block)
    }

    /// Whether `block` is the selected one; never on the Mac.
    private func isSelected(_ block: Block) -> Bool {
        #if os(iOS)
        selectedID == ObjectIdentifier(block)
        #else
        false
        #endif
    }

    #if os(iOS)
    private func select(_ id: ObjectIdentifier?) {
        guard id != selectedID else { return }
        withAnimation(reduceMotion ? nil : TimelineStyle.liftAnimation) { selectedID = id }
    }

    /// The selected block's grabber, where the ghost draws its own, on a
    /// target that reaches past the bottom edge (`ResizeHandle`). A drag on
    /// it resizes without the hold. It stays put while its block is lifted,
    /// so its gesture keeps running, and hides behind the ghost's grabber.
    private func resizeHandle(for placement: Placement) -> some View {
        let frame = placement.frame
        let target = ResizeHandle.hitRect(blockFrame: frame, side: TimelineStyle.resizeHandleSide)
        let grabberTop = frame.maxY - TimelineStyle.resizeGrabberOuterHeight / 2 - target.minY
        return Color.clear
            .frame(width: target.width, height: target.height)
            .overlay(alignment: .top) {
                ResizeGrabber()
                    .offset(y: grabberTop)
                    .opacity(isDragged(placement.block) ? 0 : 1)
            }
            .contentShape(Rectangle())
            .gesture(BlockHoldDrag(isEnabled: true, holdDuration: 0, liftDistance: Lift.moveThreshold) { phase in
                handle(phase, for: placement, kind: .resize)
            })
            .offset(x: target.minX, y: target.minY)
            .transition(.opacity)
            .accessibilityHidden(true)
    }
    #endif

    /// The width right of the gutter, split between blocks and the lane.
    private func areas(of lane: EventLane, width: CGFloat) -> (blocks: EventLane.Area, lane: EventLane.Area?) {
        lane.areas(width: TimelineStyle.contentWidth(width, gutterWidth: gutterWidth), gap: TimelineStyle.eventLaneGap)
    }

    /// A frame for `span` in `slot`'s column of `area`. Blocks and events share
    /// this one rule, so their columns can't drift apart.
    private func frame(span: Range<Int>, slot: BlockLayout.Slot, in area: EventLane.Area) -> CGRect {
        let columnWidth = area.width / CGFloat(slot.columnCount)
        let gap = slot.column < slot.columnCount - 1 ? TimelineStyle.columnGap : 0
        return CGRect(
            x: gutterWidth + TimelineStyle.gutterSpacing + area.x + CGFloat(slot.column) * columnWidth,
            y: geometry.y(forMinute: span.lowerBound),
            width: max(0, columnWidth - gap),
            height: geometry.height(forMinutes: span.count)
        )
    }

    /// Frames from the visible part of each block and its column. Columns
    /// come from the drawn spans, so a block clipped at midnight lays out on
    /// what's on screen.
    private func placements(in area: EventLane.Area) -> [Placement] {
        let visible = blocks.compactMap { block -> (Block, Range<Int>)? in
            guard let start = block.startMinute,
                  let span = geometry.visibleSpan(start: start, minutes: block.plannedMinutes)
            else { return nil }
            return (block, span)
        }
        // Indices as ids: `blocks` is already in a stable order, and CloudKit
        // could in theory duplicate a UUID.
        let slots = BlockLayout.columns(for: visible.enumerated().map { index, item in
            BlockLayout.Span(id: index, start: item.1.lowerBound, minutes: item.1.count)
        })

        return visible.enumerated().compactMap { index, item in
            guard let slot = slots[index] else { return nil }
            let (block, span) = item
            let frame = frame(span: span, slot: slot, in: area)
            return Placement(block: block, frame: frame, minutes: span.count, state: BlockState(block: block, nowMinute: nowMinute))
        }
    }

    /// Frames for the events the lane kept, in its columns.
    private func eventPlacements(in lane: EventLane, area: EventLane.Area?) -> [EventPlacement] {
        guard let area else { return [] }
        return events.compactMap { event in
            guard let span = lane.spans[event.id], let slot = lane.slots[event.id] else { return nil }
            return EventPlacement(event: event, frame: frame(span: span, slot: slot, in: area), minutes: span.count)
        }
    }
}

/// Takes system drags of `PlanDragItem`s. A drop location is in the modified
/// view's own space, which is the scroll content, so placing it needs no
/// scroll-offset math; only the inset, which that view includes, comes off.
/// `report` tells the view where the drag is, for the Mac's top-edge
/// auto-scroll, which does take the offset off.
private struct TimelineDropDelegate: DropDelegate {
    let drop: TimelineDrop
    let day: CalendarDay
    let geometry: TimelineGeometry
    /// The caller's range, which a held start (R9) doesn't widen.
    let placementHours: TimelineHours
    let verticalInset: CGFloat
    @Binding var hoverStart: Int?
    let report: (DropEvent) -> Void

    private func minute(atContentY y: CGFloat) -> Double {
        geometry.minute(forY: y - verticalInset)
    }

    /// Where `ghost` would start with the pointer at content y `y`, or nil
    /// where it can't land (an anytime block that wouldn't fit after now).
    func start(of ghost: TimelineDrop.Ghost, atContentY y: CGFloat) -> Int? {
        PlanDrop.start(
            of: ghost.kind, atMinute: minute(atContentY: y), minutes: ghost.drawingMinutes,
            hours: placementHours, earliest: drop.earliest
        )
    }

    private var accepts: Bool {
        drop.hover.map { drop.accepts.contains($0.kind) } ?? false
    }

    func validateDrop(info: DropInfo) -> Bool {
        accepts && info.hasItemsConforming(to: [.planDragItem])
    }

    func dropEntered(info: DropInfo) {
        report(.entered)
    }

    /// A copy, never a move, even for our own drag: `hover` can outlive a
    /// cancelled one, and a source app takes a move to mean it should delete
    /// what was dragged. TextEdit does.
    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard let hover = drop.hover, accepts, let start = start(of: hover, atContentY: info.location.y) else {
            report(.left)
            hoverStart = nil
            return DropProposal(operation: .forbidden)
        }
        hoverStart = start
        drop.onHover(true)
        report(.moved(contentY: info.location.y))
        return DropProposal(operation: .copy)
    }

    func dropExited(info: DropInfo) {
        report(.left)
        hoverStart = nil
        drop.onHover(false)
    }

    /// Returns before the payload decodes, so the minute and the day are
    /// captured here. `perform` runs later and re-validates against the store.
    func performDrop(info: DropInfo) -> Bool {
        let minute = minute(atContentY: info.location.y)
        report(.dropped)
        hoverStart = nil
        guard accepts, let hover = drop.hover, start(of: hover, atContentY: info.location.y) != nil,
              let provider = info.itemProviders(for: [.planDragItem]).first
        else {
            drop.onHover(false)
            return false
        }
        PlanDrop.load(provider, minute: minute, day: day, perform: drop.perform)
        return true
    }
}

/// A backlog drag's drop callbacks, as its auto-scroll hears them.
private enum DropEvent {
    case entered
    /// An accepted update, with the pointer's y in the scroll content.
    case moved(contentY: CGFloat)
    /// It left the grid, or an update was refused.
    case left
    case dropped
}

/// A block drag's events, with the pointer's location in the "timeline"
/// space. The block follows the pointer's travel through that space since
/// `.began`, which includes the grid auto-scrolling under it.
private enum DragPhase {
    case began(CGPoint)
    case changed(CGPoint)
    /// Where the pointer was released.
    case ended(CGPoint)
    case cancelled
}

#if os(iOS)
/// The touch drag: hold for 0.3 s, then drag, like Calendar. A UIKit long
/// press rather than SwiftUI's `LongPressGesture.sequenced(before:
/// DragGesture)`, which on iOS 26 keeps a swipe that starts on a block from
/// scrolling the timeline. Until the hold is recognised, moving the finger
/// fails the long press and the scroll view takes the swipe.
///
/// Reports the drop (`.ended`) apart from a cancel or failure (`.cancelled`).
///
/// A selected block's grabber uses it with no hold: the press is
/// recognised at touch-down, so the scroll view never takes the swipe, and
/// the lift waits until the finger has moved `liftDistance` points, so a
/// tap on the grabber lifts nothing.
private struct BlockHoldDrag: UIGestureRecognizerRepresentable {
    var isEnabled: Bool
    /// How long a press holds before it's recognised.
    var holdDuration: TimeInterval = TimelineStyle.holdDuration
    /// How far the finger moves after recognition before `.began` is
    /// reported, from where it touched down; 0 reports it at recognition.
    var liftDistance: CGFloat = 0
    /// At `.began`, returns whether this hold may lift its block; one turned
    /// down gets no further calls until it ends.
    let onPhase: (DragPhase) -> Bool

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// Whether `onPhase` accepted the hold at recognition.
        var isLifting = false
        /// Where a recognised press touched down, while it waits for
        /// `liftDistance` before reporting `.began`.
        var pressStart: CGPoint?

        /// SwiftUI's own recognizers on the block, the checkbox `Button`
        /// among them, wait for the hold to fail. Otherwise the checkbox
        /// wins as the child gesture, and a hold on it ticks instead of
        /// lifting. A quick tap fails the hold at touch-up, so it still ticks
        /// at once. The scroll view's pan sits on another view and keeps its
        /// own rules.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            other.view === gestureRecognizer.view
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = holdDuration
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
        recognizer.minimumPressDuration = holdDuration
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let location = context.converter.location(in: .named("timeline"))
        let coordinator = context.coordinator
        switch recognizer.state {
        case .began:
            if liftDistance > 0 {
                coordinator.pressStart = location
            } else {
                coordinator.isLifting = onPhase(.began(location))
            }
        case .changed:
            // Cleared before asking, so a press turned down isn't asked again.
            if let start = coordinator.pressStart, abs(location.y - start.y) >= liftDistance {
                coordinator.pressStart = nil
                coordinator.isLifting = onPhase(.began(start))
            }
            if coordinator.isLifting { _ = onPhase(.changed(location)) }
        case .ended:
            if coordinator.isLifting { _ = onPhase(.ended(location)) }
            coordinator.isLifting = false
            coordinator.pressStart = nil
        default:
            if coordinator.isLifting { _ = onPhase(.cancelled) }
            coordinator.isLifting = false
            coordinator.pressStart = nil
        }
    }
}
#endif

/// The lifted block at its preview frame: fill and content in one piece,
/// drawn above everything else with a shadow, in the state its preview
/// times would give it. Resizing adds a grabber at the bottom edge.
private struct BlockGhost: View {
    let block: Block
    let kind: BlockLift<ObjectIdentifier>.Kind
    let state: BlockState
    let size: CGSize
    /// Drawn duration in minutes.
    let minutes: Int
    /// The preview's times.
    let span: Range<Int>
    /// Matches the blocks it stands in for.
    let hasCheckbox: Bool
    /// The timeline opens a tapped block. On touch the lifted block is
    /// about to be the selected one, so a narrow ghost already draws its
    /// title in place of the checkbox; the Mac has no selection.
    let opens: Bool

    #if os(iOS)
    private static let liftSelects = true
    #else
    private static let liftSelects = false
    #endif

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The shadow fades in once the ghost appears.
    @State private var isRaised = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            BlockFill(state: state, isLifted: true, isLeftover: block.isLeftover)
            BlockContent(
                block: block, state: state, size: size, minutes: minutes, span: span,
                onToggle: hasCheckbox ? {} : nil,
                isSelected: Self.liftSelects, opens: opens
            )
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .bottom) {
            if kind == .resize {
                ResizeGrabber()
                    .alignmentGuide(.bottom) { $0[VerticalAlignment.center] }
            }
        }
        .shadow(
            color: TimelineStyle.liftShadow(in: colorScheme).opacity(isRaised ? 1 : 0),
            radius: TimelineStyle.liftShadowRadius, y: TimelineStyle.liftShadowY
        )
        .onAppear {
            withAnimation(reduceMotion ? nil : TimelineStyle.liftAnimation) { isRaised = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The resize cue, centred on the bottom edge of a resizing ghost and of the
/// selected block, in the same place so a drag from the selected block's
/// grabber doesn't jump.
private struct ResizeGrabber: View {
    var body: some View {
        Capsule()
            .fill(.tint)
            .frame(width: TimelineStyle.resizeGrabberSize.width, height: TimelineStyle.resizeGrabberSize.height)
            .padding(TimelineStyle.resizeGrabberRingWidth)
            .background(.background, in: Capsule())
            .allowsHitTesting(false)
    }
}

/// A task on its way onto the grid or the Anytime strip: a dashed,
/// translucent block with its title, and on the strip its length once known.
struct TodoGhost: View {
    let title: String
    /// A trailing length label. The timeline shows it only while a drag
    /// sizes a new task; a dropped task's height shows its length there.
    var minutes: Int?
    let size: CGSize
    /// A new task that will be saved as work already done: the done
    /// block's grey, not the accent, which is for what's still to come.
    var isLog = false
    /// Keeps the title at the top even with a length label, as on the
    /// timeline, where a long ghost would otherwise centre it.
    var pinsTitleTop = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        TimelineStyle.shape
            .fill(isLog ? BlockLook.fill(.done, in: colorScheme, contrast: contrast) : PlanStyle.ghostFill)
            .overlay {
                TimelineStyle.shape.strokeBorder(
                    isLog ? PlanStyle.logGhostStroke : PlanStyle.ghostStroke,
                    style: StrokeStyle(lineWidth: PlanStyle.ghostStrokeWidth, dash: PlanStyle.ghostDash)
                )
            }
            .overlay(alignment: minutes == nil || pinsTitleTop ? .topLeading : .leading) {
                HStack {
                    Text(title)
                        .lineLimit(1)
                    if let minutes {
                        Spacer(minLength: PlanStyle.ghostPadding)
                        Text(Estimate.short(minutes: max(minutes, 1)))
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .font(PlanStyle.ghostFont)
                .monospacedDigit()
                .foregroundStyle(isLog ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                .padding(PlanStyle.ghostPadding)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The edge a drag moves (start for a move, end for a resize) in an accent
/// pill in the gutter, like the now pill.
private struct DragPill: View {
    let minute: Int
    let gutterWidth: CGFloat

    var body: some View {
        TimePill(minute: minute, color: Palette.accent)
            .frame(width: gutterWidth, alignment: .trailing)
            .alignmentGuide(VerticalAlignment.top) { $0[VerticalAlignment.center] }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A wall-clock time in white on a coloured capsule.
private struct TimePill: View {
    let minute: Int
    let color: Color

    var body: some View {
        Text(TimelineHours.label(forMinute: minute))
            .font(TimelineStyle.nowLabelFont)
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Spacing.xs)
            .padding(.vertical, 1)
            .background(color, in: Capsule())
    }
}

private extension View {
    /// Nil adds no drop target at all, so Today's timeline is unchanged. The
    /// shape makes the empty grid take drops: without it only the blocks, labels
    /// and hour lines do, and a release between them creates nothing.
    @ViewBuilder
    func dropTarget(_ delegate: TimelineDropDelegate?) -> some View {
        if let delegate {
            contentShape(Rectangle())
                .onDrop(of: [.planDragItem], delegate: delegate)
        } else {
            self
        }
    }

    /// Keyboard focus for a timeline block. On the Mac only Tab, with
    /// Keyboard Navigation on, focuses it (`.activate`, like a button), so a
    /// click or drag leaves no ring; the ring follows the rounded corners.
    @ViewBuilder
    func blockFocus(_ isFocusable: Bool) -> some View {
        #if os(macOS)
        focusable(isFocusable, interactions: .activate)
            .contentShape(.focusEffect, TimelineStyle.shape)
        #else
        focusable(isFocusable)
        #endif
    }

    /// A tap that runs `action`; nil adds no tap at all.
    @ViewBuilder
    func openTap(_ action: (() -> Void)?) -> some View {
        if let action {
            onTapGesture(perform: action)
        } else {
            self
        }
    }

    /// iOS haptics for a drag: a firm tap on lift, a tick per 15-minute step,
    /// a rigid tap on reaching a bound, and a light tap when a drop saves.
    /// Nothing on a cancel or an in-place drop, and no step ticks while the
    /// grid auto-scrolls, where they would run into a buzz.
    @ViewBuilder
    func dragFeedback(preview: BlockLift<ObjectIdentifier>.Preview?, drops: Int, isAutoScrolling: Bool) -> some View {
        #if os(iOS)
        let liftedID: ObjectIdentifier? = preview?.id
        let step: [Int]? = isAutoScrolling ? nil : preview.map { [$0.startMinute, $0.minutes] }
        let isAtLimit: Bool = preview?.isAtLimit ?? false
        self
            .sensoryFeedback(.impact(weight: .medium), trigger: liftedID) { (old: ObjectIdentifier?, new: ObjectIdentifier?) in
                old == nil && new != nil
            }
            .sensoryFeedback(.selection, trigger: step) { (old: [Int]?, new: [Int]?) in
                old != nil && new != nil && old != new
            }
            .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.5), trigger: isAtLimit) { (old: Bool, new: Bool) in
                !old && new
            }
            .sensoryFeedback(.impact(weight: .light), trigger: drops)
        #else
        self
        #endif
    }
}

/// The red now-line from the gutter edge to the trailing edge, with the time
/// in a pill in the gutter. Decorative: the grid summary carries the time.
private struct NowLine: View {
    let minute: Int
    let gutterWidth: CGFloat
    /// The drag pill sits on the now pill, so the now pill makes way.
    var hidesLabel = false

    var body: some View {
        HStack(spacing: 0) {
            TimePill(minute: minute, color: TimelineStyle.nowColor)
                .opacity(hidesLabel ? 0 : 1)
                .frame(width: gutterWidth, alignment: .trailing)
            Rectangle()
                .fill(TimelineStyle.nowColor)
                .frame(height: TimelineStyle.nowLineHeight)
        }
        // Centre on the line, like the hour labels.
        .alignmentGuide(VerticalAlignment.top) { $0[VerticalAlignment.center] }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Hour lines with their labels in a leading gutter. Decorative, so VoiceOver
/// gets one summary element instead of stepping through every hour.
///
/// Midnight, where the day runs on into the next morning, gets a firmer line
/// with the next day's weekday on it, so 0:00–6:00 reads as that night.
private struct HourGrid: View {
    let day: CalendarDay
    let geometry: TimelineGeometry
    let gutterWidth: CGFloat
    let nowMinute: Int?
    /// The edge a drag moves, whose pill also needs the gutter.
    var dragMinute: Int?

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let hours = geometry.hours
        ZStack(alignment: .topLeading) {
            ForEach(hours.hourMarks, id: \.self) { hour in
                HStack(spacing: TimelineStyle.gutterSpacing) {
                    Text(TimelineHours.label(forHour: hour))
                        .font(TimelineStyle.hourLabelFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(width: gutterWidth, alignment: .trailing)
                        // Make room for the now and drag pills.
                        .opacity(isNear(hour, nowMinute) || isNear(hour, dragMinute) ? 0 : 1)
                    Rectangle()
                        .fill(isMidnight(hour) ? AnyShapeStyle(.secondary) : AnyShapeStyle(.separator))
                        .frame(height: 1 / displayScale)
                        .overlay(alignment: .topLeading) {
                            if isMidnight(hour) {
                                Text(weekday(after: hour))
                                    .font(TimelineStyle.hourLabelFont)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .padding(.top, Spacing.half)
                                    .padding(.leading, Spacing.xs)
                                    .fixedSize()
                            }
                        }
                }
                // Centre the label on its line, as Calendar does.
                .alignmentGuide(VerticalAlignment.top) { $0[VerticalAlignment.center] }
                .offset(y: geometry.y(forMinute: hour * 60))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
        // Before the blocks, which are ordered by start time.
        .accessibilitySortPriority(Double(24 * 60 + 1))
    }

    /// A midnight inside the drawn hours: the day running on into the next.
    private func isMidnight(_ hour: Int) -> Bool {
        hour > 0 && hour % 24 == 0 && hour < geometry.hours.end
    }

    /// The weekday that starts at midnight `hour`, e.g. "Saturday".
    private func weekday(after hour: Int) -> String {
        day.adding(days: hour / 24).start(in: .current).formatted(.dateTime.weekday(.wide))
    }

    private func isNear(_ hour: Int, _ minute: Int?) -> Bool {
        guard let minute else { return false }
        return abs(hour * 60 - minute) <= TimelineStyle.nowLabelClearance
    }

    private var summary: String {
        let hours = geometry.hours
        let range = "Timeline, \(TimelineHours.label(forHour: hours.start)) to \(TimelineHours.label(forHour: hours.end))"
        guard let nowMinute else { return range }
        return "\(range), now \(TimelineHours.label(forMinute: nowMinute))"
    }
}

#Preview("6:00 to 6:00") {
    DayTimeline(day: .today(), hours: .default)
}

#Preview("9–17") {
    DayTimeline(day: .today(), hours: TimelineHours(start: 9, end: 17))
}

/// A drop waiting on its estimate: the ghost and pill, with nothing written.
#Preview("Pending drop") {
    DayTimeline(day: .today(), hours: .default, drop: TimelineDrop(
        pending: (TimelineDrop.Ghost(title: "Renew passport", minutes: 45), 10 * 60 + 15),
        perform: { _ in }
    ))
}

private extension BlockKeyCommand.Modifiers {
    /// The four that choose a command; caps lock, and the function and
    /// numeric-pad flags the Mac sets on arrow keys, don't count.
    init(_ modifiers: EventModifiers) {
        self = []
        if modifiers.contains(.option) { insert(.option) }
        if modifiers.contains(.shift) { insert(.shift) }
        if modifiers.contains(.command) { insert(.command) }
        if modifiers.contains(.control) { insert(.control) }
    }
}
