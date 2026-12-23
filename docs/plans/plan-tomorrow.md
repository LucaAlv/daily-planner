# Plan: Plan tomorrow (evening session, step 2)

Branch: `claude/foundation-todos-planning-b9cd42` · Base: `main` @ 28cfd1a

> **Status, 2026-11-02:** `main` moved after this plan was written: block drag
> (#14), backlog drag-to-reorder (#17) and the capture save-error message (#18)
> all merged, and this branch merged `main` @ 281a511. T0 is met. Line
> references in the plan body were re-checked against that merge. The review
> report at the end is a dated record of the review against 28cfd1a and is left
> as written.

> **Status, 2026-11-05:** PR 2 (T7–T12) is built on `claude/plan-tomorrow-drag`.
> How it differs from the body below:
>
> - **The drop area covers the vertical insets**, as the spike's T7 note
>   suggested: the delegate sits outside the padding and subtracts the inset.
> - **No `PlanDragState` class.** `PlanTomorrowView` keeps the dragged task in
>   `@State`, and `TimelineDrop.hover` passes it down.
> - **R13's foreign text:** the drop proposes `.copy`, never `.move` as the body
>   says. The Mac check found that a `.move` proposal made TextEdit delete text
>   dragged onto the timeline, so the source must never be told it moved. A drag
>   this view didn't begin is refused too (`hover` is nil, `validateDrop` fails and
>   the proposal is `.forbidden`), with no custom `UTType`. That also refuses a row
>   from a second Mac window. `hover` stays set after a cancelled drag, so foreign
>   text can pass until the next drop, but its decode fails and `.copy` leaves the
>   source alone.
> - **The iPhone timeline ends at the peeking drawer's top** rather than using
>   `safeAreaPadding`, so bottom auto-scroll works (S6). Its height doesn't change
>   with the drawer, so a collapse doesn't re-aim the scroll.
> - **The drawer follows the backlog:** it drops to peek when the backlog empties
>   and rises to medium when the first task arrives. The tab outlives a visit, so
>   tasks captured after an empty first look would otherwise stay hidden.
>
> Checked with a throwaway XCUITest from a fresh install on the iPhone 17 Pro Max
> and iPad Pro 13" simulators (iOS 26.2): a drop with an estimate, the prompt
> (Cancel, preset, Custom + Add), a drop over a block, a relaunch, the hover ghost
> and pill. iPhone only: the drawer's restore after a drop, its tap and swipe, a
> drop in the top inset, and auto-scroll above the drawer. The Mac and a physical
> iPhone were not run by this test, and neither was VoiceOver's "Add to Tomorrow".
> The user ran the Mac by hand from an empty store: the hover ghost and pill, the
> prompt, Custom, the "Add to Tomorrow" menu item, a drop over a block and a
> relaunch all pass. T10 still waits on the physical iPhone.

## Goal

Step 1 of the evening session (Review) has shipped. After the last day is
reviewed, the Plan tab shows an "All reviewed" placeholder
(`Views/PlanView.swift:46`). Nothing in the running app can give a task its
first block. This slice adds Step 2, which turns the Plan tab into the place
where tomorrow gets planned. It covers all four items from `docs/TODOS.md` →
"3. Review + Plan Tomorrow" → "Step 2: Plan tomorrow":

1. Two-pane layout: the backlog on the left on Mac and iPad, a pull-up drawer
   on iPhone, and tomorrow's timeline filling the rest
2. Drag a task from the backlog onto the timeline to create a block
3. Ask for an estimate on drop when the task has none
4. Capacity bar: "6h 30m planned · 9h free" (free = the visible hour range
   minus calendar events)

The slice is too big for one comfortable PR, and its risk sits in one place:
system drag and drop out of an iPhone drawer. **Proposal: two PRs, with a
throwaway spike first** (see "PR breakdown"). PR 1 ships tomorrow's timeline
and the capacity bar with no drag and drop. PR 2 ships the backlog pane, the
drawer, drag and drop, and the estimate prompt.

### Not in this slice (stay unchecked)

- **Subtracting calendar events.** EventKit (TODOS §2, last item) isn't built.
  The capacity math takes a `busy` parameter that callers pass as `[]` for now
  (see Decision D7).
- **Anytime strip.** Tomorrow's anytime blocks still aren't drawn (see Risk
  R6 and Decision D8).
- **Auto-scroll while a system drag hovers near the timeline's top or bottom
  edge** (Risk R4). This joins the block-drag follow-up TODO.
- **Capture in the Plan pane.** New tasks are added in the Backlog tab, and the
  Plan pane only lists them.
- **Opening task detail from the Plan pane** (Decision D9).
- **Morning gate**, and deciding the target day for planning finished after
  midnight. This slice routes Review's target day and Plan's target day
  through one function, so that decision later changes one line (see "Target
  day").
- **Manual backlog reorder in the pane.** Reorder shipped in the Backlog tab
  (#17), and `Todo.backlog(from:today:)` returns that order. The pane shows
  the same order but doesn't offer `.onMove` itself.
- **App-wide undo** (already a TODO). Note: review can't take back a mistaken
  drop. It excludes future days (`DayReview.swift:35`), so tomorrow's block
  can't be sent to the backlog until tomorrow evening, and moving it only
  changes its time. A direct "Remove from Tomorrow" action is proposed as
  D15 (eng review O2).

## Constraints from the repo

- **Hard gate (T0): met 2026-11-02.** Block drag merged to `main` in #14
  (826170e). When this plan was written, the building blocks this slice reuses
  existed only on the branch `claude/next-today-todo-4a2d4c` (8 commits ahead
  of `main`, head f3a8da8). All of them are now on `main`:
  - `Support/BlockDrag.swift`
  - `Support/BlockLift.swift`
  - `Block.isReschedulable` / `move(toStartMinute:)` / `resize(toMinutes:)`
  - `TimelineGeometry.minutes(forHeight:)`
  - `DayTimeline`'s `onMove`/`onResize` inputs
  - the ghost, the drag pill, and the shared `commit` in `TodayView`

  That branch changed `DayTimeline.swift` alone by +495/−131 lines. The line
  numbers once marked *(drag branch)* were re-checked on `main` after the
  merge and are unchanged.
- **Tests are hostless** (`project.yml`). `DailyPlannerTests` compiles only
  `DailyPlanner/Models` and `DailyPlanner/Support`, so the slice's logic goes
  there:
  - drop point → start minute
  - which tasks can be planned
  - creating a block
  - the capacity math
  - drawer snapping

  Views get previews and manual checks.
- **Deployment targets are iOS 26 and macOS 15.** Every API used is checked
  against the MacOSX26.2 and iPhoneOS26.2 SDK swiftinterfaces (see "APIs and
  availability"). The newer drag and drop APIs (`DropSession`,
  `onDropSessionUpdated`, `onDragSessionUpdated`, drag containers) are
  macOS 26 only, so they're off-limits.
- **Cross-container drags use system drag and drop.** This was decided in
  `docs/plans/today-block-drag.md`, finding O-M6. In-timeline move and resize
  keep their gestures. `onMove`/`onResize` are the shared commit API, not a
  shared mechanism.
- **Wall-clock minutes only** (`TimelineGeometry` header). In
  `TimelineContent`, a y in the named `"timeline"` space equals
  `geometry.y(forMinute:)`, because the vertical inset is applied outside it:
  `.coordinateSpace(.named("timeline"))` then `.padding(.vertical, verticalInset)`,
  `DayTimeline.swift:282-283`.
- **The grid is `TimeGrid.step` (15 minutes).** Snapping goes through
  `TimeGrid.snapped` / `BlockDrag`, never a local constant.
- **Blocks stay put, and overlaps are intentional** (SPEC principles). A drop
  never pushes other blocks aside, and it never refuses a slot because the
  slot is taken.
- **Backlog is derived state**: open todos with no open block today or later
  (`Todo.backlog(from:today:)`, `Models/Todo.swift:64`). A task leaves it as
  soon as it has an open block tomorrow. Nothing has to be removed by hand.
- **Review's Tomorrow outcome guards against duplicates**
  (`Models/Review.swift:154-157`): it skips the new block when the todo already
  has an open block on the target day. Planning must not create a second open
  block for a todo that already has one either.
- **Every write is saved explicitly, and a failure is logged.** A failed save
  either undoes only the call's own changes (as `Todo.capture` does with
  `context.delete`) or stays pending in memory (as Today and Backlog do).
  Planning code never calls `context.rollback()`, which would discard other
  unsaved changes in the shared context. `DayReview.finish` is the one
  exception: it rolls back because it's a whole-day transaction. Since
  2026-12-17 (#163) it saves what other screens left pending first, so it
  takes back only its own changes (`docs/plans/review-lifecycle.md`, D4).
- **SwiftData / CloudKit rules** (model headers). This slice changes no schema:
  it inserts `Block`s and sets `Todo.estimateMinutes`, and both already exist.
  CloudKit can duplicate rows, so lookups don't assume unique UUIDs.
- **The remove-debug-seed gate.** `docs/plans/remove-debug-seed.md` greps for a
  bare `Block(` call outside `DebugSeed.swift` and `Review.swift`, so the new
  creation site must live in neither file.
- **Generated project.** Run `xcodegen generate` after adding files. macOS
  `xcodebuild test` needs `CODE_SIGNING_ALLOWED=NO`. `.gstack/pregate.json`
  runs the macOS test build (up to 15 minutes) on any `DailyPlanner/**`
  change, so batch view edits per task.

## Design

### Where Plan Tomorrow lives

`PlanView` stays the evening session. It shows one of two steps:

```
unreviewed = DayReview.unreviewedDays(..., includingToday: true)   // unchanged
showsReview = unreviewed.first != nil && skippedReviewOn != clock.today

showsReview ? ReviewView(day: unreviewed.first, targetDay: clock.tomorrow, ...)
            : PlanTomorrowView(day: clock.tomorrow)
```

- **After review.** When the last day is finished, `PlanTomorrowView` replaces
  the "All reviewed" placeholder. It uses the existing
  `ReviewStyle.dayTransition`, so Finish leads straight into planning. "All
  reviewed" is deleted.
- **Fresh install, or nothing to review.** `unreviewed` is empty, so the tab
  opens on planning. This is the remove-debug-seed gate's empty-store path
  (its gate condition 3).
- **Before review: "Skip to Plan".** *(Proposed, Decision D1.)* `PlanView`
  passes `includingToday: true` at any hour. Without a skip, planning tomorrow
  at 10:00 means first deciding today's blocks that haven't happened yet.
  - Review gets a toolbar button, "Skip to Plan". It sets
    `@State skippedReviewOn = clock.today`.
  - Planning gets a toolbar button, "Review (n)", while days are still
    unreviewed. It clears that state.
  - The skip lasts until midnight **or until the view is recreated**: it's
    `@State`, so a relaunch shows review again. Nothing is written, so the days
    stay unreviewed and come back the next time. (Eng review M1: use
    `@SceneStorage` keyed by the day if "until midnight" must survive a
    relaunch.)
  - **The skip must not discard review work** (eng review O1). `ReviewView`
    owns its draft, Mark as Done marks and un-confirmed times in `@State`
    (`ReviewView.swift:24-30`). Swapping it out of the `ZStack` destroys them,
    so choices made before Finish would be lost on "Skip to Plan" → "Review
    (n)". Keep `ReviewView` mounted but hidden while skipped (or hoist its
    draft into `PlanView`); the spike or T5 picks one.
- **Titles.** The navigation title becomes "Tomorrow", with the date as the
  subtitle ("Tuesday, 3 November"). The title logic keys on `showsReview`
  instead of `unreviewed.first`.

### Target day

- Add `DayClock.tomorrow`: `Calendar.current.date(byAdding: .day, value: 1, to: today)!`.
  It's DST-safe, never `+ 86400`, and lives in Support, where it's tested.
- `PlanView` passes it to `ReviewView.targetDay`, replacing the inline
  expression at `PlanView.swift:34`, and to `PlanTomorrowView`. Review's
  Tomorrow outcome and the planning timeline therefore always land on the same
  day. That consistency is the constraint this slice must honour.
- **The after-midnight TODO stays open.** At 00:30, `tomorrow` is the day after
  the one about to start. That's the same behaviour Review already has. When
  the morning gate is decided, only `DayClock.tomorrow` (or whatever replaces
  it) changes. The subtitle shows the date, so the target is never a surprise.
- **A drop captures its day,** for the async-decode window only. A drop
  still waiting on the estimate prompt when `clock.today` changes is
  discarded, with nothing written (R12, T8). A late decode that reaches
  `plan` with a day that has become today gets nil, because `plan` needs
  `day > today`.

### 1. Layout

`PlanTomorrowView` (new, `Views/PlanTomorrowView.swift`) owns these queries:

- `@Query(Todo.openDescriptor)` for the backlog
- `@Query` for all blocks, filtered in Swift as in `TodayView`
- the hour range from `@AppStorage`

It picks the layout from width, not from the device:

| | Regular width (Mac, iPad full or half screen) | Compact width (iPhone, iPad Slide Over or narrow split) |
| --- | --- | --- |
| Backlog | `PlanBacklogList` in a fixed leading column (`PlanStyle.backlogWidth`, scaled), then a `Divider` | `PlanDrawer`: a custom bottom panel inside the Plan tab |
| Timeline | `CapacityBar` on top, `DayTimeline` below, filling the rest | `DayTimeline` full screen, with `CapacityBar` in a top `safeAreaInset` |

On iOS the choice keys on `@Environment(\.horizontalSizeClass) == .compact`.
On macOS it's always two-pane (`#if os(macOS)`).

**`PlanBacklogList`.** A `List` over `Todo.backlog(from: openTodos, today: clock.today)`.

- Its rows reuse `BacklogRow`, which is `private` at `BacklogView.swift:128`.
  Make it internal (or move it to its own file) so both lists draw the same
  row.
- Rows are not `NavigationLink`s (Decision D9). Each row is a drag source
  (see 2), and it has an "Add to Tomorrow" accessibility action and context
  menu (see "Non-drag path").
- The empty state is `ContentUnavailableView("Backlog Empty", systemImage: "tray")`,
  with the description "Capture tasks in the Backlog tab."

**iPhone drawer: a custom panel, not a `.sheet`.** *(Spike S4/S5 confirms it,
Decision D4.)*

| | System `.sheet` + detents + `presentationBackgroundInteraction` | Custom panel in the Plan view's own hierarchy |
| --- | --- | --- |
| Tab bar | A sheet presented from inside a tab is expected to cover the tab bar at every detent, and it can't stay up across a tab switch (unverified, S5) | Sits above the tab bar, and switching tabs just works |
| Drop onto the timeline behind it | Crosses a presentation boundary (unverified, S5) | Same window, same hierarchy: the ordinary case |
| Estimate prompt after a drop | A second presentation from underneath an already presented sheet | An ordinary `.sheet` from `PlanTomorrowView` |
| Cost | Little code, native look | About 100 lines: a handle, three heights, snapping |

`PlanDrawer` (`Views/PlanDrawer.swift`, iOS only):

- **Placement.** An overlay at `.bottom` of the timeline pane, with
  `.regularMaterial` or glass (`PlanStyle`).
- **Header.** A grabber plus "Backlog · 5 tasks". The header is the only drag
  handle. The `List` inside scrolls on its own, which avoids a pan conflict
  with the rows' drag lift.
- **Heights.** `peek` (header only), `medium` (about 45% of the pane) and
  `large` (up to just under the capacity bar). On release the drawer snaps to
  the height `DrawerSnap.resting(...)` picks from the translation and the
  predicted end translation. That function lives in Support and is tested.
- **Starting height.** `medium`, or `peek` when the backlog is empty.
- **During a drag.** When a row's drag begins (the `onDrag` closure, see 2),
  the drawer animates to `peek` so the timeline is visible. After a commit, or
  when the estimate prompt closes, it returns to the height it had. A drag
  cancelled outside the timeline reports nothing, so the drawer stays at
  `peek` until it's pulled up. That's accepted.
- **Timeline padding.** The timeline gets `.safeAreaPadding(.bottom, peekHeight)`,
  so its last hour can scroll clear of the peeking drawer.
- **Accessibility.** The header is a button that toggles `peek`/`medium`, with
  a label and an "expanded/collapsed" value.

### 2. Drag a task onto the timeline

**Payload: `PlanDragItem`** (`Support/PlanDragItem.swift`, new). *(Spike S3,
Decision D3.)*

```swift
nonisolated struct PlanDragItem: Transferable, Equatable, Sendable {
    let todoID: UUID
    /// Parses a dragged string; nil unless it's a UUID.
    init?(string: String)
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: \.todoID.uuidString, importing: { string in
            guard let item = PlanDragItem(string: string) else { throw CocoaError(.coderReadCorrupt) }
            return item
        })
        .visibility(.ownProcess)
    }
}
```

- It's a UUID behind a `String` proxy, and the proxy is visible only to this
  process. Plain text exports as `.utf8PlainText`; S3 pins the exact type.
- That means no custom `UTType`. A custom type would need an exported-type
  declaration, which `GENERATE_INFOPLIST_FILE` alone can't provide. It would
  mean adding `info:` to `project.yml`.
- Foreign text dropped from another app (Mac, iPad) fails to parse, or names
  no todo in the backlog, and is ignored.

**Source: `onDrag(_:preview:)` on each `PlanBacklogList` row** (iOS 15 /
macOS 12).

- The closure calls `dragState.begin(todo)`, then returns
  `NSItemProvider` with `provider.register(PlanDragItem(todoID: todo.id))`.
- `PlanDragState` is a small `@Observable` owned by `PlanTomorrowView`. It
  holds the title and estimate of the task being dragged.
- The closure is the explicit "drag began" hook, used for two things:
  - collapsing the drawer
  - sizing the hover ghost (macOS's call timing is spike S7)
- The preview is the row (title and estimate) as a small card. Its size comes
  from `PlanStyle`.
- `.draggable(PlanDragItem)` is the fallback if the hook proves unreliable.
  The timeline then shows only the time pill, with no sized ghost.

**Destination: a `DropDelegate` inside `DayTimeline`** (iOS 13.4 / macOS 10.15).

- `DayTimeline` gains one optional input:
  `var drop: TimelineDrop? = nil`. `TodayView` doesn't pass it, so Today
  behaves exactly as before.

  ```swift
  struct TimelineDrop {
      /// Title and length for the hover ghost; nil = pill only.
      var hover: (title: String, minutes: Int)?
      /// The slot a drop is waiting on (estimate prompt open), drawn as a ghost.
      var pending: (title: String, start: Int, minutes: Int)?
      /// Decoded payload, the unsnapped drop minute and the day shown when
      /// the drop happened (captured before decoding), on the main actor.
      var perform: (UUID, Double, Date) -> Void
  }
  ```

- `TimelineContent` attaches `.onDrop(of: [.plainText], delegate:)` on the same
  view as `.coordinateSpace(.named("timeline"))`, before the vertical padding.
  `DropInfo.location.y` is then a y in timeline space, with no scroll-offset
  math (spike S1 confirms on both platforms).
- **`dropUpdated`** stores `hoverMinute = geometry.minute(forY: location.y)` in
  `@State` and returns `DropProposal(operation: .move)`.
- **`dropExited`** clears `hoverMinute`.
- **`validateDrop`** requires `info.hasItemsConforming(to: [.plainText])`.
- **`performDrop`** captures the minute **and the displayed day** (the
  timeline's `day`, before any async work; eng review O3), returns `true`, and
  then calls `provider.loadTransferable(type: PlanDragItem.self)`.
  `perform` takes that day too: `(UUID, Double, Date)`. That call is async, so
  it hops to the main actor and calls `perform(todoID, minute)`. A decode that
  arrives after the state changed is fine, because the model guard
  re-validates (see "Commit").
- **Drops over existing blocks.** Block content has its own gestures: a
  `UILongPressGestureRecognizer` on iOS, a `DragGesture` on the Mac. A drop
  over a block must still reach the parent delegate (spike S2), because
  overlaps are allowed.
- **Hover feedback** reuses the block-drag visuals:
  - `HourGrid`'s `dragMinute` and `DragPill` take `preview?.movingEdge ?? hoverStart`
    (`DayTimeline.swift:210,252`).
  - A new `TodoGhost` draws a dashed, translucent block at full width with the
    task's title and length. Its length is `hover.minutes`, or
    `PlanStyle.unknownEstimateGhostMinutes` (30) when the task has no
    estimate.
  - `BlockGhost` takes a `Block`, so it isn't reused.
  - `pending` draws the same ghost while the estimate prompt is open.
- **Feedback.** Haptics reuse the drop feedback on iOS. On the Mac,
  `DropProposal(.move)` gives the standard cursor.

**Drop point → start minute** (Support, tested):

- `TimelineGeometry.minute(forY:) -> Double` = `Double(hours.startMinute) + minutes(forHeight: y)`.
  It's the inverse of `y(forMinute:)`.
- `BlockDrag.placedStart(atMinute:minutes:bounds:) -> Int` returns the nearest
  grid line (`TimeGrid.snapped`). It's clamped so the whole block fits
  `bounds`, which is capped at `0..<1440`. It reuses the private
  `clampedStart`. `movedStart` can't be reused, because it no-ops on a zero
  delta and needs an origin.
- `bounds` = the drawn hour range (`geometry.hours`), widened around
  tomorrow's blocks as in `TodayView`. A drop can't land where nothing is
  drawn, and it never re-widens the range.
- Rule: **the block starts at the 15-minute line nearest the pointer**, which
  is the line the pill shows.
  - While hovering with an unknown length, the clamp uses the ghost length.
  - At commit the clamp re-runs with the real length. For example, a 2h task
    dropped at 23:30 with a 06–24 range starts at 22:00, and the pending ghost
    shows 22:00 before the commit.

**Which tasks can be dropped.** Exactly the tasks in the backlog.

- `Todo.isPlannable(today:)` = `isOpen && !hasOpenBlock(onOrAfter: today)`.
  That's the same predicate `Todo.backlog(from:today:)` filters on (refactor
  `backlog` to call it).
- A planned task leaves the list as soon as `@Query` delivers the new block,
  so it **can't be dropped twice**.
- A task that already has a Tomorrow block from review is not in the backlog
  (it has an open block on or after today). It's never offered. Its block is
  already on tomorrow's timeline, where it can be moved.
- A task whose only open block is on a past, unreviewed day *is* in the
  backlog, and can be planned. That matches the backlog's definition. The old
  block still shows up in that day's review.

**Commit** (`Models/Plan.swift`, new; outside `Review.swift` and
`DebugSeed.swift` for the seed gate):

```swift
extension Todo {
    func isPlannable(today: Date) -> Bool

    /// Plans this todo on `day` as a block of `minutes` (the length the view
    /// resolved and placed with). Sets the estimate to `minutes` only if the
    /// todo has none. Returns nil and changes nothing when the todo isn't
    /// plannable on `today`, `day` isn't after `today` (the same "after
    /// today" rule as `removeFromPlan`; a morning-gate decision that lets
    /// Plan target today would relax both), `minutes` isn't positive,
    /// or the block wouldn't fit 0..<1440. Saves; on failure undoes exactly
    /// its own changes (takes the block out of `blocks`, deletes it, and
    /// clears the estimate only if `plan` set it) and rethrows. Never calls
    /// `context.rollback()`: that would discard other unsaved changes in the
    /// shared context, such as a Today tick or a backlog reorder
    /// (`BacklogView.swift:106-107`).
    @discardableResult
    func plan(on day: Date, startMinute: Int, minutes: Int, today: Date, in context: ModelContext) throws -> Block?
}
```

- **One duration for placement and persistence** (eng review O4). The view
  resolves the length once, at confirmation: the estimate if the todo had one
  when the drop was handled, otherwise the prompt's answer. It clamps the
  start with that length and passes it to `plan` as `minutes`, which becomes
  `plannedMinutes` as given. `plan` sets `estimateMinutes` only if it's still
  nil, so an estimate set from another window while the prompt was open is
  kept, and the block still matches the slot the ghost showed. (Changes the
  signature's doc: `minutes` is the block length and is always passed.)
- The re-check at commit time is the duplicate guard for these cases:
  - a stale drop
  - a second window on the Mac
  - a sync change while the prompt was open
  - a decode that arrived late

  It mirrors `alreadyPlanned` in `Review.swift:154`.
- `PlanTomorrowView.handleDrop(todoID, minute)` resolves the todo as
  `backlog.first { $0.id == todoID }`. Taking the first match tolerates
  CloudKit duplicates. If there's no match, the drop is ignored. If the todo
  has an estimate, the view computes the start and commits. Otherwise it sets
  `pendingDrop` (see 3).
- Saving and logging go through a commit helper shared with Today (see
  "Reusing `DayTimeline`").

**Non-drag path** *(Decision D11)*. Each `PlanBacklogList` row gets:

- an accessibility action, "Add to Tomorrow"
- on the Mac (and, if S4 shows no conflict, on iOS), a context-menu item with
  the same name

It places the block with `BlockDrag.appendedStart(after:minutes:bounds:)`: the
first grid line at or after the latest end among tomorrow's timed blocks, or
the range start if there are none, clamped to fit. Then it runs the same
estimate prompt and commit. VoiceOver users then fine-tune the block with the
block-drag adjustable actions. This also serves as the iPhone fallback if
dragging out of the drawer fails.

### Drop flow

```
 PlanBacklogList row                              DayTimeline(day: tomorrow, drop: TimelineDrop)
 ───────────────────                              ─────────────────────────────────────────────
 onDrag {                                         TimelineContent  .onDrop(of: [.plainText], delegate:)
   dragState.begin(todo)  ──── system drag ────▶    (same view as .coordinateSpace("timeline"))
   provider.register(PlanDragItem)                 dropUpdated(info)
 }                                                   minute = geometry.minute(forY: info.location.y)
   │ iPhone: drawer → peek                           start  = BlockDrag.placedStart(minute, hover len, drawn range)
   │                                                 HourGrid highlight · DragPill(start) · TodoGhost
   │                                               dropExited → clear hover
   │                                               performDrop → keep raw minute; return true
   │                                                 provider.loadTransferable(PlanDragItem)   (async)
   │                                                        │ main actor
   ▼                                                        ▼
 PlanTomorrowView.handleDrop(todoID, minute, day)   day = timeline's day, captured in performDrop
   todo = backlog.first { $0.id == todoID } ── nil ──▶ ignore (stale, foreign or already planned)
   │
   ├─ has estimate ──▶ start = placedStart(minute, estimate, bounds)
   │                   todo.plan(on: day, startMinute: start, minutes: estimate, today: clock.today)
   │
   └─ no estimate ──▶ pendingDrop = (todo, minute, day)   → timeline draws pending ghost
                      EstimatePrompt sheet
                        ├─ Cancel / swipe down, or clock.today changes (R12) ──▶ nothing written
                        └─ 15m · 30m · 1h · 2h, or Custom + Add (m)
                             start = placedStart(minute, m, bounds)
                             todo.plan(on: day, startMinute: start, minutes: m, today: clock.today)
                                  │  sets estimateMinutes = m if still nil, inserts Block, saves (undoes its own changes on failure)
                                  ▼
 @Query delivers: the task leaves the backlog · the block appears on the timeline · the capacity bar recomputes
```

### 3. Estimate on drop

- **`EstimatePrompt`** (`Views/EstimatePrompt.swift`, new). It shows the task
  title, the question "How long will this take?", the existing
  `EstimatePicker(choice:onChange:)`, and Cancel.
- **Choices** *(Decision D6)*:
  - A preset chip (15m · 30m · 1h · 2h) commits at once, one tap like
    Review's confirm.
  - Custom shows the picker's Stepper (`Estimate.range`, `TimeGrid.step`)
    plus an "Add" button. While the Stepper changes, the pending ghost's
    length follows it.
  - `EstimatePicker` only reports changes, which is what the prompt needs.
- **Presentation** *(Decision D14, settled 2026-11-28)*. The style is chosen
  when the drop happens (`EstimatePromptStyle.resolve`) and kept with the
  waiting drop:
  - **A popover at the drop** for a drag drop on the Mac and a regular-width
    iPad. On the grid it sits above the slot the task was dropped on, fixed at
    the waiting ghost's guessed length so it stays put while Custom grows the
    ghost; on the Anytime strip it sits below the block column. `DayPage`
    passes it to the target as a `DropPrompt` (`TimelineDrop.prompt`,
    `AnytimeDrop.prompt`). No Cancel; the footer shows only for Custom's Add.
  - **A sheet** on iPhone, compact width and for Add to … (the Mac's menu,
    VoiceOver), with Cancel:
    `presentationDetents([.height(PlanStyle.promptHeight), .medium])` on iOS,
    a plain sheet on the Mac.
- **Cancel = no block.** Dismissing the sheet or the popover counts as Cancel:
  a click or tap outside, Esc, VoiceOver's dismiss. So does a popover drop
  whose page leaves the front or moves to another day
  (`EstimatePromptStyle.keepsWaiting`).
- **The estimate is saved on the `Todo`** *(Decision D5)*. The user just
  answered "how long is this task". Leaving it nil would keep the "no
  estimate" marker in the Backlog, ask again the next time this task is
  planned, and leave Review's future accuracy figure without a basis. `plan`
  does it in the same save as the block.

### 4. Capacity bar

`DayCapacity` (`Support/DayCapacity.swift`, new):

```swift
nonisolated struct DayCapacity: Equatable, Sendable {
    let plannedMinutes: Int
    let freeMinutes: Int
    init(planned: [Int], hours: TimelineHours, busy: [Range<Int>] = [])
    var isOver: Bool          // planned > free
    var fraction: Double      // planned / free, 1 when free is 0 and anything is planned
    var label: String         // "6h 30m planned · 9h free", "Nothing planned · 18h free"
    var spokenLabel: String   // "6 hours 30 minutes planned, 9 hours free"
}
```

Definitions *(Decision D7)*:

- **free** = the length of the **Settings hour range**
  (`TimelineHours(start:end:)`, *not* widened around blocks), minus the union
  of `busy` clipped to that range. It's never negative.
  - Using the unwidened range means a stray block at 05:00 doesn't change
    capacity.
  - `busy` is the seam for calendar events. It takes merged, clipped
    wall-clock spans, and callers pass `[]` until EventKit exists. With no
    events, free is the whole range (18h by default).
  - This follows SPEC literally: "Free time is the visible hour range minus
    calendar events". Free does not subtract planned work.
- **planned** = the sum of `max(plannedMinutes, 0)` over
  `Block.committed(on: day, from:)`.
  - That covers blocks on the day with a todo that are open or done, both
    timed and anytime. In practice tomorrow's blocks are open.
  - Overlapping blocks count in full. Two overlapping 1h tasks are 2h of work,
    which is what a capacity check is about. Overlaps are slack, not extra
    time.
  - Anytime blocks count, because they're committed work (Decision D8).
  - Blocks outside the Settings range count toward planned, not toward free.
- **Display.** A one-line label in `subheadline` monospaced digits, plus a
  thin capsule bar filled to `min(fraction, 1)`.
  - Over capacity, the fill uses `PlanStyle.overColor` and the spoken label
    adds ", 1 hour 30 minutes over". The visible label keeps SPEC's format.
  - The label uses `Estimate.short` ("6h 30m"), which is fixed English like
    the chips.
  - The whole bar is one accessibility element.
- **Placement.** It sits above the timeline in both layouts, so it's always
  visible while planning.

### Reusing `DayTimeline` for tomorrow

- `DayTimeline` already documents Plan Tomorrow as a use
  (`DayTimeline.swift:7-8`). With `nowMinute: nil`:
  - there's no now-line and no "missed" style (`isPast` returns false for a
    nil `nowMinute`)
  - there's no "Now" toolbar button
  - the first scroll goes to the first block, or to the top of the day
- `PlanTomorrowView` doesn't need the `TimelineView(.everyMinute)` wrapper.
- **Blocks:** `Block.timeline(on: day, from: allBlocks)`.
- **Hours:** `TimelineHours(start:end:).widened(toFit:)`, as in `TodayView`.
- **Move and resize** work unchanged on tomorrow's open timed blocks. They go
  through `Block.move`/`resize`.
- **Extract the shared commit.** Pull `TodayView.commit(_:animation:_:)`
  (`TodayView.swift:60`) into a small Views helper, for
  example `BlockEditing` with `toggle`/`move`/`resize`/`commit`, taking the
  context, `reduceMotion` and a logger. Today and Plan then save and log the
  same way. Ticking a tomorrow block is not offered, even though SPEC
  doesn't forbid it: ticking completes the todo early (R10, decided in T5).

### Today's empty state *(accepted 2026-11-02, C2)*

- `TodayView.swift:81` currently says "Plan your
  day from the Plan tab.", but Plan only plans tomorrow.
- Proposed copy: "Plan tomorrow from the Plan tab." The first line, "Nothing
  scheduled today", stays.
- The copy ships in PR 2 (T8), not PR 1. PR 1's Plan tab has no backlog pane,
  so the hint would send a new user to a timeline with nothing to drag. If D13
  ends up as a single PR, it doesn't matter which task carries it.

### Style values *(accepted 2026-11-02, C3)*

- Add `Views/PlanStyle.swift`, with the same header-comment convention as
  `TimelineStyle`/`BacklogStyle`: "The visual values of the Plan tab's
  planning step (backlog pane, drawer, drop ghost, estimate prompt and
  capacity bar), kept in one place until DESIGN.md exists (see
  docs/TODOS.md)."
- It holds every new value as a named constant, not an inline literal:
  - widths and heights
  - drawer heights and material
  - ghost dash and opacity
  - capacity fill and over colours
  - prompt height
  - animations
- Timeline-wide values the drop feedback shares, such as the pill and the
  grid highlight, stay in `TimelineStyle`.

### Data and model changes

No schema change. New and changed API:

| Where | Change |
| --- | --- |
| `Support/DayClock.swift` | `var tomorrow: Date`, through a static `day(after:calendar:)` |
| `Support/TimelineGeometry.swift` | `func minute(forY:) -> Double` |
| `Support/BlockDrag.swift` | `placedStart(atMinute:minutes:bounds:)`, `appendedStart(after:minutes:bounds:)` |
| `Support/DayCapacity.swift` (new) | `DayCapacity` |
| `Support/PlanDragItem.swift` (new) | `PlanDragItem` (`Transferable`) |
| `Support/DrawerSnap.swift` (new) | Resting height from translation and predicted end (iOS drawer) |
| `Models/Plan.swift` (new) | `Todo.isPlannable(today:)`, `Todo.plan(on:startMinute:minutes:today:in:)`, `Block.committed(on:from:)`, `Block.removeFromPlan(today:in:)` (D15) |
| `Models/Todo.swift` | `backlog(from:today:)` filters with `isPlannable(today:)` |
| `Models/Review.swift` | D16: a Done that flips an open block of a still-open todo deletes the todo's open blocks on days after today |

### Files

| File | Change |
| --- | --- |
| `Views/PlanView.swift` | Review or planning by `showsReview`; "Skip to Plan" / "Review (n)"; `clock.tomorrow`; title and subtitle; delete "All reviewed"; previews for empty store, after review, and skipped |
| `Views/PlanTomorrowView.swift` (new) | Queries, layout switch, capacity, drop handling, pending drop, estimate sheet, previews (regular, compact, empty backlog, over capacity, dark, accessibility3) |
| `Views/PlanBacklogList.swift` (new) | Draggable rows, "Add to Tomorrow", empty state |
| `Views/PlanDrawer.swift` (new, iOS) | Custom bottom drawer |
| `Views/EstimatePrompt.swift` (new) | Prompt around `EstimatePicker` |
| `Views/CapacityBar.swift` (new) | Label and bar from `DayCapacity` |
| `Views/PlanStyle.swift` (new) | Style constants |
| `Views/DayTimeline.swift` | `drop: TimelineDrop?`, drop delegate, hover and pending ghost, pill from hover; optional `removal: BlockRemoval?` (D15) and `onToggle` (R10) inputs |
| `Views/BlockView.swift` | Remove action and no checkbox without `onToggle` (T5) |
| `Views/BacklogView.swift` | `BacklogRow` made internal (or moved out) |
| `Views/TodayView.swift` | Shared commit helper; empty-state copy (C2) |
| `Views/BlockEditing.swift` (new) | Shared toggle/move/resize/remove save-and-log |
| `DailyPlannerTests/PlanTests.swift` (new), `DayCapacityTests.swift` (new), `DrawerSnapTests.swift` (new), `BlockDragTests.swift`, `TimelineTests.swift`, `DayClockTests.swift`, `DerivedStateTests.swift`, `ReviewTests.swift` (D16) | See Tests |
| `docs/TODOS.md` | Tick the four items; add follow-ups |

### APIs and availability

Checked in the `MacOSX26.2.sdk` and `iPhoneOS26.2.sdk` swiftinterfaces
(SwiftUI, SwiftUICore, CoreTransferable):

| API | Min OS | Note |
| --- | --- | --- |
| `View.onDrag(_:preview:)` | iOS 15 / macOS 12 | The source; its closure is the drag-start hook |
| `NSItemProvider.register(_: Transferable)`, `loadTransferable(type:completionHandler:)` | iOS 16 / macOS 13 | Payload in and out; the completion handler is `@Sendable`, so hop to the main actor |
| `ProxyRepresentation(exporting:importing:)`, `TransferRepresentation.visibility(_:)`, `.ownProcess` | iOS 16 / macOS 13 | `.team` is unavailable on macOS; not used |
| `DropDelegate` (`validateDrop`, `dropEntered`, `dropUpdated`, `dropExited`, `performDrop`), `DropInfo.location` | iOS 13.4 / macOS 10.15 | The destination with a live location |
| `View.onDrop(of: [UTType], delegate:)`, `DropInfo.itemProviders(for: [UTType])`, `DropInfo.hasItemsConforming(to: [UTType])` | iOS 14 / macOS 11 | The `UTType` overloads |
| `View.draggable(_:preview:)`, `dropDestination(for:action:isTargeted:)` | iOS 16 / macOS 13 | Fallbacks only. The location arrives only on drop, and hover is a Bool. Marked "deprecated: 100000" (to be deprecated), so no warning |
| `dropDestination(for:isEnabled:action:)` with `DropSession`, `onDropSessionUpdated`, `onDragSessionUpdated`, `dragContainer` | iOS 26 / **macOS 26** (`onDrop/DragSessionUpdated`: iOS unavailable) | **Off-limits** |
| `presentationDetents(_:)` | iOS 16 / macOS 13 | Estimate prompt |
| `presentationBackgroundInteraction(_:)` | iOS 16.4 / macOS 13.3 | Only in spike S5, the sheet alternative |
| `popover(isPresented:attachmentAnchor:arrowEdge:content:)` | iOS 13 / macOS 10.15 | In use: the estimate prompt at the drop slot (D14) |
| `EnvironmentValues.horizontalSizeClass` | iOS 13 / macOS 10.15 (back-deployed before macOS 14) | Read on iOS only; the Mac is always two-pane |
| `safeAreaPadding(_:_:)` | iOS 17 / macOS 14 (SwiftUICore) | iOS drawer only |
| `accessibilityAction(named:_:)`, `contextMenu` | iOS 13 / macOS 10.15 | Non-drag path |

Unverified by SDK reading, and covered by the spike:

- the coordinate space `DropInfo.location` uses
- whether a sheet covers the tab bar
- the `onDrag` closure's timing on macOS
- the exact UTType the `String` proxy exports
- whether system drags auto-scroll the timeline

## Tests

`DayClockTests`
- `tomorrow` is the next calendar day, and it follows `refresh()` across
  midnight.
- `DayClock.day(after:calendar:)` (added in the /ship review: a static pure
  function, which `tomorrow` calls with `Calendar.current`), given a fixed
  Europe/Berlin calendar, as `TimelineTests.swift:117` builds one:
  - 28 March 2026 → 29 March.
  - 29 March (the 23-hour DST day) → the start of 30 March. This is the case
    that catches `+ 86400`, which would give 30 March 01:00. The 28 → 29 step
    is a full 24 hours and can't, and with `Calendar.current` the test would
    only mean something on a machine in a European time zone.

`TimelineTests`
- `minute(forY:)` inverts `y(forMinute:)` at 60 points per hour and at a scaled
  value. A negative y gives a minute before the range start, unclamped.

`BlockDragTests`
- `placedStart`: 9:07 → 9:00 and 9:08 → 9:15.
- `placedStart`: clamps at the range start.
- `placedStart`: a 2h block at 23:30 in 6–24 → 22:00.
- `placedStart`: a block longer than the range → the lower bound.
- `placedStart`: bounds capped to `0..<1440`.
- `placedStart`: a corrupt duration of 0 still counts as one minute.
- `appendedStart`: no spans → the lower bound.
- `appendedStart`: the latest end is 10:40 → 10:45.
- `appendedStart`: the latest end is on a grid line → that line.
- `appendedStart`: no room left → clamped to `upper − minutes`.

`PlanTests` (new; uses the `Store` helper)
- `isPlannable(today:)` agrees with `Todo.backlog` membership in every case:
  - open with no blocks: yes
  - open block today or tomorrow: no
  - only a past open block: yes
  - completed or cancelled: no
- `plan` with an estimate:
  - creates one block on `day` with the given start, and `plannedMinutes` =
    the estimate
  - doesn't change the estimate
  - the todo leaves `Todo.backlog`
- `plan` without an estimate and with `minutes`: the block length is
  `minutes`, and `estimateMinutes` is set.
- `plan` on a todo whose estimate changed after the drop (estimate 2h, passed
  `minutes` 30): the block is 30 minutes and the 2h estimate is kept (O4).
- `plan` again on the same day returns nil, so there's no duplicate.
- `plan` returns nil when the todo already has a Tomorrow block created by
  `DayReview.finish` (Review interop).
- `plan` returns nil for a past `day`, for `day == today` (writes nothing:
  the late-decode-after-midnight case), and for a start that doesn't fit
  `0..<1440`. None of them changes the estimate.
- `plan` rejects a non-positive `minutes`.
- `plan`, then the old block's review (R9, D16): a todo whose only open block
  was on a past unreviewed day is planned for tomorrow, and `DayReview.finish`
  marks the old block Done. The todo is completed, it has no open block left
  on tomorrow, and `Block.committed(on: tomorrow)` no longer includes it.
  Because `DayCapacity` takes the committed minutes, its tests (T4) need no
  separate case.
- **Plan, save fails** (a suite on `ReadOnlyStore`, like `CaptureTests`'
  "Capture, save fails"):
  - `plan` on a todo with no estimate throws. Afterwards (call
    `processPendingChanges()` before refetching) no block remains,
    `estimateMinutes` is nil again, and the todo is still in `Todo.backlog`.
  - `plan` on a todo with an estimate throws and leaves the estimate
    unchanged.
  - No rollback: seed a second todo with a block, tick that block
    (`markDone`), then call a failed `plan` on the first todo. `plan`
    throws, and `otherBlock.outcome == .done` still holds. This fails under
    `rollback()` and passes under a selective undo. Tick a different todo's
    block, because ticking the planned todo's own block completes it, and
    `plan` then returns nil without saving.
  - `ReadOnlyStore` has no `now`/`day`/`todo(...)` helpers (those are on
    `Store`), so seed the todos and blocks in its seed closure and take
    dates from local constants.
- `Block.committed(on:from:)`:
  - includes timed and anytime blocks that are open or done
  - excludes moved, backlog and dropped blocks, blocks without a todo, and
    other days

`DayCapacityTests`
- No blocks → "Nothing planned · 18h free".
- 390 planned minutes with busy spans totalling 9h in 6–24 →
  "6h 30m planned · 9h free".
- Overlapping planned blocks count in full.
- Overlapping busy spans are merged, partly outside spans are clipped, and
  spans entirely outside are ignored.
- Free is floored at 0.
- `isOver` and `fraction`, including free = 0.
- The range is the unwidened Settings range.
- `spokenLabel`, including the "over" suffix.

`PlanDragItemTests` (small; can live in `PlanTests`)
- `init?(string:)` accepts a `uuidString` and rejects other text.

`DrawerSnapTests`
- A small drag returns to the current height.
- Crossing half the distance moves one height.
- A fast flick, by predicted end, can skip a height.
- The result is clamped to `peek` and `large`.

## Manual verification

Run on the iOS 26 simulator (iPhone and iPad), the Mac, and, where noted, an
iPhone:

- **Empty store** (remove-debug-seed gate condition 3), on the iOS simulator
  and the Mac:
  1. Capture a task.
  2. Open Plan: it should go straight to planning, with no review.
  3. Drag the task onto the timeline.
  4. Answer the estimate prompt.
  5. Relaunch: the block should still be on tomorrow.
- **Review into planning.** With a seeded or real day to review, Finish the
  last day: planning should replace review with the day transition. Check that
  "Skip to Plan" and "Review (n)" switch between the two, and that the skip
  resets at midnight (preview clock or a time change).
- **Drop placement.**
  - The pill and ghost follow the pointer in 15-minute steps.
  - The block lands where the pill showed.
  - A drop over an existing block works (S2).
  - A 2h task dropped at 23:30 lands at 22:00.
  - Foreign text dropped from another app (Mac, iPad) does nothing.
- **Estimate prompt.**
  - A preset tap commits.
  - Custom + Add commits, and the ghost follows the stepper.
  - Cancel and swipe-down write nothing.
  - The Backlog tab shows the new estimate, and the "no estimate" marker is
    gone.
- **Backlog list.**
  - A planned task disappears from the pane.
  - A task with a Tomorrow block from review is not listed.
  - "Add to Tomorrow" (VoiceOver action, and the Mac context menu) appends
    after the last block.
- **Capacity bar.** It updates on drop, move, resize and review. It turns to
  the over colour past the free time, and VoiceOver reads it as one element.
- **Tomorrow's timeline.** Blocks move and resize as on Today. There's no
  now-line, no missed style and no "Now" button.
- **iPhone drawer.**
  - The drawer snaps between heights.
  - Its list scrolls.
  - A long press lifts a row, the drawer drops to peek, and the drop lands.
  - The tab bar stays usable.
  - Re-check on a physical iPhone, as in block-drag R8.
- **iPad.** Full screen is two-pane. Slide Over or a narrow split switches to
  the drawer.
- **Previews.** Light, dark, xxxLarge and accessibility3 for
  `PlanTomorrowView` and `PlanView`.

## Risks

- **R1: Dragging out of a `List` inside the drawer on iOS.** The row's
  long-press lift can fight the list's scroll or the drawer's handle. The
  handle-only drawer gesture limits this. Spike S4 checks it, with the non-drag
  "Add to Tomorrow" path, and a tap-to-place mode as the last resort.
- **R2: `DropInfo.location` may not be in the modified view's local space** on
  one platform. If so, the placement is off by the scroll offset or the inset.
  S1 measures it against the pill on both platforms. The fallback is to
  convert through a `GeometryReader` frame in the `"timeline"` space.
- **R3: `onDrag`'s closure timing.** If macOS calls it on mouse-down or more
  than once, the hover ghost could show stale data. The drawer collapse is
  iOS-only, so it's unaffected. S7 checks. If it misbehaves, show the pill
  only, with no sized ghost.
- **R4: No auto-scroll during a system drag** (likely). Only the visible part
  of the timeline is reachable in one drag. Mitigations: the drawer collapses,
  and a dropped block can be moved further with block drag. Follow-up TODO,
  like block-drag D8.
- **R5: The async decode lands after the state changed.** Examples: midnight,
  sync, or the task planned from another window. `plan` re-validates
  (including `day > today`), and a drop pending on the estimate prompt is
  discarded at midnight (R12).
- **R6: Tomorrow's anytime blocks are invisible.** Review's Tomorrow outcome
  copies `startMinute: nil` from an anytime block. The result is neither in
  the backlog nor drawn on the timeline. It counts in "planned" (D8), so the
  bar is the only place it shows until the anytime strip ships.
- **R7: Merge conflicts with the block-drag branch** in `DayTimeline.swift`
  and `TodayView.swift`. T0 removes them by building on that branch after it
  lands. Moot since #14 merged (2026-11-02).
- **R8: Pregate cost.** Every `DailyPlanner/**` commit triggers a macOS test
  build of up to 15 minutes, so batch view edits per task.

R9–R13 come from the /ship red-team pass (2026-11-02). They are medium
confidence: confirm each against the code before acting on it.

- **R9: Two open blocks, then Review's Done.** A task whose only open block
  is on a past unreviewed day can be planned (see "2. Drag a task onto the
  timeline"), so it has two open blocks. In review, Done marks the old block
  done, which also completes the todo (`Block.markDone`, `Block.swift:81-85`).
  Only Drop closes a todo's other open blocks (`DayReview.finish`). The
  completed todo keeps an open block on tomorrow, which is still drawn and
  counted in capacity. With "Skip to Plan" (D1) this is the usual path.
  Decided as D16 (T3): a Review Done that flips an open block of a todo
  that was still open before the tick (the tick is what finishes the task)
  deletes the todo's open blocks on days after today. If another block had
  already completed the todo, nothing is deleted. Excluding such todos
  from `isPlannable` was rejected, because it would change `Todo.backlog` and
  the Backlog tab.
- **R10: Ticking a tomorrow block.** "Ticking a tomorrow block is allowed"
  (see "Reusing `DayTimeline` for tomorrow"), but `markDone` completes the
  todo, so a stray tap removes it from the backlog. D15's "Remove from
  Tomorrow" deletes only open blocks, so the done block can't be removed
  until it's unticked. Decided (T5): `DayTimeline` gets an optional
  `onToggle`, like the removal input, and Plan passes none for days after today, so
  tomorrow's blocks have no checkbox.
- **R11: Tomorrow's anytime blocks are stuck, not just invisible** (extends
  R6). They are not in the backlog, the pane or the timeline, and "Remove
  from Tomorrow" acts only on drawn blocks. Until the anytime strip ships,
  list them under the capacity bar with the remove action, or record the
  limbo state as a T11 follow-up.
- **R12: Midnight while planning.** A pending drop commits to the day it was
  made on, which after midnight is today: the block lands on Today while the
  tab shows the new tomorrow. At the same moment, the just-planned blocks
  become today's open blocks, so Review can take over the Plan tab mid-session
  (`unreviewedDays(includingToday: true)`). Decided (T8): a pending drop is
  discarded, with nothing written, when `clock.today` changes. Still open:
  what the tab shows when planned blocks roll into today. `plan` returning nil
  for five reasons also leaves the view unable to say why a drop didn't land.
- **R13: Drop payload trust.** The timeline accepts any `.plainText` drag
  and proposes `.move`, so a text selection from another app can pass
  validation and `performDrop` can report success before the decode fails.
  A pane row dragged onto a `TextField` (quick entry, task detail) inserts
  the raw UUID. `PlanDragState` isn't cleared on a cancelled drag. Spike S3b
  checks this and decides the fix. `performDrop` can't wait for the async
  decode, and the drop design proposes `.move`, so neither can screen the
  payload. What can: a private UTType checked in `validateDrop` with
  `hasItemsConforming(to:)`, which needs an exported type declaration
  (Info.plist through `project.yml`, the D3 cost). Clearing the drag state
  on `dropExited` is cheap either way.
  - Status (2026-11-13): fixed by a private exported type,
    `UTType.planDragItem`, so the payload is no longer text and the timeline
    takes only that type. See `docs/plans/quick-entry-keyboard.md` (D8).
  - Status (2026-12-23): a second Mac window takes the drag too (#129), so
    the 2026-11-05 note above no longer holds. What's being dragged is shared
    (`PlanDragSession`), every end names its drag, and each window tidies up
    only after the one it began (`WindowDrag`). An Anytime row dropped on
    another window's day moves its block there (`Block.moveAnytime`). A drag
    cancelled on macOS 15 to 25, which the system doesn't report, is cleared
    by the next click on any window's Timeline or by the next drag.

## PR breakdown

- **T1 spike** runs first, on a throwaway branch that is not merged. It
  answers the drag questions before any view code is written.
- **PR 1: "Plan tomorrow: timeline and capacity" (T2–T5)**, low risk.
  - It lands `DayClock.tomorrow`, the model and capacity logic, the
    review → planning flow (with the skip, if D1 is accepted), and tomorrow's
    timeline with move and resize.
  - It also lands the capacity bar. The Today copy waits for PR 2 (C2).
  - The timeline already shows review's Tomorrow blocks.
  - In this PR the backlog column is absent, and planning shows the timeline
    alone. That's a coherent increment, not a stub.
  - Tick item 4 in this PR (subject to D10).
  - *(2026-11-02)* PR 1 also carries T6: the drop math, payload and drawer
    snapping landed as tested pure logic with no caller yet, so it shipped
    with T2–T5 instead of waiting for PR 2.
- **PR 2: "Plan tomorrow: drag from the backlog" (T7–T12)**, where the spike
  risk lives.
  - It adds the `DayTimeline` drop input, two-pane layout, drawer, estimate
    prompt and non-drag path, on top of T6's payload and drop math.
  - Tick items 1–3, then do the T12 seed removal (C1).

If the spike passes cleanly and the user prefers fewer PRs, both PRs can be one
PR with the same commit order.

## Tasks

- [x] **T0 (gate)** Block drag merged to `main`, and this branch rebased onto
  it. *Met 2026-11-02: #14 merged, and this branch merged `main` @ 281a511
  (a merge, not a rebase). The verify grep passes, and so does the macOS
  suite (203 tests).*
  - Files: none.
  - Verify: on `main`, `test -f DailyPlanner/Support/BlockDrag.swift && grep -q 'func move(toStartMinute' DailyPlanner/Models/Block.swift && grep -q 'onMove' DailyPlanner/Views/DayTimeline.swift`.
    Then `xcodegen generate && xcodebuild test -scheme DailyPlanner -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
    passes.
- [x] **T1 (spike, throwaway)** System drag and drop questions. Not merged.
  - Files: a scratch branch only (`DayTimeline.swift`, a scratch Plan view).
  - Verify: write a verdict for each item into this task:
    - **S1.** On the macOS 15 Mac and the iOS 26 simulator,
      `DropInfo.location.y` from a delegate on `TimelineContent` (next to
      `.coordinateSpace("timeline")`) equals `geometry.y(forMinute:)` at
      several scroll offsets.
    - **S2.** A drop over an existing block (iOS recognizer, Mac
      `DragGesture`) reaches the delegate.
    - **S3.** `onDrag` + `register(PlanDragItem)` → `loadTransferable`
      decodes in-process on both platforms with `.ownProcess`, and the
      exported type is recorded. Foreign plain text is rejected.
    - **S3b.** On both platforms, drop a pane row onto a `TextField`, and drop
      foreign text (from Notes or TextEdit) onto the timeline. Does the field
      take the UUID, and does the source app delete the dragged text (R13)?
    - **S4.** iPhone simulator: a custom bottom drawer with a `List`. A long
      press lifts a row, the list still scrolls, collapsing the drawer in the
      `onDrag` closure doesn't cancel the drag, the drop lands on the timeline
      above, and the tab bar stays.
    - **S5.** Comparison: a `.sheet` with detents and
      `presentationBackgroundInteraction(.enabled(upThrough: .medium))`. Does
      it cover the tab bar, and does a drop reach the presenter?
    - **S6.** Does a hovering system drag auto-scroll the timeline near the
      edges?
    - **S7.** When does the `onDrag` closure run on macOS, and how often?
  - Fallbacks:
    - S1/S2 fail → `dropDestination(for:action:isTargeted:)`, with a targeted
      highlight and no live pill.
    - S3 fails → `.draggable` + `dropDestination`.
    - S4 fails → keep the custom drawer, with "Add to Tomorrow" plus a
      tap-to-place mode instead of dragging on iPhone.
  - **Verdicts (2026-11-02).** Run on local branch `spike/plan-tomorrow-dnd`
    (7309b40, never pushed or merged): a scratch Plan screen over an
    in-memory store, with the drop delegate on `TimelineContent` exactly as
    planned, plus a throwaway XCUITest target that drives the drags. iOS:
    iPhone 17 Pro Max simulator (compact layout, custom drawer) and iPad Pro
    13" simulator (two-pane), iOS 26.2. Mac: run by hand by the user, who
    reported S1, S2 and S6; S3's TextEdit check and S7 weren't reported, so
    they're marked "Mac: not checked".
    - **How to drive it.** The simulator tool's synthetic touches start a
      system drag but lose it after a frame or two. XCUITest's
      `press(forDuration:thenDragTo:withVelocity:thenHoldForDuration:)` drives
      it reliably, so every iOS verdict comes from that.
    - **New finding, affects T7: the drop target needs
      `.contentShape(Rectangle())`.** Without it only hit-testable content
      accepts the drop: the blocks, the labels and the hairline hour lines.
      The delegate flaps between entered and exited, and a release over empty
      grid gives `dropExited` with no `performDrop`, so nothing is created. Put
      `.contentShape(Rectangle())` right before `.onDrop`. After that every
      drop landed.
    - **S1: passes on iOS.** `DropInfo.location` is in the modified view's
      own space, which is scroll-content space. At scroll offsets 85 and 275,
      location.y plus the view's global minY equals the finger's screen y
      exactly (402.0 = 402.0). `minute(forY:)` gives the minute under the
      finger, and the block lands on the line the pill showed (13:55 → 14:00,
      17:05 → 17:00). No scroll-offset math, no fallback. One catch for T7:
      the 12 pt `verticalInset` sits outside the drop view, so a pointer above
      the first hour line or below the last is off-target and that drop is
      lost. Matters with S6 (below). Mac: passes. After scrolling, a drop at
      20:00 gave minute 1200.2, so the location lines up there too.
    - **S2: passes on iOS.** Drops onto the middle of a block (with the
      block's `UILongPressGestureRecognizer`) reach the parent delegate:
      overlapping blocks were created at 10:30 over 10:00–11:00 and at 16:00
      over 15:00–16:30. Mac (`DragGesture`): passes. Three drops onto the
      block "Existing B" all created blocks.
    - **S3: passes on iOS. D3 stands.** `onDrag` + `register(PlanDragItem)` →
      `loadTransferable` decodes in-process with `.visibility(.ownProcess)`.
      The provider's registered type is **`public.utf8-plain-text`**
      (`UTType.utf8PlainText`), which conforms to `.plainText`, so
      `hasItemsConforming(to: [.plainText])` is true. In-process foreign text
      (`NSItemProvider(object: NSString)`) reaches `performDrop`, but
      `loadTransferable(type: PlanDragItem.self)` throws ("Given Transferable
      item does not support import"), so nothing is created. Cross-process
      text from TextEdit: Mac: not checked. `.move` and `.copy` proposals both
      work, so `DropProposal(operation: .move)` stays.
    - **S4: passes on the iPhone simulator, with one constraint. D12 stands.**
      A long press lifts a row, and the drawer's `List` still scrolls. The
      tab bar stays visible and hittable. Collapsing to peek inside the
      `onDrag` closure (animated) doesn't cancel the drag, and the drop lands
      on the timeline above. **The constraint: at peek the `List` must stay
      in the hierarchy, clipped by the drawer's frame.** Removing it
      (`if detent != .peek { List … }`) destroys the drag source, and the drag
      is cancelled every time (no drop, nothing created). T10 must clip, not
      remove. On iPhone, `onDrag` ran once per drag, at lift, and a plain tap
      didn't call it. The physical-iPhone re-check stays in T10.
    - **S5: D4 stands.** A `.sheet` with detents and
      `presentationBackgroundInteraction(.enabled(upThrough: .medium))` covers
      the tab bar: it isn't hittable while the sheet is up. A drop from the
      sheet onto the timeline behind it does reach the presenter's delegate.
      D4 would flip only if both held, so the custom drawer stays.
    - **S6: yes on iOS. This overturns R4's "likely no", not D3, D4 or D12.**
      While a system drag hovers near its top or bottom edge, the timeline's
      `ScrollView` auto-scrolls. Hovering near the top scrolled it to the top
      of the day within the 5 s hold. With the bottom edge exposed, it
      scrolled to the end, at roughly 80–140 pt/s. `DropInfo.location` follows the moving
      content. Two catches:
      - In the drawer layout the scroll view runs under the drawer and the
        tab bar, so its bottom hot zone is hidden. A 5 s hover just above
        the peeking drawer didn't scroll at all. T10: end the timeline's
        scroll view at the drawer's top, rather than using an overlay plus
        `safeAreaPadding`, if bottom auto-scroll is wanted.
      - Auto-scroll at the top can carry the first hour line below the
        pointer and into the inset outside the drop view. The drop then
        exits, and releasing there creates nothing. T7: make the drop area
        cover the vertical insets (subtract `verticalInset` from the
        location) or accept it.

      On iPad (portrait, 6–24) the whole day fits on screen, so nothing could
      scroll and the result there is inconclusive. Mac: partly. A drag
      auto-scrolled the timeline at the bottom edge but not at the top. T11's
      auto-scroll follow-up shrinks to "bottom edge under the iPhone drawer,
      and the top edge on the Mac".
    - **S7: Mac: not checked.** iOS data for the same hook: one call per drag on
      iPhone, but **two calls for one drag on iPad** (1.4 s apart). So
      `PlanDragState.begin` must be idempotent (same todo → no-op), and the
      drawer collapse must tolerate a repeat.
- [x] **T2 (PR 1)** `DayClock.tomorrow`, used for Review's target day. It
  calls a static `DayClock.day(after:calendar:)`, which the DST test drives
  with a fixed Europe/Berlin calendar.
  - Files: `Support/DayClock.swift`, `Views/PlanView.swift`,
    `DailyPlannerTests/DayClockTests.swift`.
  - Verify: the macOS test command, plus the iOS simulator test run. In the
    "Today" preview, Review's Tomorrow still targets 31 October.
- [x] **T3 (PR 1)** Plannable, plan and committed blocks.
  - Files: `Models/Plan.swift` (new), `Models/Todo.swift`,
    `DailyPlannerTests/PlanTests.swift` (new),
    `DailyPlannerTests/DerivedStateTests.swift` (the backlog still passes).
  - Also (D15): `Block.removeFromPlan(today:in:)` in `Models/Plan.swift`
    removes an open block whose day is after `today`: it takes the block out
    of `todo.blocks` (`Todo.hasOpenBlock` reads that array), then
    `context.delete`s it, as `Todo.deleteChecklistItems` does for checklist
    items, and saves. On failure it rethrows with the removal still pending
    in memory, as Today and Backlog leave theirs, and `BlockEditing.remove`
    logs it and returns true, like the other shared edits: the block is out
    of the plan either way. It never calls `context.rollback()` (see
    `plan`). It returns false and changes
    nothing for a past, today or closed block. A later failed
    `DayReview.finish` leaves a pending removal alone (2026-12-17, #163): it
    saves what's pending before its own changes, and changes nothing if that
    fails. Until then its rollback of the shared context brought the block
    back, which was accepted, since it takes two save failures in a row.
    `PlanTests`: it removes only an open future block, and the todo is back in
    `Todo.backlog`. In the save-fails suite, after `processPendingChanges()`
    the todo is back in `Todo.backlog` and another todo's ticked block is
    still done.
  - Also (D16): in `DayReview.finish`, a Done choice that flips an open
    block (`block.isOpen` before `markDone`) of a todo that was still open
    before the tick (`todo.isOpen`: only when this tick is what finishes the
    task) deletes the todo's open blocks on days after `today` (start of
    `now`), the way D15's "Remove from
    Tomorrow" does, so a finished task leaves nothing on tomorrow. The
    deletion runs after the loop, as drops do, so the order of rows doesn't
    matter. Done on a block that was already done (a re-review, or a draft
    prefill) deletes nothing: the task was done before, and a later block is
    deliberate replanning. So does Done on an open block of a todo that
    another block had already completed. Backlog leaves them alone too: the
    tomorrow block is the newer plan.
    Files: `Models/Review.swift`, `DailyPlannerTests/ReviewTests.swift`.
    `ReviewTests`: Done on an open block deletes a later open block of the
    same todo; Done on an already-done block keeps it; Done on an open block
    of an already-completed todo keeps it; Done and Tomorrow on
    two blocks of one todo leave no open block after today; Backlog and
    Tomorrow alone keep it.
  - Verify: the test command. Also run the remove-debug-seed gate grep, which
    now finds `Models/Plan.swift`:
    `grep -rnE '(^|[^A-Za-z_.])Block\(' --include='*.swift' DailyPlanner | grep -v "Support/DebugSeed.swift\|Models/Review.swift"`.
- [x] **T4 (PR 1)** `DayCapacity`.
  - Files: `Support/DayCapacity.swift` (new),
    `DailyPlannerTests/DayCapacityTests.swift` (new).
  - Verify: the test command.
- [x] **T5 (PR 1)** Planning step in `PlanView`.
  - Scope: "Skip to Plan" / "Review (n)" (D1, accepted) with the review state
    kept across the skip (O1), `PlanTomorrowView` with the capacity bar and
    tomorrow's `DayTimeline` (move and resize through the shared commit), a
    "Remove from Tomorrow" context menu and accessibility action on tomorrow's
    open blocks (D15, through an optional `removal: BlockRemoval?` input on
    `DayTimeline` that Today doesn't pass), an optional `onToggle` input on
    `DayTimeline` that Plan passes none of, so tomorrow's blocks have no
    checkbox (R10), `PlanStyle`, previews, and ticking item 4 (D10).
    The Today copy waits for T8.
  - Files: `Views/PlanView.swift`, `Views/PlanTomorrowView.swift` (new),
    `Views/CapacityBar.swift` (new), `Views/PlanStyle.swift` (new),
    `Views/BlockEditing.swift` (new), `Views/DayTimeline.swift`,
    `Views/BlockView.swift`, `Views/TodayView.swift`, `docs/TODOS.md`.
  - Verify: `xcodegen generate`, then the tests. Previews: empty store, after
    review, skipped, over capacity, dark, accessibility3. In the running app,
    finishing review leads into planning, and blocks on tomorrow move, resize
    and persist.
- [x] **T6 (PR 1)** Drop math, payload and drawer snapping.
  - Files: `Support/TimelineGeometry.swift`, `Support/BlockDrag.swift`,
    `Support/PlanDragItem.swift` (new), `Support/DrawerSnap.swift` (new),
    `DailyPlannerTests/TimelineTests.swift`,
    `DailyPlannerTests/BlockDragTests.swift`,
    `DailyPlannerTests/PlanTests.swift`,
    `DailyPlannerTests/DrawerSnapTests.swift` (new).
  - Verify: the test command.
- [x] **T7 (PR 2)** `DayTimeline` drop input.
  - Scope: the delegate (or the S1 fallback), the hover pill and grid
    highlight, `TodoGhost`, the pending ghost. Today is unchanged when `drop`
    is nil.
  - Files: `Views/DayTimeline.swift`, `Views/PlanStyle.swift`.
  - Verify: the Today previews look unchanged. A Plan preview with a hard-coded
    `pending` slot draws the ghost. The block-drag manual checks still pass on
    Today.
- [x] **T8 (PR 2)** Two-pane layout and drag source.
  - Scope: `PlanBacklogList` (with `BacklogRow` extracted), `PlanDragState`
    and `onDrag`, `handleDrop` with the commit, "Add to Tomorrow" (action and
    Mac context menu), discarding a pending drop when `clock.today` changes
    (R12), and the Today empty-state copy (C2).
  - Files: `Views/PlanBacklogList.swift` (new), `Views/BacklogView.swift`,
    `Views/PlanTomorrowView.swift`, `Views/TodayView.swift`.
  - R12 check: with the estimate prompt open, move the simulator's or the
    Mac's clock past midnight. The prompt closes, nothing is written, and
    the task is still in the pane.
  - Verify: on the Mac and the iPad simulator, a drag with an estimate creates
    a block where the pill showed, and the task leaves the pane. The
    VoiceOver action works.
- [x] **T9 (PR 2)** Estimate prompt.
  - Files: `Views/EstimatePrompt.swift` (new),
    `Views/PlanTomorrowView.swift`.
  - Verify: the manual "Estimate prompt" checks on the Mac and the iPad
    simulator.
- [ ] **T10 (PR 2)** iPhone drawer and compact layout.
  - Scope: the drawer, the compact layout, and collapsing on drag start.
  - Files: `Views/PlanDrawer.swift` (new), `Views/PlanTomorrowView.swift`,
    `Views/PlanStyle.swift`.
  - Verify: the manual "iPhone drawer" and "iPad" checks on the simulator,
    then on a device.
- [x] **T11 (PR 2)** TODOs.
  - Scope: tick items 1–3, and add follow-ups as the reviews approve:
    - auto-scroll during a system drag (R4)
    - showing tomorrow's anytime blocks before the strip ships (R6)
    - the popover-at-slot prompt (D14)
  - Files: `docs/TODOS.md`.
  - Verify: the diff shows three ticks and the agreed additions.
- [x] **T12 (PR 2; C1, accepted)** Remove the
  `-seedToday` debug seed as specified in `docs/plans/remove-debug-seed.md`.
  - Scope: delete `Support/DebugSeed.swift`, the `#if DEBUG` hook in
    `DailyPlannerApp.init`, and `DebugSeedTests`. Tick the Foundation item.
  - Files: those listed in that plan.
  - Verify: that plan's three gate conditions (T11 ticked item 2; the grep hit
    is `Models/Plan.swift`; the empty-store walkthrough on the iOS simulator
    and the Mac). Then `xcodegen generate` and the tests.

## Decisions not settled by the repo

- **D1. Review gate.** Planning appears automatically after review, and
  directly when nothing needs review. Proposed in addition: a "Skip to Plan"
  button, valid until midnight, plus "Review (n)" to go back. Without it,
  planning during the day forces deciding today's future blocks first.
  Alternative: a strict gate, with no skip.
- **D2. Target day after midnight.** This slice uses `DayClock.tomorrow`
  (today + 1) for both Review and Plan, and leaves the morning-gate TODO open.
  Alternative: settle it now (for example, "before 04:00 counts as the
  previous evening"). That's out of scope by default.
- **D3. Drag payload.**
  - Recommended: a UUID through a `String` `ProxyRepresentation` with
    `.visibility(.ownProcess)`, resolved against the backlog.
  - Alternative: a custom exported `UTType`. It's cleaner, but it needs an
    `info:` Info.plist declaration in `project.yml`.
  - Alternative: `PersistentIdentifier` via `CodableRepresentation`.
  - The spike (S3) can overturn the recommendation.
- **D4. iPhone drawer.** Recommended: a custom in-hierarchy panel with three
  heights. Alternative: a system sheet with detents and background
  interaction. S5 decides if it unexpectedly keeps the tab bar and passes
  drops through.
- **D5. Save the estimate entered on drop onto the `Todo`.** Recommended: yes.
  Alternative: set only `plannedMinutes`, which asks again next time and keeps
  the marker.
- **D6. Estimate prompt interaction.** Recommended: a preset tap commits at
  once, and Custom needs "Add". Alternative: select, then confirm, for every
  choice.
- **D7. Capacity definitions.**
  - Recommended: free = the Settings range (unwidened) minus busy calendar
    time. Planned = the sum of planned minutes, with overlaps counted in full.
  - Alternatives: free minus planned ("remaining"); planned as the union of
    covered time; the widened range.
  - Over-capacity wording beyond the colour is for the design review.
- **D8. Anytime blocks on tomorrow.** Recommended: count them in "planned" so
  committed work is visible somewhere. Alternative: count timed blocks only,
  matching what the timeline shows, until the anytime strip ships.
- **D9. Plan pane rows.** Recommended: not navigation links, and no capture in
  the pane. Alternative: a tap opens task detail (it would push over the
  planning view on the Mac and iPad).
- **D10. Ticking the capacity item without EventKit.** `design-md.md` U2 raised
  this too. Recommended: tick it once the bar ships with `busy: []`, and note
  that subtracting calendar events lands with the EventKit item, which already
  exists. Alternative: keep it open until EventKit.
- **D11. Non-drag path.** Recommended: an "Add to Tomorrow" accessibility
  action and Mac context menu that append after the last block. Alternative:
  rely on VoiceOver's system drag and drop only.
- **D12. Drawer behaviour around a drag.** Recommended: collapse to `peek` on
  drag start, and restore the previous height after a commit or the prompt
  closes. Alternative: never move the drawer automatically.
- **D13. PR split.** Recommended: two PRs after the spike. Alternative: one PR
  with the same commit order.
- **D14. Estimate prompt presentation.** Decided 2026-11-28
  (`docs/TODOS.md`, "Open the estimate prompt as a popover at the drop slot"):

  | Case | Presentation |
  |---|---|
  | Drag drop on the grid, Mac or regular-width iPad | Popover above the drop slot, pointing down at it; the system flips it when there's no room |
  | Drag drop on the Anytime strip, Mac or regular-width iPad | Popover below the strip's block column |
  | iPhone, compact iPad, Add to … (menu, VoiceOver) | Sheet, as before, with Cancel |
  | Regular iPad going compact mid-prompt | The popover adapts to a sheet; a swipe down cancels |

  - The slot is fixed when the drop happens, at the waiting ghost's guessed
    length, so the popover stays put while Custom changes the length (eng
    review R5).
  - The popover has no Cancel: a click or tap outside, Esc and VoiceOver's
    dismiss cancel, and so do a page or day change under it (R1). A page that
    goes away with any drop waiting reports the prompt closed (R3).
  - While a popover waits, the timeline neither scrolls nor re-aims at now,
    the Timeline's empty strip stays (R7), and the day pager doesn't page
    (R8).
  - `arrowEdge` reads oppositely on the two platforms: the Mac uses `.top`
    for "above the slot", iPad `.bottom` (`PlanStyle.gridPromptArrowEdge`).
- **D15. Taking a block off tomorrow while planning** (eng review O2).
  Review can't do it (future days are excluded), so after a mistaken drop the
  user can only move the block. Recommended: a "Remove from Tomorrow" context
  menu and accessibility action on tomorrow's open blocks, in PR 1. It
  **deletes** the block (it never happened, so there's no outcome to record),
  and the todo returns to the backlog by derivation. Alternative: close it with
  the `.backlog` outcome, which leaves a record on a day that hasn't come yet.
- **C1 (from `docs/plans/remove-debug-seed.md`, U2): accepted 2026-11-02.**
  Remove the `-seedToday` debug seed as the last task of this
  slice's PR (T12), once a first block can be created from an empty store.
  That plan's U1 (same-day seeding vs. a one-day lag) stays with it.
- **C2 (from `docs/plans/remove-debug-seed.md`, U3): accepted 2026-11-02.**
  Fix Today's empty-state copy in this slice, in PR 2 (T8):
  `TodayView.swift:81`, "Plan your day from the
  Plan tab." → "Plan tomorrow from the Plan tab."
  A related open question: whether Plan should ever target today, for example
  on a fresh install in the morning. It belongs with the morning gate (D2),
  not here.
- **C3 (from `docs/plans/design-md.md`, U1): accepted 2026-11-02.** Keep this slice's visual values in `Views/PlanStyle.swift` with
  the `TimelineStyle`/`BacklogStyle` header-comment convention, not inline
  literals. Shared timeline values go in `TimelineStyle`.

## Eng review (2026-11-02)

Reviewed with `/gstack-plan-eng-review` against `main` @ 28cfd1a, plus the
block-drag branch `claude/next-today-todo-4a2d4c` @ f3a8da8 for the code
marked *(drag branch)*. The user asked for one report at the end. Corrections
went into the plan above, tagged "eng review O1–O4, M1". Choices for the user
are under "Unresolved decisions".

### Scope Challenge

- **Complexity gate trips.** The plan touches about 25 files: 11 view files
  (7 new), 6 Support/Models files (4 new), 8 test files. It adds 10+ new
  types. The plan already answers this with a throwaway spike and two PRs. The
  smaller arrangement I could find without dropping a SPEC item is S1, below.
- **What already exists.** `DayTimeline` documents Plan Tomorrow reuse
  *(drag branch, lines 7-8)*. `TimeGrid`/`BlockDrag` snapping,
  `EstimatePicker`, `Todo.backlog`, and the Review Tomorrow duplicate guard
  (`Review.swift:154`) all exist. The plan reuses each one rather than
  forking it.
- **Hard dependency.** Block drag is finished on its branch ("Tick block drag:
  Mac and VoiceOver checks done", f3a8da8) but not merged. Landing it is step
  zero for everything here.

| Premise | Receipt | Verdict |
| --- | --- | --- |
| Drag code exists only on the unmerged branch | `git log main..claude/next-today-todo-4a2d4c`: 8 commits; `Support/` on main has no `BlockDrag.swift` | true |
| `DayTimeline` timeline-space y equals `geometry.y(forMinute:)` | drag branch `DayTimeline.swift` `.coordinateSpace(.named("timeline"))` then `.padding(.vertical, verticalInset)` | true |
| A nil `nowMinute` gives no now-line | drag branch `DayTimeline.swift:86-89` | true |
| Default MainActor isolation, so Support types are `nonisolated` | `project.yml:12`, `TimelineHours.swift:11` | true |
| Failed saves are undone, as in `capture` | `Todo.swift:88-92` (delete on failure) | true |
| Review can take back a mistaken drop | `DayReview.swift:35` excludes days after today | **false**, corrected (O2) |
| The skip lasts until midnight | `@State`, reset on relaunch | **partly false**, corrected (M1) |

Unverified: 0. The API availability table was checked by the planning agent
against the 26.2 SDK swiftinterfaces. I didn't re-check it; S1–S7 cover the
behaviour that matters.

```
REALITY: premise-table finding 7 claims, 2 false (corrected), unverified=0 DailyPlanner/Models/DayReview.swift:35
REALITY: already-done finding block drag done but unmerged; T0 gate refs/heads/claude/next-today-todo-4a2d4c
REALITY: surface-check pass APIs tabled against 26.2 SDKs by the planner; behaviour behind spike S1-S7 docs/plans/plan-tomorrow.md:578
REALITY: binding-decisions pass honours today-block-drag O-M6 (system DnD across containers) docs/plans/today-block-drag.md:779
REALITY: numbers pass "390 min + 9h busy in 6-24 → 6h 30m · 9h free" re-derived [measured] docs/plans/plan-tomorrow.md:657
REALITY: deferred-asks pass no linked issue; capacity without EventKit is D10 docs/TODOS.md:63
REALITY: pr-count finding spike + 2 PRs (+ the drag PR it waits on); one-PR alternative is D13 docs/plans/plan-tomorrow.md:755
```

### 1. Architecture

- `[P1] (confidence: 9/10) ReviewView.swift:24` `@State private var draft: ReviewDraft`. "Skip to Plan" swaps `ReviewView` out of `PlanView`'s `ZStack`, which destroys the draft, marks and un-confirmed times. "Review (n)" then rebuilds them from saved blocks. (Codex, O1.) Disposition: the plan now requires keeping the review state alive across the skip. The mechanism is picked in T5. It applies only if D1 adds the skip.
- `[P1] (confidence: 9/10) DayReview.swift:35` `guard includingToday ? day <= startOfToday : day < startOfToday`. Tomorrow's blocks can't be reviewed today, so a mistaken drop can only be moved, not removed. The plan's "send it back in review" escape didn't exist. (Codex, O2.) Disposition: the false claim is corrected. The remedy is D15, for the user.
- `[P2] (confidence: 8/10)` The drop flow read `clock.tomorrow` after the async `loadTransferable`, so a drop just before midnight could land a day late. (Codex, O3.) Disposition: the day is now captured in `performDrop`.

### 2. Code quality

- `[P2] (confidence: 8/10)` `plan` preferred `estimateMinutes ?? minutes` while the view clamped the start with the prompt's value. An estimate set in another window mid-prompt split placement from persistence. (Codex, O4.) Disposition: one resolved length is passed in, and the estimate is set only if still nil. A test was added.
- `[P3] (confidence: 9/10)` "The skip lasts until midnight" holds only while the view lives (`@State`). (M1, Claude.) Disposition: wording corrected, with `@SceneStorage` noted as the fix if it must survive a relaunch.

### 3. Tests

```
CODE PATHS                                        USER FLOWS
[+] Support                                       [+] Empty store → capture → Plan → drop → estimate → relaunch
  ├── DayClock.tomorrow (DST)       [planned ★★★]     └── [manual, gate for remove-debug-seed]
  ├── minute(forY:)                 [planned ★★]  [+] Review → Finish → planning (transition)
  ├── placedStart / appendedStart   [planned ★★★]     └── [manual]; Skip/Review(n) keeps the draft [manual, O1]
  ├── DayCapacity                   [planned ★★★] [+] Drop over a block / foreign text / 23:30 clamp
  └── DrawerSnap                    [planned ★★]      └── [manual + spike S1-S3]
[+] Models/Plan.swift                             [+] iPhone drawer drag → peek → drop
  ├── isPlannable ≡ backlog         [planned ★★★]     └── [manual, device; spike S4] [→E2E none available]
  ├── plan: dup / past / bounds     [planned ★★★] [+] Remove from Tomorrow (if D15)
  ├── plan: estimate kept (O4)      [planned ★★]      └── [GAP until D15 answered]
  └── committed(on:)                [planned ★★★]
[+] Views (drop delegate, drawer, prompt)         previews + manual (hostless tests)
COVERAGE: every Support/Models branch has a planned test; views by previews/manual, as the repo does.
```

Gap: if D15 is accepted, `PlanTests` needs "remove deletes only an open
future block, and the todo is back in `Todo.backlog`". Tests to retire: the 4
`DebugSeedTests` if T12 runs.

### 4. Performance

No issues found. `@Query` over all blocks filtered in Swift matches
`TodayView`. The day's block count is tens, and the capacity math is linear.

### Outside voice

Codex (gpt-6-astra, plan-review) completed: 2 High (O1, O2) and 2 Medium (O3,
O4). All four were confirmed in the code. O1, O3 and O4 were folded in; O2's
false claim was corrected, and its remedy is D15.

### NOT in scope

The plan's own list stands: EventKit, the anytime strip, auto-scroll during
system drags, capture in the pane, task detail from the pane, the morning
gate, manual reorder, and app-wide undo.

### Failure modes

- A system drag that doesn't reach the delegate over a block (S2): the drop silently fails. The spike covers it; the fallback is `dropDestination`.
- Drag out of the iPhone drawer fails (S4): there's no way to plan on iPhone by drag. "Add to Tomorrow" is the fallback, so it isn't silent.
- Failed save: rolled back and logged, but the user sees nothing. Capture got its inline message in #18; plan-save failures are still silent. Not critical here.

Critical gaps: 0.

### Parallelization

| Step | Modules touched | Depends on |
|------|----------------|------------|
| T0 land block drag | — | — |
| T1 spike | Views (scratch) | T0 |
| T2–T4 clock, model, capacity | Support/, Models/, tests | T0 |
| T5 planning step | Views/ | T2–T4 |
| T6 drop math | Support/, tests | T0 |
| T7–T10 drop UI | Views/ | T1, T5, T6 |

Lane A: T2 → T3 → T4 → T5 (PR 1). Lane B: T1 spike, then T6, can run beside
Lane A. T7–T10 wait for both. Conflict flag: T5 and T7–T10 all edit `Views/`
(`PlanTomorrowView`, `DayTimeline`), so keep them sequential.

### Unresolved decisions (at review time; answered under "Decisions (answered)")

- **S1, structure:** spike + two PRs (the plan's arrangement, recommended) or one PR with the same commit order (D13).
- **D1:** add "Skip to Plan", or keep a strict review-first gate? Recommend the skip, now that O1's state rule is in.
- **D15:** "Remove from Tomorrow" that deletes the block, in PR 1? Recommended.
- **D5, D7, D8, D10:** the estimate saved on the task; the capacity definitions; anytime blocks counted; ticking capacity before EventKit. The plan's recommendations stand.
- **D3, D4, D12, D14:** payload, drawer type, drawer motion, prompt presentation. Settled by the spike and the design review.
- **C1–C3:** seed removal as T12, Today's copy in PR 2, and `PlanStyle`. All recommended.

### Completion summary

- Step 0: Scope Challenge — scope accepted as-is (complexity gate tripped; the arrangement is S1, unresolved)
- Reality rows: 7/7 emitted, 0 unverified premises, 2 false premises corrected
- Architecture Review: 3 issues found
- Code Quality Review: 2 issues found
- Test Review: diagram produced, 1 gap identified (conditional on D15)
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 0 new proposals (the plan's T11 already lists its follow-ups)
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 6 groups in this review
- Outside voice: codex, completed (4 findings)
- Parallelization: 2 lanes, 2 parallel / 1 sequential tail
- Lake Score: N/A (no scored answers)

### Decisions (answered)

Answer: user, 2026-11-02, "Accept all" (the recommended answer for every open decision). Each item below is the plan's recommended option.

- **S1 / D13:** a throwaway spike, then two PRs (PR 1: T2–T5; PR 2: T6–T12).
- **D1:** add "Skip to Plan" and "Review (n)", keeping the review state across the skip (O1).
- **D2:** `DayClock.tomorrow` for both Review and Plan. The morning-gate TODO stays open.
- **D3, D4, D12, D14:** the recommendations stand: String-proxy UUID payload, custom drawer, collapse to peek on drag, sheet prompt. The spike (S1–S7) and the design review may overturn them; that is a process outcome, not an open decision.
- **D5:** save the estimate entered on drop onto the `Todo` (only if it has none, O4).
- **D6:** a preset tap commits; Custom needs "Add".
- **D7:** free = the Settings range minus busy calendar time; planned = the sum of block lengths, with overlaps counted in full.
- **D8:** anytime blocks count as planned.
- **D9:** Plan pane rows aren't navigation links, and there's no capture in the pane.
- **D10:** tick the capacity item once the bar ships with `busy: []`.
- **D11:** "Add to Tomorrow" accessibility action and Mac context menu.
- **D15:** "Remove from Tomorrow" deletes the open future block, in PR 1 (T3 model + test, T5 UI).
- **D16** (from the /ship review, 2026-11-02; answered through the user's
  plan-tune preferences): a Review Done that flips an open block of a todo
  that was still open before the tick (so the tick is what finishes the task)
  deletes the todo's open blocks on days after today, after the loop (R9, T3).
  Done on an already-done block, Done on a task another block had already
  completed, and Backlog, leave them alone, because in each case the later
  block is deliberate replanning.
- **C1:** remove the `-seedToday` seed as T12 (no longer optional).
- **C2:** Today's empty-state copy → "Plan tomorrow from the Plan tab.", in T8.
- **C3:** keep the visual values in `Views/PlanStyle.swift`.

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | codex via `/plan-eng-review` | Independent 2nd opinion | 1 | completed | 4 findings (2 High), all confirmed |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | issues_open | 6 issues, 0 critical gaps |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | — | — |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** codex, plan-review, completed, 4 findings (O1–O4). O1, O3 and O4 were applied; O2 was corrected, and its remedy is D15.
- **VERDICT:** all decisions answered; the 6 findings were applied, and D15 was added to T3 and T5. Status stays issues_open, because issues were found, but nothing is pending. Implementation waits for T0 (block drag merged). A design review is strongly recommended before T7–T10 (drawer, prompt, capacity bar).

NO UNRESOLVED DECISIONS
