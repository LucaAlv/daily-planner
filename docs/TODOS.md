# Daily Planner: TODOs (v1)

One item per feature in [SPEC.md](SPEC.md). Tick items off as they ship.

## Foundation

- [x] SwiftData models: `Todo`, `ChecklistItem`, `Block`, `DayReview` (CloudKit-safe rules)
- [x] Local-only `ModelContainer` (`cloudKitDatabase: .none`)
- [x] Navigation shell: tab bar on iPhone, sidebar on iPad/Mac (Backlog · Today · Plan)
- [x] Derived state: backlog query (open tasks with no open block on today or later)
- [x] Derived state: unreviewed days (past days, plus today in the evening session, with blocks but no `DayReview`)
- [x] Views refresh derived state at midnight and on foreground (Backlog, Today, evening session)
- [ ] Remove the `-seedToday` debug seed (`Support/DebugSeed.swift`), its anytime samples included, once Plan Tomorrow can create blocks
- [x] Unify the 15-minute grid: block drag snapping and the estimate stepper share `TimeGrid.step`
- [ ] Create DESIGN.md (run /design-consultation) once Backlog capture and Plan Tomorrow have UI; fold the `TimelineStyle` values into it

## 1. Backlog (capture)

- [x] Always-visible quick-entry field: type a title, press return, task is saved
- [x] Duration buttons when adding a task: 15m · 30m · 1h · 2h · custom
- [x] Task detail view with notes
- [x] Checklist in task detail: add, check off and reorder items
- [x] Manual drag-to-reorder of backlog tasks (`backlogSortIndex`)
- [x] Subtle marker on tasks without an estimate
- [x] Show an inline message when saving a captured task fails (currently silent, logged only)

## 2. Today (timeline)

- [x] Vertical timeline with the hour range from Settings (default 06:00–24:00)
- [x] Red now-line that moves with the current time; scroll to it on open
- [x] Anytime strip above the timeline
- [ ] A way to create anytime blocks: nothing does yet, except Review's Tomorrow carrying one forward. Candidates: Plan Tomorrow's strip as a drop target (needs its own empty state, since Today hides the strip when empty), or a Backlog "Add to Today (anytime)" action that needs no drag infrastructure
- [ ] Drag a block between the Anytime strip and the timeline (anytime ↔ timed; shares the drop-on-grid target with Plan Tomorrow's backlog drag). Until then an anytime block can't be given a time
- [ ] Scope Today's block fetch to the day: `TodayView` queries every block ever stored and filters in Swift (twice, with the strip). Rebuild a day-scoped query at midnight once history gets long
- [x] iOS: the large title is no longer a blur while Today's inset (all-day row or Anytime strip) shows: the inset is a sibling above the timeline, as `CapacityBar` is on Plan Tomorrow. A mask on the scroll view doesn't work, because it cuts the title too
- [ ] Decide whether Today's title should collapse while the inset shows: it stays large now, which costs the grid about 70 pt. Collapsing means the scroll view reaches the nav bar again, so the grid would need clipping from inside the scroll content, tracking the scroll position
- [x] Block height matches planned duration
- [x] Overlapping blocks laid out side by side in columns
- [x] Tick a block's checkbox to mark it done
- [x] Drag a block to move it (snaps to 15 minutes)
- [x] Drag a block's bottom edge to change its length
- [ ] Auto-scroll the timeline while dragging a block near the top or bottom edge
- [ ] One-time TipKit hint: "Hold a block to move it. Drag its bottom edge to change its length." anchored to the first missed block
- [ ] Calendar-style selection handles (44 pt grabber that can extend past the edge) for resizing short blocks on touch
- [x] Tap a block to open the task and its checklist
- [ ] Open narrow blocks by touch or pointer: a block under 64 pt wide is mostly checkbox and only VoiceOver can open it; revisit with the Calendar-style selection handles TODO
- [x] Muted, highlighted style for past blocks that aren't done
- [x] Apple Calendar events as read-only, greyed blocks (EventKit)
- [ ] Open a calendar event read-only (iOS `EKEventViewController`; the Mac has no `EventKitUI`, so a tap does nothing for now)

## 3. Review + Plan Tomorrow (evening session)

### Step 1: Review

- [x] Review covers every unreviewed past day plus today
- [ ] Morning gate: on first launch after a skipped evening, review unreviewed days before showing Today
- [x] Done blocks: confirm actual time with one tap (defaults to planned, −/+ 15m · 30m · 1h · 2h · custom)
- [x] Not-done blocks: outcome picker (Tomorrow · Backlog · Drop)
- [ ] Day summary: planned vs. actual time
- [ ] Day summary: blocks done vs. planned
- [ ] Day summary: estimate accuracy for the day ("tasks took 1.3× your estimates")
- [ ] Decide whether estimate accuracy compares actual time with `Todo.estimateMinutes` or `Block.plannedMinutes` (Today resizes change the latter); Today's task detail can also edit `estimateMinutes` after a block is done
- [ ] Day summary: running 14-day average of estimate accuracy
- [x] Save a `DayReview` when a day's review is finished
- [x] Decide how blocks added to a day after its review get reviewed
- [ ] Morning gate: decide Tomorrow's target day for reviews finished after midnight (the evening session passes `today + 1`)
- [ ] Catch-up shortcut: send a day's remaining not-done blocks to Backlog in one tap, if long catch-up reviews prove tedious

### Step 2: Plan tomorrow

- [ ] Two-pane layout: backlog left on Mac/iPad, pull-up drawer on iPhone; tomorrow's timeline fills the rest
- [ ] Drag a task from the backlog onto the timeline to create a block
- [ ] Ask for an estimate on drop when the task has none
- [x] Capacity bar: "6h 30m planned · 9h free" (free = visible hour range minus calendar events; ships with no events subtracted: `DayCapacity` takes the busy spans, and the calendar item below passes them)
- [ ] Calendar events on Plan Tomorrow: show them on tomorrow's timeline and pass their busy spans to the capacity bar (`CalendarEventStore` caches one day, so widen that). Busy rule: timed events count unless "Show As: Free"; all-day events fill the range only when explicitly busy, tentative or unavailable. Checked on the iOS 26 simulator and a Mac with real calendars: subscribed calendars report "not supported" (`.unknown`), so holidays don't count, but all-day events on calDAV calendars report busy, so one fills the whole bar: decide whether the rule should keep that. All-day events end at 23:59:59
- [ ] Drop flow: define what happens when a task is longer than the visible hour range (placement clamps to the range start, then `Todo.plan` refuses a block past midnight, so the drop creates nothing)
- [ ] Decide what "Remove from Tomorrow" does to a completed task's replanned block (the task stays completed and leaves every list)
- [ ] Ticking a task done on Today keeps its open block on tomorrow (D16 runs only in review): clean it up on Today, or rely on Remove from Tomorrow
- [ ] D16: make the later-block cleanup independent of review row order (a done block sent to Tomorrow plus an open block of the same task marked Done)
- [ ] Tomorrow's title goes blank once the timeline scrolls (no inline title), and the large title draws under the capacity bar on overscroll
- [ ] Narrow blocks on tomorrow (no checkbox) draw blank: show a clipped title
- [ ] Show the "Review (n)" count on iOS (the toolbar shows only the icon)

## Settings

- [ ] Timeline hour range (UI must only write valid pairs: start 0–23, end 1–24, end > start; `TimelineHours` falls back to 6–24 as a safety net)
- [ ] Evening reminder (off by default): daily notification at a chosen time that opens the evening session
- [ ] Calendar events: access status with a button to open System Settings, and which calendars show (EventKit can't read Calendar.app's visibility ticks, so Today shows calendars hidden there, and birthday calendars stay hidden until this exists)

## Device & input

- [ ] Keyboard shortcuts on Mac/iPad: ⌘N new task, return to save
- [ ] App-wide undo (⌘Z, shake) through `ModelContext.undoManager` for ticks, moves and resizes
- [ ] Re-check block drag versus scrolling on a physical iPhone
- [ ] ⌥↑/⌥↓ move and ⌥⇧↑/⌥⇧↓ resize the focused block via `.onKeyPress`, using `BlockDrag.stepped*`; return opens its task

## Sync

- [ ] Store days time-zone independently (before the CloudKit switch): `Block.day`/`DayReview.day` are local-midnight instants that shift a day when the time zone changes. Also: `DayClock` only redraws views when the start of today moves, so switching between zones that agree today but differed in the past can leave past-day grouping stale until the next redraw. `DayEvents.interval(of:)` is the one place calendar events turn a day into instants
- [ ] Backlog reorder: switch to midpoint insertion (one record write per move, renumber fallback for tied neighbours or exhausted `Double` precision) before CloudKit; the full renumber writes every shifted row (see `docs/plans/backlog-reorder.md`)
- [ ] Clamp `DayCapacity`'s planned sum (each block to a day, saturating add) before the CloudKit switch: a corrupt synced `plannedMinutes` would trap the Plan tab on every launch
- [ ] Switch to CloudKit (`.automatic`) and add iCloud/CloudKit entitlements once the Apple Developer account exists
