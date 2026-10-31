# Plan: Blocks on the Today timeline

> **How to read this file.** Below is the original plan, followed by the eng review and then the design review.
> Build from **"Amended plan (what to implement)"** (eng) plus **"Design spec (approved, what to implement)"** (design).
> Where earlier text disagrees, the later review wins. Eng and design reviews number their questions separately
> (eng D3–D12, design D1–D17); the summary refers to them as "eng D…" and "design D…".

Branch: `worktree-today` · Base: `main` @ a748b20 (hour grid shipped in #4)

## Goal

Today currently draws an empty hour grid. This slice makes it show the day's
blocks and the current time, so the timeline is useful to look at and to tick
off. Five items from `docs/TODOS.md` → "2. Today (timeline)":

1. Red now-line that moves with the current time; scroll to it on open
2. Block height matches planned duration
3. Overlapping blocks laid out side by side in columns
4. Tick a block's checkbox to mark it done
5. Muted, highlighted style for past blocks that aren't done

### Not in this slice (stay unchecked)

- Anytime strip (anytime blocks stay invisible on Today until it ships; see D5)
- Drag to move, drag bottom edge to resize (need the block view first; next slice)
- Tap a block to open the task (no task detail view exists yet; Backlog §1)
- Apple Calendar events (EventKit, permissions; own slice)

## Constraints from the repo

- **Tests are hostless** (`project.yml`): `DailyPlannerTests` compiles only
  `DailyPlanner/Models` and `DailyPlanner/Support`. All logic that needs a test
  goes there; views are covered by previews.
- **macOS 15 deployment target.** Every SwiftUI API below is available on
  macOS 15 / iOS 18 or older (checked per API in "APIs").
- **Wall-clock minutes only.** `TimelineGeometry` says: derive "now" from the
  calendar's hour/minute components, never `now - startOfDay` (DST).
- **"Today" comes from `DayClock.today`**, never `Date.now`, so views roll over
  at midnight.
- **No way to create a block in the UI yet** (Backlog capture and Plan are not
  built). Verification uses previews with a seeded in-memory container; see
  "Verification".
- CloudKit rules: no schema change is needed. Nothing below adds a field.

## Design

### Data flow

```
DayClock.today ──┐
@Query [Block] ──┼─► Block.timeline(on:from:) ──► [Block] (timed, on today, shown outcomes)
                 │                                   │
                 │                                   ▼
                 │                   BlockLayout.columns(for: [Span]) ──► [BlockSlot]
                 │                                   │       (column, columnCount)
TimelineView(.everyMinute)                           ▼
  └─► DayClock.currentDate ─► TimelineGeometry.minute(of:) ─► nowMinute: Int?
                                                     │
                                                     ▼
                               DayTimeline(hours:, blocks:, nowMinute:)
                                 ├─ HourGrid            (exists)
                                 ├─ BlockView × n       (new: frame from geometry + slot)
                                 └─ NowLine             (new: only when nowMinute in range)
```

`DayTimeline` stays reusable for Plan Tomorrow: it takes `nowMinute: Int?`
(`nil` = not today, so no now-line, no "past" styling, no auto-scroll to now).

### Files

| File | Change |
| --- | --- |
| `Support/BlockLayout.swift` (new) | Pure, `nonisolated` column layout for overlapping spans. |
| `Support/TimelineGeometry.swift` | `height(forMinutes:)`, `static minute(of: Date, calendar:)` (wall-clock), `visibleSpan(start:minutes:)` that clips to the hour range or returns nil. |
| `Support/DayClock.swift` | Expose `var currentDate: Date { now() }` so the now-line and "past" use the same injectable clock as `today` (previews stay consistent). |
| `Models/Block.swift` | `endMinute`, `markDone(at:)`, `reopen()`; `static func timeline(on:from:)`. |
| `Views/DayTimeline.swift` | Blocks layer, now-line, `ScrollPosition` scroll-to-now. |
| `Views/BlockView.swift` (new) | One block: checkbox, title, time range; done/past/open styles. |
| `Views/TodayView.swift` | `@Query` blocks, `TimelineView(.everyMinute)` for `nowMinute`. |
| `DailyPlannerTests/BlockLayoutTests.swift` (new) | Layout cases. |
| `DailyPlannerTests/TodayBlocksTests.swift` (new) | Filtering, mark done/undo, minute-of-day. Reuses `Store` from `DerivedStateTests.swift`. |

### Column layout (`BlockLayout`)

Calendar-style:

1. Sort spans by start, then longer first, then id (stable).
2. Walk in order; a span joins the current **cluster** while its start is before
   the cluster's latest end. A chain A–B, B–C is one cluster even if A and C
   don't touch.
3. In each cluster, put each span in the first column whose last end ≤ its start.
4. Every span in a cluster gets `columnCount` = the cluster's column count.

Touching is not overlap: 9:00–9:30 and 9:30–10:00 share one column.

Output per block: `column`, `columnCount`. The view sets
`x = gutter + column * width / count`, `width = width / count` minus a 1 pt gap.

### Mark done / undo

```
markDone(at: now):  outcome = .done, completedAt = now
                    todo.completedAt = todo.completedAt ?? now
reopen():           outcome = nil, completedAt = nil
                    if todo has no other done block → todo.completedAt = nil
```

The SPEC says `Todo.completedAt` is "set when any block is marked done". Only
open and done blocks can be toggled; a block with a review outcome
(moved/backlog/dropped) has no checkbox.

### Now-line and scroll

- `TimelineView(.everyMinute)` in `TodayView` re-evaluates once a minute; the
  closure reads `clock.currentDate` (not `context.date`) so previews with a
  fixed `DayClock` agree with `today`.
- `nowMinute` is nil unless `startOfDay(clock.currentDate) == clock.today`
  (guards the window between midnight and `DayClock.refresh()`).
- Red line across the block area plus a dot at the gutter edge, drawn above
  blocks, `allowsHitTesting(false)`, accessibility hidden (the subtitle and
  block labels carry the information).
- Scroll: `@State ScrollPosition`; on appear and when `clock.today` changes,
  `scrollTo(y: verticalInset + y(forMinute: nowMinute) - viewportHeight / 3)`,
  clamped at 0. When now is outside the range, scroll to the first block, else
  the top. Not on every minute tick: the user's own scrolling wins.

### Past, not done

A block is past when `nowMinute != nil && endMinute <= nowMinute && isOpen`.
Style: superseded by design D10 (gray fill, amber bar, no stroke). Done blocks: filled
checkmark, secondary title, no strikethrough decision yet (design review).

### APIs and availability

| API | Min OS |
| --- | --- |
| `ScrollPosition`, `.scrollPosition(_:)`, `scrollTo(y:)` | iOS 18 / macOS 15 |
| `onScrollGeometryChange` (viewport height for the 1/3 offset) | iOS 18 / macOS 15 |
| `TimelineView(.everyMinute)` | iOS 15 / macOS 12 |
| `@Query`, SwiftData | iOS 17 / macOS 14 |

## Open decisions (for the reviews)

- **D1. Which blocks show on Today?** Proposal: open and done. Hide moved,
  backlog and dropped (they only exist after an evening review, and the task
  now lives elsewhere). Alternative: show them muted until midnight.
- **D2. Timed blocks outside the visible hour range.** Proposal: clip blocks
  that are partly visible; blocks entirely outside are not drawn. Risk: a
  05:00 block with a 06:00 start is invisible. Alternative: pin a small
  "1 earlier" / "1 later" marker at the top or bottom edge.
- **D3. Minimum drawn height.** At 60 pt/hour a 15-minute block is 15 pt,
  too short for a checkbox and title. Proposal: draw at least 22 pt, and
  compute overlap on the drawn extent so short blocks never cover the next one.
- **D4. Ticking done and `Todo.completedAt`.** Proposal as above (first done
  sets it, undo clears it only if no other done block remains). Open: other
  open blocks of the same todo on later days stay open.
- **D5. Anytime blocks are invisible on Today** until the anytime strip ships.
  Acceptable for this slice, or pull the strip in?
- **D6. Manual check in the running app.** Previews only, or also a `#if DEBUG`
  launch argument that seeds sample blocks for today?

## Tests

`BlockLayoutTests`
- no spans → empty; one span → column 0 of 1
- two overlapping → columns 0 and 1 of 2
- touching (end == next start) → both column 0 of 1
- chain A–B, B–C, A∩C = ∅ → one cluster, 2 columns, C reuses column 0
- equal starts → longer first, deterministic by id
- three-way overlap → 3 columns
- two separate clusters keep their own counts (2 and 1)
- back-to-back 15-minute blocks at 9:00 and 9:15 share one column (design D14; was: minimum drawn height makes them overlap)

`TodayBlocksTests` (uses `Store`, DST day 2026-03-29)
- `timeline(on:)` keeps today's timed open and done blocks; drops other days,
  anytime blocks, blocks without a todo, and moved/backlog/dropped (D1)
- day filter is correct across the DST change (blocks on day −1 and +1)
- `markDone` sets outcome, `completedAt` and `todo.completedAt`; keeps an
  earlier `todo.completedAt`
- `reopen` clears them; keeps `todo.completedAt` when another block is done
- ticking sets `todo.isOpen == false`, undo restores it; backlog membership is unchanged either way (eng O1; was: "leaves the backlog; undo brings it back")

`TimelineGeometryTests` (extend)
- `minute(of:)` gives 3:00 → 180 on 2026-03-29 (where `now - startOfDay` = 120)
- `visibleSpan` clips at both ends; nil when fully outside; a 23:30 + 60 m block
  clips at 24:00
- `height(forMinutes:)` scales with `pointsPerHour`

## Verification

- `xcodegen generate`, then `xcodebuild test` on macOS with
  `CODE_SIGNING_ALLOWED=NO` (no dev team yet) and on an iOS simulator.
- Previews: "Overlaps" (3-way + touching + chain), "Past and done" (fixed
  clock at 14:10), "Short blocks" (a 15-minute title must be unclipped at the
  default size in the compact layout; if `.caption` doesn't fit about 13 pt, use
  `.caption2`), "Edge of range" (start 9, blocks at 8:30
  and 16:45 with end 17; range widens per design D6), Dynamic Type XXL.
- Run on iPhone simulator and Mac; check scroll-to-now and the checkbox.

## Done when

- The five TODOs are ticked in `docs/TODOS.md`.
- Tests above pass on macOS and iOS.
- Previews render without overlap at default and accessibility1 sizes.

---

# Eng review (/gstack-plan-eng-review, 2026-10-31)

Target: `docs/plans/today-timeline-blocks.md` (this file, plan above unchanged). Report file: this file.

## Scope Challenge

### Premise table

| Premise | Claim | Receipt | Verdict |
| --- | --- | --- | --- |
| P1 | Tests compile only Models and Support | `project.yml` DailyPlannerTests sources: `DailyPlannerTests`, `DailyPlanner/Models`, `DailyPlanner/Support` | true |
| P2 | Now must come from wall-clock components | `Support/TimelineGeometry.swift:6-7` | true |
| P3 | `DayClock.now` is private, so views can't read it today | `Support/DayClock.swift:21` `private let now` | true |
| P4 | A named "timeline" coordinate space and the inset formula already exist for scroll-to-now | `Views/DayTimeline.swift:27-31,45` | true |
| P5 | `ScrollPosition.scrollTo(y:)` is macOS 15+ | SwiftUICore macOS swiftinterface:742-744 `@available(iOS 18.0, macOS 15.0 …)` | true |
| P6 | `onScrollGeometryChange` is macOS 15+ | SwiftUI macOS swiftinterface:14156 `@available(iOS 18.0, macOS 15.0 …)` | true |
| P7 | Ticking a block removes the todo from the backlog | `Models/Todo.swift:32` `isOpen`, `:58` backlog filter | true |
| P8 | SPEC: `Todo.completedAt` set when any block is done | `docs/SPEC.md` data model, `completedAt: Date? // set when any block is marked done` | true |
| P9 | `Store.block` test helper can build blocks of other durations | `DailyPlannerTests/DerivedStateTests.swift:36` hardcodes `plannedMinutes: 30` | false (needs a parameter) |
| P10 | No block can be created from the UI yet | `Views/PlaceholderViews.swift` Backlog/Plan are placeholders | true |

unverified=0

### Reality rows

- premise-table: pass, 10 premises, 1 false (P9, handled as S2), unverified=0. `DailyPlannerTests/DerivedStateTests.swift:36`
- already-done: pass. `git fetch origin main`; `git log origin/main` tip a748b20 (hour grid); no commit mentions blocks, now-line, layout or markDone. `Views/DayTimeline.swift:36` still reads "Blocks go here".
- surface-check: pass. Named commands: `xcodegen generate`, `xcodebuild test … CODE_SIGNING_ALLOWED=NO` (learning `macos-test-needs-unsigned`). APIs checked in P5/P6. `project.yml:1`
- binding-decisions: pass with one consistency finding. Prior decisions: R3 (today branch) scroll-to-now uses `ScrollPosition.scrollTo(y:)` + named space (plan keeps it); R4 Support types `nonisolated … Sendable` (plan keeps it); backlog branch: explicit save after capture (S3 asks to match). `~/.gstack/projects/daily-planner/decisions.active.json`
- numbers: pass. 60 pt/hour from `TimelineGeometry.swift:12` [measured]; 15-minute block = 15 pt [derived]; 22 pt minimum [estimated, design review]. 
- deferred-asks: pass, no linked issue (`gh issue list` empty). Deferred TODO items listed under "Not in this slice".
- pr-count: pass, one PR (no `.gstack/ship-policy.json`).

### Search check

Aside not installed; used WebSearch.
- [Layer 1] Calendar overlap layout: cluster transitively overlapping events, greedy first-free column, width = cluster width / column count. Same as the plan's `BlockLayout`. Sources: react-big-calendar #1473, memrynote #296, Evolution `e-day-view-layout.c`.
- [Layer 1] Programmatic scroll: reports that `scrollTo` from `onAppear` can run before layout and be ignored, and that user gestures win over programmatic scrolls (Apple forums 800875, 838588). Feeds S1.
- [Layer 1] `TimelineView(.everyMinute)`: updates are approximate/coalesced; avoid nesting TimelineViews (Apple forums 770311). Plan uses one.

### Complexity

11 files (BlockLayout, TimelineGeometry, DayClock, Block, DayTimeline, BlockView, TodayView, BlockLayoutTests, TodayBlocksTests, TimelineTests, TODOS.md), 2 new types (BlockLayout, BlockView). Gate tripped.

### Scope record

feature answers: none proposed (no cuts); structure: A Original arrangement (D2, plan-tune auto-decide 2026-10-31); accepted scope: the plan as written, 11 files; pending remedies: R1–R6.
D1 (office-hours offer): B skip, plan-tune auto-decide.

### Findings

1. S1 [P2] (confidence: 8/10) plan "Now-line and scroll": "on appear and when `clock.today` changes, `scrollTo(y: …)`". The viewport height it needs isn't known in `onAppear`, and forum reports show early `scrollTo` being dropped. Reviewer: Claude (eng review).
2. S2 [P2] (confidence: 9/10) `DailyPlannerTests/DerivedStateTests.swift:36` `let block = Block(todo: todo, day: day(offset), startMinute: startMinute, plannedMinutes: 30)`: tests need other durations. Necessary implementation of the planned tests, no question: add a `plannedMinutes: Int = 30` parameter.
3. S3 [P2] (confidence: 7/10) plan "Mark done / undo" has no save step; the backlog branch's binding decision saves explicitly after capture. Reviewer: Claude (eng review).
4. S4 [P2] (confidence: 9/10) plan "Open decisions" D1, D4, D5, D6 are unresolved product/engineering choices; D2 and D3 are visual and go to the design review.

## Decision ledger

### R1: When scroll-to-now fires
Finding: S1, P2, confidence 8/10, plan "Now-line and scroll", reviewer Claude (eng review)
Plan baseline: original proposal. `scrollTo(y:)` on appear and when `clock.today` changes; `viewportHeight / 3` offset.
Runtime evidence: unknown in this repo (no scroll code yet). Forum reports: early `scrollTo` dropped; gestures win.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R1 scroll trigger | onAppear + today change | first `onScrollGeometryChange` with non-zero height, then once per `clock.today` (`@State scrolledDay`) | unchanged |
| Scroll API (prior R3, today branch) | `ScrollPosition.scrollTo(y:)` | unchanged | unchanged |
| R2–R6 | pending | pending | pending |

Question D3:
D3 — Should scroll-to-now wait until the scroll view has measured its height?
Project/branch/task: worktree-today, Today timeline blocks and now-line.
ELI10: To put the red line a third of the way down the screen, the code needs the visible height. In onAppear that height isn't known yet, and people report SwiftUI ignoring scrolls fired that early. Waiting for the first size measurement, then scrolling once per day, is reliable and stops the view from yanking back to now while the user scrolls.
Stakes if we pick wrong: Today sometimes opens at 6:00 instead of now, the main thing the TODO asks for.
Recommendation: A because it's the same API with a later trigger and removes a known flaky path.
Completeness: A=9/10, B=6/10
Net: one state variable buys a reliable first scroll.
Header: Scroll timing
Options:
A) Scroll after first measurement (recommended)
DayTimeline scrolls via ScrollPosition.scrollTo(y:) on the first onScrollGeometryChange with non-zero container height, and again only when clock.today changes (tracked in @State scrolledDay). Effort human ~30min / CC ~5min.
B) Keep onAppear trigger
Plan unchanged: scrollTo(y:) in onAppear and on clock.today change. No effort.

State: approved
Actual answer: A) Scroll after first measurement (recommended). D3 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: DayTimeline scrolls via ScrollPosition.scrollTo(y:) on the first onScrollGeometryChange with non-zero container height, and again only when clock.today changes (@State scrolledDay).
History: none

### R2: Save after ticking a block
Finding: S3, P2, confidence 7/10, plan "Mark done / undo", reviewer Claude (eng review)
Plan baseline: original proposal. No save step; relies on SwiftData autosave.
Runtime evidence: `DailyPlannerApp.swift:27` default `.modelContainer` (autosave on). Backlog decision e9c92069: explicit save after capture.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R2 persistence | autosave | `try modelContext.save()` after toggle; on error log and keep in-memory state | unchanged |
| R1, R3–R6 | pending | pending | pending |

Question D4:
D4 — After ticking a block done, save explicitly or rely on autosave?
Project/branch/task: worktree-today, Today timeline blocks.
ELI10: SwiftData saves on its own at some point. If the app is killed right after a tick, the tick can be lost. The backlog branch already decided to save explicitly after adding a task; doing the same keeps one rule for user actions.
Stakes if we pick wrong: a ticked block can come back unticked after a force-quit.
Recommendation: A because it matches the backlog decision and costs one line.
Completeness: A=9/10, B=7/10
Net: one line for durability and consistency.
Header: Save on tick
Options:
A) Save explicitly (recommended)
Toggle calls markDone/reopen, then try modelContext.save(); on failure, log with Logger and keep the in-memory change. Effort human ~10min / CC ~2min.
B) Rely on autosave
No save call; SwiftData autosave persists the change later. No effort.

State: approved
Actual answer: A) Save explicitly (recommended). D4 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: Toggle calls markDone/reopen, then try modelContext.save(); on failure log with Logger and keep the in-memory change.
History: none

### R3: Which blocks show on Today (plan D1)
Finding: S4, P2, confidence 9/10, plan "Open decisions" D1, reviewer Claude (eng review)
Plan baseline: original proposal. Show open and done; hide moved/backlog/dropped.
Runtime evidence: `Models/Block.swift:8-15` outcomes; review isn't built, so moved/backlog/dropped can't occur yet.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R3 outcomes shown | open + done (proposed) | open + done; others (incl. unknown raw) hidden | all; reviewed ones muted, no checkbox |
| R1, R2, R4–R6 | pending | pending | pending |

Question D5:
D5 — After the evening review, should today's moved, backlog and dropped blocks stay on the Today timeline?
Project/branch/task: worktree-today, Today timeline blocks.
ELI10: In the evening review a not-done block can be moved to tomorrow, sent to the backlog or dropped. Until midnight Today still shows today. Hiding those blocks keeps Today about what's left; showing them muted keeps a faithful picture of the day.
Stakes if we pick wrong: a slightly cluttered evening timeline, or blocks that vanish after review.
Recommendation: A because those tasks now live elsewhere, and review isn't built yet, so this is cheap to revisit.
Note: options differ in kind, not coverage — no completeness score.
Net: tidy remaining-work view versus a full record of the day.
Header: Shown outcomes
Options:
A) Show open and done only (recommended)
Block.timeline(on:from:) keeps blocks whose outcome is nil or done; moved, backlog, dropped and unknown raw values are hidden. Tested. Effort included in plan.
B) Show all, reviewed ones muted
Keep every outcome; moved/backlog/dropped get a muted style without a checkbox. Effort human ~1h / CC ~10min.

State: approved
Actual answer: A) Show open and done only (recommended). D5 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: Block.timeline(on:from:) keeps outcome nil or done; moved, backlog, dropped and unknown raw values hidden; tested.
History: none

### R4: Ticking done and Todo.completedAt (plan D4)
Finding: S4, P2, confidence 9/10, plan "Mark done / undo" + D4, reviewer Claude (eng review)
Plan baseline: original proposal (first done sets todo.completedAt; undo clears it only if no other done block; other open blocks untouched).
Runtime evidence: `Models/Todo.swift:16,32`; SPEC data model comment (P8).
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R4 tick semantics | proposal | as proposed | as proposed, plus the todo's open blocks on later days are deleted on tick (not restored on undo) |
| R1–R3, R5, R6 | pending | pending | pending |

Question D6:
D6 — When a block is ticked, what happens to the task and its other blocks?
Project/branch/task: worktree-today, Today timeline blocks.
ELI10: The spec says a task is completed when any of its blocks is done. The plan sets the task's completed date on the first tick and clears it on untick unless another block is still done. Open: if the same task is also planned for tomorrow, should that block go away? Keeping it is safe and undo stays exact; deleting it is tidier but can't be undone by unticking.
Stakes if we pick wrong: a stray block tomorrow for a finished task, or lost planning on a mis-tap.
Recommendation: A because undo stays exact and the evening review is the place to clean up.
Completeness: A=9/10, B=6/10
Net: exact undo versus automatic cleanup.
Header: Tick semantics
Options:
A) Set/clear completedAt only (recommended)
markDone sets outcome, completedAt and todo.completedAt (if nil); reopen clears block fields and clears todo.completedAt only when no other block is done. Other blocks untouched. Effort included in plan.
B) Also remove later open blocks
As A, plus markDone deletes the todo's open blocks on later days; reopen does not restore them. Effort human ~30min / CC ~5min.

State: approved
Actual answer: A) Set/clear completedAt only (recommended). D6 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: markDone sets outcome, completedAt, todo.completedAt (if nil); reopen clears block fields and todo.completedAt only when no other block is done; other blocks untouched; tested both ways.
History: none

### R5: Anytime blocks on Today (plan D5)
Finding: S4, P2, confidence 9/10, plan D5, reviewer Claude (eng review)
Plan baseline: original proposal (anytime strip out of this slice; anytime blocks invisible).
Runtime evidence: no UI creates blocks yet (P10), so no user sees the gap until Plan ships.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R5 anytime | invisible on Today | stays out of slice; TODO unchecked | basic strip: horizontal row of BlockViews above the ScrollView |
| R1–R4, R6 | pending | pending | pending |

Question D7:
D7 — Pull the anytime strip into this slice, or leave anytime blocks invisible for now?
Project/branch/task: worktree-today, Today timeline blocks.
ELI10: Blocks without a time are meant to sit in a strip above the timeline. This slice only draws timed blocks, so anytime blocks stay invisible on Today until the strip ships. Nobody can create blocks in the app yet, so nobody sees the gap today.
Stakes if we pick wrong: a bigger PR now, or a gap that matters only once Plan Tomorrow exists.
Recommendation: A because no user path creates blocks yet, and the strip deserves its own design pass.
Completeness: A=8/10, B=10/10
Net: focus now, with a gap no one can hit yet.
Header: Anytime strip
Options:
A) Keep strip for next slice (recommended)
Anytime blocks are filtered out of the timeline and stay invisible on Today; the anytime TODO stays unchecked. No effort.
B) Add a basic strip now
A horizontal row of BlockViews above the scroll view for today's anytime blocks, with filter tests. Effort human ~2h / CC ~15min.

State: approved
Actual answer: A) Keep strip for next slice (recommended). D7 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: Anytime blocks filtered out of the timeline (tested); anytime TODO stays unchecked.
History: none

### R6: Manual check in the running app (plan D6)
Finding: S4, P2, confidence 9/10, plan D6 + "Verification", reviewer Claude (eng review)
Plan baseline: original proposal (previews; DEBUG seed undecided).
Runtime evidence: P10, no UI creates blocks.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R6 app verification | previews only | `#if DEBUG` launch argument `-seedToday` inserts sample todos/blocks for today into a store with no blocks | previews only |
| R1–R5 | pending | pending | pending |

Question D8:
D8 — Add a debug-only way to seed sample blocks so the change can be checked in the real app?
Project/branch/task: worktree-today, Today timeline blocks.
ELI10: There's no way to create a block in the app yet. Previews show the drawing, but not persistence, scroll-to-now on launch or a tick surviving a relaunch. A debug-only launch flag that adds a few sample blocks makes those checkable on the simulator and the Mac, and it's compiled out of release builds.
Stakes if we pick wrong: tick-and-relaunch and scroll-on-launch ship unchecked in a real run.
Recommendation: A because it's the only way to verify the real-app paths before Plan exists.
Completeness: A=9/10, B=6/10
Net: a small throwaway seed for real verification.
Header: Debug seed
Options:
A) Add DEBUG seed flag (recommended)
#if DEBUG: when launched with -seedToday and the store has no blocks, insert ~6 sample todos/blocks for today (overlaps, short, done, past). Effort human ~30min / CC ~5min.
B) Previews only
No app-side seed; verification by previews and unit tests. No effort.

State: approved
Actual answer: A) Add DEBUG seed flag (recommended). D8 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: #if DEBUG: with launch argument -seedToday and no blocks in the store, insert ~6 sample todos/blocks for today (overlaps, short, done, past).
History: none

Scope Challenge result: scope accepted as-is (R1–R6 add or settle work; nothing cut).

## Section 1: Architecture

```
TodayView
  @Query blocks ─► Block.timeline(on: clock.today)   (Models, tested)
  TimelineView(.everyMinute) ─► nowMinute            (Support, tested)
     └─► DayTimeline(hours, blocks, nowMinute)
           ScrollView ── onScrollGeometryChange ─► first height ─► scrollTo(y:) once per day (R1)
             TimelineContent (fixed height, "timeline" space)
               ├─ HourGrid
               ├─ GeometryReader? / Layout? ─► BlockView × n   (A1)
               │     BlockLayout.columns (Support, tested) + TimelineGeometry.visibleSpan
               │     BlockView checkbox ─► markDone/reopen (Models, tested) ─► save() (R2)
               └─ NowLine (allowsHitTesting false, a11y hidden)
```

Findings:
- A1 [P2] (confidence: 8/10) plan "Column layout": "The view sets `x = gutter + column * width / count`". The plan never says where the block area's width comes from. `Views/DayTimeline.swift:38-42` gives the content `maxWidth: .infinity` but exposes no width.

Realistic failure per new path: save fails → tick shows but is lost on relaunch (R2 logs it, silent to the user; acceptable for a local store). Scroll fires before layout → handled by R1. Corrupt `plannedMinutes <= 0` from sync → see C1.

### R7: How blocks get the block area's width
Finding: A1, P2, confidence 8/10, plan "Column layout", reviewer Claude (eng review)
Plan baseline: original proposal (unspecified).
Runtime evidence: `Views/DayTimeline.swift:34-42` ZStack with `.frame(maxWidth: .infinity, …)`; no width is read.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R7 width source | unspecified | `GeometryReader` around the block layer (fixed-height content, so no layout feedback); x/width computed from it | custom SwiftUI `Layout` that places BlockViews from layout values (column, count, y, height) |
| R1–R6 | approved | unchanged | unchanged |

Question D9:
D9 — How should block views learn the width they divide into columns?
Project/branch/task: worktree-today, Today timeline blocks.
ELI10: To put two overlapping blocks side by side, each needs half the width of the timeline area. A GeometryReader reads that width directly; it's simple and safe here because the timeline content already has a fixed height. A custom Layout is SwiftUI's purpose-built tool for placing children, and is cleaner for later drag and resize, but it's more code to write now.
Stakes if we pick wrong: either a little rework when drag/resize lands, or more code up front than this slice needs.
Recommendation: A because the content height is fixed, so GeometryReader has no sizing downside, and it's the smallest clear change.
Note: options differ in kind, not coverage — no completeness score.
Net: simplest now versus purpose-built for later drag/resize.
Header: Width source
Options:
A) GeometryReader (recommended)
Wrap the block layer in a GeometryReader inside TimelineContent; x/width from proxy.size.width minus the gutter, y/height from TimelineGeometry. Effort human ~30min / CC ~5min.
B) Custom Layout
TimelineBlocksLayout: Layout reads per-subview layout values (column, columnCount, startY, height) and places each BlockView. Effort human ~2h / CC ~15min.

State: approved
Actual answer: A) GeometryReader (recommended). D9 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: Wrap the block layer in a GeometryReader inside TimelineContent; x/width from proxy.size.width minus the gutter, y/height from TimelineGeometry.
History: none

Dispositions (Section 1): A1 accepted (R7, D9).

## Section 2: Code quality

Findings:
- C1 [P2] (confidence: 7/10) `Models/Block.swift:22` `var plannedMinutes: Int = 30` has no lower bound. A synced or hand-edited block with `plannedMinutes <= 0` would get a zero or negative height and a zero-length span in `BlockLayout`, so it is invisible and can't overlap anything.
- C2 (factual, no question) R6's seed needs a home. It goes in `DailyPlanner/DebugSeed.swift` (app target only, `#if DEBUG`), called from `DailyPlannerApp.init` after the container is created. That is a 12th file and a necessary implementation of R6.
- C3 (factual, no question) The minimum drawn height (plan D3) is a view constant. To compute overlap on the drawn extent, `BlockLayout` takes spans in minutes, with each span's end = `max(end, start + minimumMinutes)`, where `minimumMinutes = ceil(minHeight * 60 / pointsPerHour)`. The value comes from the design review.

No shared-code extraction: `BlockLayout` and `visibleSpan` have one caller each (Today, later Plan) [proposed callers].

### R8: Blocks with a non-positive duration
Finding: C1, P2, confidence 7/10, `Models/Block.swift:22`, reviewer Claude (eng review)
Plan baseline: original proposal (no guard).
Runtime evidence: the model accepts any Int; no UI writes durations yet.
Comparison grid:

| Choice | Current | A | B |
| --- | --- | --- | --- |
| R8 duration guard | none | layout and drawing use `max(plannedMinutes, 1)`, and the minimum drawn height applies; stored value untouched; tested | none |
| R1–R7 | approved | unchanged | unchanged |

Question D10:
D10 — Guard against blocks whose planned duration is zero or negative?
Project/branch/task: worktree-today, Today timeline blocks.
ELI10: A block's length is a plain number. If it ever arrives as 0 or negative (a sync bug, a future edit screen bug), the block draws with no height and disappears from the timeline. Treating anything below 1 minute as 1 minute for drawing, without changing the stored value, keeps such a block visible and tickable.
Stakes if we pick wrong: a block can silently vanish from Today with no way to tick it.
Recommendation: A because it's one max() in one place plus a test row, and it turns a silent failure into a visible block.
Completeness: A=10/10, B=7/10
Net: one clamp for no silent disappearing blocks.
Header: Duration guard
Options:
A) Clamp for drawing (recommended)
BlockLayout spans and BlockView height use max(plannedMinutes, 1) with the minimum drawn height applied; the stored value is untouched; a BlockLayoutTests row covers 0 and -15. Effort human ~10min / CC ~2min.
B) No guard
Draw plannedMinutes as stored; non-positive blocks have no height. No effort.

State: approved
Actual answer: A) Clamp for drawing (recommended). D10 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: BlockLayout spans and BlockView height use max(plannedMinutes, 1) with the minimum drawn height applied; stored value untouched; BlockLayoutTests row covers 0 and -15.
History: none

Dispositions (Section 2): C1 accepted (R8, D10); C2 and C3 are factual additions recorded in the plan.

## Section 3: Test review

Framework: Swift Testing (`import Testing`, `@Test`, `#expect`) in the hostless `DailyPlannerTests` target; run with `xcodebuild test` (macOS: `CODE_SIGNING_ALLOWED=NO`).

```
CODE PATHS                                              USER FLOWS
[+] Support/BlockLayout.columns                          [+] Open Today
  ├── [GAP→planned ★★★] empty / single                    ├── [GAP] scroll lands on now (R1)       → seed + manual
  ├── [GAP→planned ★★★] overlap, 3-way, chain cluster     ├── [GAP] now outside range → first block/top → manual
  ├── [GAP→planned ★★★] touching ≠ overlap                └── [★ preview] blocks drawn, columns    → previews
  ├── [GAP→planned ★★★] equal starts, deterministic      [+] Tick a block
  ├── [GAP→planned ★★★] separate clusters keep counts      ├── [GAP→planned ★★★] done → todo leaves backlog
  ├── [GAP→planned ★★★] back-to-back share a column (d.D14)   ├── [GAP→planned ★★★] undo → back in backlog
  └── [GAP→planned ★★★] plannedMinutes 0 / -15 (R8)        ├── [GAP] tick survives relaunch (R2) → seed + manual
[+] Models/Block                                           └── [GAP] VoiceOver toggle action    → manual (design)
  ├── timeline(on:from:) [GAP→planned ★★★]               [+] Minute passes
  │     other days, DST day, anytime (R5), no todo,        ├── [GAP] now-line moves             → preview/manual
  │     moved/backlog/dropped/unknown raw hidden (R3)      └── [GAP] block turns "past"          → covered by isPast test
  ├── markDone / reopen [GAP→planned ★★★]               [+] Midnight
  │     sets/keeps todo.completedAt, other done block (R4) └── [GAP] nowMinute nil until DayClock.refresh → minuteIfToday test
  └── isPast(nowMinute:) [GAP→planned ★★]
[+] Support/TimelineGeometry
  ├── minute(of:) wall-clock on DST day [GAP→planned ★★★]
  ├── visibleSpan clip/nil/23:30+60 [GAP→planned ★★★]
  └── height(forMinutes:) [GAP→planned ★★]
[+] DayClock.currentDate [GAP] → minuteIfToday(clock) test with fixed now
[+] DebugSeed (R6) [GAP] → only seeds an empty store

COVERAGE (after plan): 14/20 paths with ★★+ unit tests; 6 manual/preview (scroll, persistence, VoiceOver, now-line motion)
```

Missing tests added to the plan (required proof of approved behavior, no new choice):
1. `TodayBlocksTests`: `isPast` — open block ending at or before now is past; done is never past; `nowMinute == nil` never past.
   Value: protects=past style only on open blocks before now; fails_when=done blocks or other days get the missed style; why_new=no test covers Block timing; seam=none; no_claim=visual style itself (preview only)
2. `TimelineGeometryTests`: `minuteIfToday(now:today:)` returns nil when `startOfDay(now) != today` (midnight window before `DayClock.refresh`).
   Value: protects=no now-line on the wrong day; fails_when=the guard is dropped; why_new=DayClockTests cover today only; seam=none; no_claim=TimelineView tick timing
3. `TodayBlocksTests`: DebugSeed inserts nothing when the store already has a block; inserts N blocks for `today` into an empty store. DebugSeed lives in `Support/DebugSeed.swift` under `#if DEBUG` so the hostless target compiles it (amends C2: Support, not app root).
   Value: protects=the seed never writes into a real store with data; fails_when=the empty-store guard is removed; why_new=new code; seam=none; no_claim=launch-argument parsing
4. Extend `Store.block(...)` with `plannedMinutes: Int = 30` (S2).

Regression contract carried forward: prior R2 (today branch) proves the TodayView subtitle date via the "Fixed day" preview; TodayView changes keep that preview, now seeded with blocks. Backlog behavior is covered by existing `BacklogTests`; the new done/undo tests assert the backlog membership change.

Tests made obsolete: none.

Dispositions (Section 3): gaps 1–4 added as required proof; no pending test choices.

## Section 4: Performance

- `@Query private var blocks: [Block]` loads every block ever and filters in Swift, now once a minute via `TimelineView`. At ~5 blocks/day that's ~1,800 a year [estimated]: a linear filter plus layout of today's ~10 blocks, well under a millisecond. It matches the existing pattern (`PlaceholderViews.swift:27` PlanView) and the prior decision against dated `@Query` bounds (they freeze at view init). No issue.
- `BlockLayout` is O(n log n) on today's blocks. No issue.
- One `TimelineView(.everyMinute)`, not nested (forum 770311). No issue.

No issues found.

## Outside voice

Codex (gpt-6-astra, read-only, completed) findings:
- O1 Medium: plan Tests "a todo whose block is ticked leaves the backlog; undo brings it back" is wrong. A todo with an open block today is already outside the backlog (`Models/Todo.swift:58`), and reopening keeps it out.
- O2 Medium: the seed's guard "no blocks" lets a store with real todos and zero blocks receive sample data.
- O3 Medium: the DST test reuses `Store.now` built with `Calendar.current` (`DerivedStateTests.swift:11`). In a zone without a 2026-03-29 transition (e.g. UTC), the forbidden `now - startOfDay` also gives 180, so the test can't catch the bug.

Factual corrections (no behavior change, no question):
- O1 confirmed (`Todo.swift:58` `!$0.hasOpenBlock(onOrAfter: today)`). Premise P7 was wrong for today's blocks. Test amended: tick → `todo.isOpen == false` and it stays out of the backlog; undo → `todo.isOpen == true`, still out of the backlog (open block today). A todo whose ticked block was its only block on a past day isn't reachable from Today, so that case is not tested here.
- O3 confirmed. `TimelineGeometry.minute(of:calendar:)` already takes a calendar. The DST test passes an explicit Gregorian calendar in `Europe/Berlin`, builds 03:00 on 2026-03-29 with it, and also asserts `now - startOfDay == 2h` so the fixture really crosses the change. The `minuteIfToday` and `timeline(on:)` tests keep `Calendar.current`, like the rest of the suite.

### R6 (reopened by O2): seed guard
See R6 above for the original record. History: R6 approved A (D8) with guard "no blocks in the store".
Finding: O2, Medium, confidence 9/10, plan R6 accepted scope, reviewer Codex (outside voice)
Plan baseline: R6 approved: seed when the store has no blocks.
Runtime evidence: proposed code only; a store with backlog todos and no blocks is reachable today once quick capture lands (backlog branch).
Comparison grid:

| Choice | Current | A Apply | B Keep | C Investigate | D Defer |
| --- | --- | --- | --- | --- | --- |
| R6 seed guard | no blocks | no Todo and no Block in the store (fetchCount both 0); test adds "todos but no blocks → nothing seeded" | no blocks | none now | unresolved |
| R1–R5, R7, R8 | approved | unchanged | unchanged | unchanged | unchanged |

Question D11:
D11 — Should the debug seed refuse to run whenever the store has any tasks, not just any blocks?
Project/branch/task: worktree-today, Today timeline blocks (debug seed from D8).
ELI10: The debug seed only runs when you pass a special flag. As written, it checks "are there no blocks?", but once quick capture lands you can have real tasks and no blocks yet, and the seed would mix sample tasks into your real backlog. Checking for no tasks and no blocks keeps it to truly empty stores.
Stakes if we pick wrong: sample tasks land in a real backlog on a debug run, and you have to delete them by hand.
Recommendation: A because it's one extra count and it makes the guard match its stated purpose.
Completeness: A=10/10, B=6/10, C=5/10, D=5/10
Net: one more count for a guard that really means empty.
Header: Seed guard
Options:
A) Apply this change (recommended)
Seed only when the store has no Todo and no Block (both fetchCounts 0); add a test that a store with todos and no blocks gets nothing. Effort human ~10min / CC ~2min.
B) Keep this row's current value
Seed whenever there are no blocks, even if real todos exist. No effort.
C) Investigate before choosing
No change now; check during implementation whether any real store can have todos without blocks. Approves no implementation.
D) Defer this proposed change only
Leave the guard question unresolved; R6 otherwise unchanged.

State: approved
Actual answer: A) Apply this change (recommended). D11 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: Seed only when the store has no Todo and no Block (both fetchCounts 0); test that a store with todos and no blocks gets nothing.
History: R6 approved A (D8, auto-decided) with guard "no blocks in the store".

Cross-model: Codex found three issues the native review missed; all three are confirmed against code. O1 and O3 are test corrections; O2 changed R6's guard (D11).

## TODOS.md proposals

### R9: TODO to remove the debug seed
Finding: R6 follow-up, P3, confidence 8/10, reviewer Claude (eng review)
Plan baseline: none (new TODO proposal).
Runtime evidence: `docs/TODOS.md` has no debug/cleanup items.
Comparison grid:

| Choice | Current | A | B | C |
| --- | --- | --- | --- | --- |
| R9 seed cleanup TODO | none | add under Foundation: "Remove `-seedToday` debug seed once Plan Tomorrow can create blocks" | none | delete seed in this PR (contradicts R6) |

Question D12:
D12 — Add a TODO to remove the debug seed once Plan Tomorrow can create blocks?
Project/branch/task: worktree-today, Today timeline blocks.
ELI10: The debug-only sample-data flag exists because nothing can create blocks yet. Once Plan Tomorrow works, it's dead weight. A one-line TODO keeps it from lingering.
Stakes if we pick wrong: a stale debug path stays in the codebase.
Recommendation: A because it costs one line and ties the cleanup to the feature that obsoletes it.
Completeness: A=9/10, B=6/10, C=3/10
Net: one TODO line versus forgetting.
Header: Seed TODO
Options:
A) Add to TODOS.md (recommended)
Add under Foundation: "Remove the -seedToday debug seed (Support/DebugSeed.swift) once Plan Tomorrow can create blocks". What/why/depends-on: Plan step 2 drag to timeline. No effort beyond the line.
B) Skip
No TODO; rely on memory. No effort.
C) Build it now in this PR
Remove the seed in this PR; contradicts R6 (D8/D11), so verification falls back to previews.

State: approved
Actual answer: A) Add to TODOS.md (recommended). D12 auto-decided by the plan-tune adjudicator on 2026-10-31.
Accepted scope: Add under Foundation in docs/TODOS.md: "Remove the -seedToday debug seed (Support/DebugSeed.swift) once Plan Tomorrow can create blocks". Not persisted yet: the user asked to stop before implementation, so the line lands with the implementation commit.
History: none

Approval readiness: PASS. Checked R1 (D3), R2 (D4), R3 (D5), R4 (D6), R5 (D7), R6 (D8, reopened D11), R7 (D9), R8 (D10), R9 (D12); every answer is a plan-tune auto-decision on 2026-10-31. Scope: D2.

## Amended plan (what to implement)

The plan above plus these approved changes:
1. Scroll-to-now fires on the first `onScrollGeometryChange` with non-zero height, then once per `clock.today` (`@State scrolledDay`) (R1).
2. After `markDone`/`reopen`, call `try modelContext.save()`; log failures with `Logger` (R2).
3. `Block.timeline(on:from:)` keeps open and done only (R3). Tick semantics as in "Mark done / undo" (R4). Anytime blocks are filtered out (R5).
4. `Support/DebugSeed.swift` (`#if DEBUG`): with launch argument `-seedToday`, seed ~6 todos/blocks for today only when the store has no Todo and no Block; called from `DailyPlannerApp.init` (R6, D11).
5. The block layer sits in a `GeometryReader` inside `TimelineContent` (R7).
6. Drawing clamps `plannedMinutes` to at least 1 (R8). Heights are true durations and `BlockLayout` uses real spans (design D14 replaces the minimum drawn height and C3). Today's hour range widens to fit any timed block (design D6). `pointsPerHour` scales with Dynamic Type (design D15).
7. New helpers: `TimelineGeometry.minuteIfToday(now:today:calendar:)`, `Block.isPast(nowMinute:)`.
8. Tests as in "Tests", corrected by O1 (backlog membership unchanged by tick; `todo.isOpen` flips) and O3 (explicit Europe/Berlin calendar for the DST minute test), plus Section 3 gaps 1–4.
9. `Store.block(..., plannedMinutes: Int = 30)` (S2).
10. TODOS.md: tick the five items, add the seed-removal TODO (R9).

Files (14, after the design review): `Support/BlockLayout.swift`, `Support/DebugSeed.swift`, `Support/TimelineGeometry.swift`, `Support/TimelineHours.swift`, `Support/DayClock.swift`, `Models/Block.swift`, `Views/DayTimeline.swift`, `Views/BlockView.swift`, `Views/TimelineStyle.swift`, `Views/TodayView.swift`, `DailyPlannerApp.swift`, `DailyPlannerTests/BlockLayoutTests.swift`, `DailyPlannerTests/TodayBlocksTests.swift`, `DailyPlannerTests/TimelineTests.swift` (+ `DerivedStateTests.swift` helper, `docs/TODOS.md`). Run `xcodegen generate` after adding files.

Still open for the design review: minimum drawn height value (plan D3), fully out-of-range blocks (plan D2), past/done/now-line styling, checkbox hit target, VoiceOver.

## NOT in scope

- Anytime strip: R5; it needs its own design pass, and no UI creates blocks yet.
- Drag to move and resize: next slice; it builds on BlockView.
- Tap to open the task: no task detail view exists yet (Backlog §1).
- EventKit calendar events: permissions and a read-only style; its own slice.
- Dated `@Query` for blocks: the volume doesn't need it, and a prior decision rejects bounds that freeze at init.
- Persisting a reviewed-block style: R3 hides those blocks.

## What already exists

- `TimelineGeometry.y(forMinute:)` and `contentHeight`: reused for y and height. `Support/TimelineGeometry.swift:18-26`
- The "timeline" coordinate space and the `verticalInset` formula for scroll-to-now: reused. `Views/DayTimeline.swift:27-31,45`
- `DayClock` injectable `now`: reused through a new `currentDate`. `Support/DayClock.swift:21-25`
- `Todo.isOpen` / backlog filter: unchanged, and its behavior is asserted. `Models/Todo.swift:32,56-60`
- `Store` test fixture: extended. `DailyPlannerTests/DerivedStateTests.swift:7-50`
- The calendar overlap algorithm is standard [Layer 1]; `BlockLayout` implements the common cluster plus greedy-column approach.

## Failure modes

| Path | Realistic failure | Test | Handling | User sees |
| --- | --- | --- | --- | --- |
| Tick → save | save throws | none (view) | logged, in-memory state kept | tick shown; lost on relaunch (silent) |
| Scroll-to-now | fires before layout | none (manual with seed) | R1 waits for geometry | correct position |
| Day filter | wrong day on a DST day | DST test | `Calendar.current` startOfDay | correct blocks |
| Layout | zero duration | R8 test row | clamp | visible block |
| Now-line at midnight | stale `today` | `minuteIfToday` test | nil → no line | no line until refresh |
| Seed | real store polluted | D11 test | todo+block empty guard | nothing seeded |

Critical gaps: 0. The save failure is silent, but it has handling (a log) and the store is local-only, so it isn't critical.

## Worktree parallelization strategy

| Step | Modules touched | Depends on |
| --- | --- | --- |
| Layout + geometry helpers + tests | Support/, DailyPlannerTests/ | — |
| Block filter, done/undo, seed + tests | Models/, Support/, DailyPlannerTests/ | — |
| Views (DayTimeline, BlockView, TodayView, App) | Views/, app root | both above |

Lanes A and B both touch Support/ and DailyPlannerTests/, and the whole change is ~600 lines. Sequential implementation, no parallelization opportunity.

## Implementation Tasks

- [ ] **T1 (P1, human: ~3h / CC: ~15min)** — Support — BlockLayout cluster/column layout on real spans with duration clamp
  - Surfaced by: plan "Column layout", C3, R8
  - Files: DailyPlanner/Support/BlockLayout.swift, DailyPlannerTests/BlockLayoutTests.swift
  - Verify: xcodebuild test (macOS, CODE_SIGNING_ALLOWED=NO)
- [ ] **T2 (P1, human: ~2h / CC: ~10min)** — Support — TimelineGeometry `minute(of:calendar:)`, `minuteIfToday`, `visibleSpan`, `height(forMinutes:)`; `DayClock.currentDate`
  - Surfaced by: plan "Now-line and scroll", O3, Section 3 gap 2
  - Files: DailyPlanner/Support/TimelineGeometry.swift, DailyPlanner/Support/DayClock.swift, DailyPlannerTests/TimelineTests.swift
  - Verify: Europe/Berlin DST test asserts 180 and that the fixture crosses the change
- [ ] **T3 (P1, human: ~2h / CC: ~10min)** — Models — `Block.timeline(on:from:)`, `isPast`, `markDone`/`reopen`
  - Surfaced by: R3, R4, O1, Section 3 gap 1
  - Files: DailyPlanner/Models/Block.swift, DailyPlannerTests/TodayBlocksTests.swift, DailyPlannerTests/DerivedStateTests.swift
  - Verify: tests for filter, DST day, done/undo with a second done block, isOpen flip
- [ ] **T4 (P2, human: ~1h / CC: ~5min)** — Support — DebugSeed with todo+block empty guard, wired in DailyPlannerApp
  - Surfaced by: R6, D11
  - Files: DailyPlanner/Support/DebugSeed.swift, DailyPlanner/DailyPlannerApp.swift, DailyPlannerTests/TodayBlocksTests.swift
  - Verify: tests; launch with -seedToday on simulator and Mac
- [ ] **T5 (P1, human: ~4h / CC: ~20min)** — Views — blocks layer (GeometryReader), BlockView, now-line, scroll-to-now, save on tick, previews
  - Surfaced by: plan Design, R1, R2, R7
  - Files: DailyPlanner/Views/DayTimeline.swift, DailyPlanner/Views/BlockView.swift, DailyPlanner/Views/TodayView.swift
  - Verify: previews (Overlaps, Past and done, Short blocks, Edge of range, AX size); real app with -seedToday
- [ ] **T6 (P2, human: ~5min / CC: ~1min)** — Docs — tick five TODOs, add seed-removal TODO
  - Surfaced by: R9
  - Files: docs/TODOS.md

_No new tasks from Performance._

## Unresolved decisions

None in this review. Design-level choices (minimum height, out-of-range blocks) go to /plan-design-review.

## Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted, 0 unverified premises
- Architecture Review: 1 issue found
- Code Quality Review: 1 issue found
- Test Review: diagram produced, 4 gaps identified
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 1 item proposed to user
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review
- Outside voice: Codex (gpt-6-astra), completed, 3 findings (2 corrections, 1 reopened choice)
- Parallelization: 1 lane, 0 parallel / 3 sequential
- Lake Score: 2/8 (D10 and D11 picked a 10/10 option; D3, D4, D6, D8 and D12 picked the highest-scored option at 9/10; D7 picked 8/10 over the 10/10 anytime strip)

---

# Design review (/gstack-plan-design-review, 2026-10-31)

Target: this file. UI scope: the Today tab (iPhone tab bar, iPad and Mac sidebar). There is no DESIGN.md; the platform conventions are Apple HIG and Calendar's day view. Mockups: none, because the gstack designer has no OpenAI API key ("No OpenAI API key found"); the review is text-only. D-numbers below are this review's own (D1–D17); the eng review's D-numbers are separate.

Setup answers: D1 all 7 passes (auto-decided); D2 run outside voices (auto-decided).

## Design spec (approved, what to implement)

The block layer, now-line and states, with every value living in `Views/TimelineStyle.swift` (D13):

| Element | Spec | Decision |
| --- | --- | --- |
| Block shape | `RoundedRectangle(cornerRadius: 5, style: .continuous)`; 3 pt leading bar; no stroke, no shadow; padding h6 v3 (v1 under 30 min); 2 pt gap between columns, 8 pt trailing inset | D9 |
| Upcoming (open, after now) | fill `accentColor.opacity(0.14)`, bar `accentColor`, title `.subheadline.weight(.medium)` `.primary`, time `.caption2.monospacedDigit()` `.secondary` "9:00 – 9:30" (locale short time) | D9 |
| Current (open, spans now) | as upcoming but fill `accentColor.opacity(0.24)`; `Block.isCurrent(nowMinute:)` tested | D4 |
| Missed (open, ended ≤ now) | fill `Color.secondary.opacity(0.12)`, bar `Color.orange.opacity(0.8)`, title stays `.primary`, still tickable | D10 |
| Done | `checkmark.circle.fill` in accent; fill `Color.secondary.opacity(0.08)`; bar `Color.secondary.opacity(0.4)`; title and time `.secondary`; no strikethrough | D11 |
| Checkbox | `Button` with SF Symbol `circle` / `checkmark.circle.fill`, `.body` size (`.footnote` under 30 min), accent tint; hit area = leading 44 pt × block height via `contentShape`, clipped to the block | D9, D14 |
| Content by size | height ≥ 44 pt and column ≥ 120 pt: title (2 lines) + time below. Otherwise checkbox + 1-line title. Column < 64 pt: checkbox only, title in the VoiceOver label and `.help` (Mac) | D3 |
| Height | real duration (`max(plannedMinutes, 1)`, R8); columns from real start/end, so back-to-back blocks share a column (drops eng note C3 and the 22 pt minimum) | D14 |
| Hour scale | `pointsPerHour` = `@ScaledMetric(relativeTo: .subheadline) 60` in `TimelineContent`, under the existing `accessibility1` cap | D15 |
| Hour range | effective range = Settings range widened to the floor/ceil hours of any of today's timed blocks outside it (Support helper, tested); Settings untouched | D6 |
| Now-line | `Color.red` 1 pt line from the gutter edge across the block area, drawn above block fills and below block text and controls (blocks render as a fill layer and a content layer). The gutter shows the time in a red `Capsule` (`.caption2.weight(.semibold).monospacedDigit()`, white); hour labels within 10 min of now fade to 0. Hidden from VoiceOver | D12 |
| Back to now | toolbar button "Now" (`clock`), visible only when `nowMinute != nil` and the line is outside the visible rect; tap = animated `scrollTo(y:)` to the 1/3 position | D8 |
| Tick feedback | `withAnimation(.snappy(duration: 0.2))` on fill and foreground; symbol replace transition; `.sensoryFeedback(.success)` on iOS when marking done (none on undo); Reduce Motion: opacity only | D7 |
| Empty day | no timed blocks today: centred in the visible area, `.subheadline` `.secondary` "Nothing scheduled today" plus `.footnote` `.tertiary` "Plan your day from the Plan tab."; grid and now-line stay; no button; non-interactive | D5 |
| VoiceOver / keyboard | block = `.accessibilityElement(children: .combine)`, label "title, start to end, state" (done / missed / current / upcoming), one action "Mark done" / "Mark not done"; `accessibilitySortPriority` by start; the grid summary adds "now 14:10" on today; checkbox focusable on Mac (Space toggles); focus stays on the block after a toggle | D16 |

Wide iPad/Mac windows keep full-width columns, as Calendar does (convention, no new decision).

### Screen structure

```
┌ Today ─────────────────────── [Now] ┐   nav title + date subtitle; Now only when line off-screen
│ 13:00 ─────────────────────────────── │
│       ▌○ Write weekly review  ▌○ Call│   missed (gray, amber bar) | short block, 1 line
│ 14:00 ─────────────────────────────── │
│ (14:10)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ │   red pill + 1 pt line under block text
│       ▌● Gym (done, gray)     ▌○ Draft│   done | current (stronger tint)
│ 15:00 ─────────────────────────────── │
│       ▌○ Groceries  16:00 – 16:30    │   upcoming
└───────────────────────────────────────┘
Loudness: now-line > current > upcoming > missed > done > grid
```

### Interaction states

| Feature | Loading | Empty | Error | Success | Partial |
| --- | --- | --- | --- | --- | --- |
| Timeline | none (local store, immediate) | "Nothing scheduled today" over the grid (D5) | n/a | blocks per state table | blocks outside Settings hours extend the range (D6); anytime blocks not shown (eng R5) |
| Tick | n/a | n/a | save failure logged, tick kept in memory (eng R2) | snappy check + haptic (D7) | undo plays the reverse, no haptic |
| Now | n/a | no line when `nowMinute` is nil (other day, before refresh) | n/a | line + pill | line off-screen → Now button (D8) |

### Journey storyboard

| Step | User does | User feels | Plan specifies |
| --- | --- | --- | --- |
| 1 | Opens Today in the morning | oriented: "where am I in the day" | scroll-to-now at 1/3 (eng R1), red pill with the time (D12) |
| 2 | Scans what's next | focused | current block emphasized (D4), title-first content (D3) |
| 3 | Finishes a task, ticks it | small win | snappy check + haptic (D7) |
| 4 | Mis-taps, unticks | safe | exact undo (eng R4), reverse animation (D7) |
| 5 | Comes back at 15:00 after scrolling around | not lost | Now button (D8) |
| 6 | Looks at the afternoon with missed tasks | aware, not scolded | quiet missed style (D10) |
| 7 | Evening, most done | calm closure | done blocks recede (D11) |

5-second: red line and current block. 5-minute: tick and undo feel trustworthy. Long term: the timeline never misstates the schedule (D14, D6).

## Design decision log

| # | Pass | Question | Answer | How |
| --- | --- | --- | --- | --- |
| D3 | 1 IA | Block content by size | A title-first degrade rule | answered by user |
| D4 | 1 IA | Current block emphasis | A emphasize | auto-decided |
| D5 | 2 States | Empty day | A quiet overlay on grid | auto-decided |
| D6 | 2 States | Blocks outside visible hours (plan D2) | A extend range to fit | auto-decided |
| D7 | 3 Journey | Tick feel | A snappy check + haptic | auto-decided |
| D8 | 3 Journey | Back to now | A conditional Now button | auto-decided |
| D9 | 4 Specificity | Block style | A Calendar-style tinted block | auto-decided |
| D10 | 4 Specificity | Missed style | A gray fill + amber bar | auto-decided |
| D11 | 4 Specificity | Done style | A checkmark, gray, no strikethrough | auto-decided |
| D12 | 4 Specificity | Now-line | A line + gutter time pill | auto-decided |
| D13 | 5 Design system | Style home | A TimelineStyle namespace | auto-decided |
| D14 | 6 A11y | Short blocks (plan D3) | A true height, compact layout | auto-decided |
| D15 | 6 A11y | Large text | A scale hour height with text | answered by user |
| D16 | 6 A11y | VoiceOver / keyboard | A full a11y spec | auto-decided |
| D17 | TODO | DESIGN.md TODO | A add to TODOS.md | auto-decided |

Changes to the eng-reviewed plan caused by these answers:
- D14 replaces the 22 pt minimum and the drawn-extent overlap (eng C3). `BlockLayout` uses real spans. Test change: "back-to-back 15-minute blocks at 9:00 and 9:15 share one column" replaces "minimum drawn height makes them overlap".
- D6 replaces "blocks entirely outside are not drawn". New tested helper `TimelineHours.covering(spans:)` (or similar) widens the range. `visibleSpan` still clips at 0:00/24:00 (e.g. 23:30 + 60 min).
- D15: `TimelineGeometry.pointsPerHour` is passed in from a `@ScaledMetric`, which needs no type change.
- New tested helper: `Block.isCurrent(nowMinute:)` (D4).
- New file: `Views/TimelineStyle.swift` (D13). Now 13 files.
- TODOS.md (lands with implementation): "Create DESIGN.md (run /design-consultation) once Backlog capture and Plan Tomorrow have UI; fold TimelineStyle values into it" (D17).

## Design outside voices

Codex (gpt-6-astra, completed) and a Claude subagent (completed). There were no hard rejections. Both flagged the missing block spec, the empty state, hidden out-of-range blocks, the conflict between the 22 pt minimum and tap targets, VoiceOver, and past styling louder than now. Codex verified that the `DayTimeline.swift:15` Dynamic Type cap covers the whole subtree, which led to D15. Litmus: 3 confirmed passes (4, 7, and no hard rejections), 1 confirmed fail (3: not scannable by headlines alone; mitigated by D3, D4 and the time pill), 4 disagreements (1, 2, 5, 6), all addressed by D5, D12, D9 and D7.

Not adopted: Codex's chronological-list fallback for narrow or large-text layouts. D3's degrade rule plus D15's scaling cover it with one layout. The subagent's "revert the tick on save failure" was not adopted either; it contradicts eng R2, and the store is local-only. Neither was asked as its own question; both are recorded here.

## NOT in scope (design)

- Anytime count hint ("2 anytime not shown"): anytime blocks can't be created yet (eng R5); the strip gets its own design pass.
- Per-project block colors: v1 has no projects (SPEC "Out of scope").
- Tap-to-open, hover and pressed states on the block body: the detail view doesn't exist yet, so the body stays inert.
- Visual mockups: the designer has no API key; run `/design-review` on the built screen instead.

## What already exists (design)

- Hour grid styling: `.caption` `.monospacedDigit()` `.secondary` labels, `.separator` hairlines, `@ScaledMetric` gutter and inset, `accessibility1` cap. `DayTimeline.swift:15-31,59-83`
- Accent color asset: `Assets.xcassets/AccentColor.colorset` (global accent).
- The `RootView` tab and sidebar shell; Today lives in a `NavigationStack`, so the toolbar is available for the Now button.

## Design Review Completion Summary

```
  +====================================================================+
  |         DESIGN PLAN REVIEW — COMPLETION SUMMARY                    |
  +====================================================================+
  | System Audit         | no DESIGN.md; UI scope: Today tab           |
  | Step 0               | 4/10 initial; all 7 passes                  |
  | Pass 1  (Info Arch)  | 4/10 → 8/10 after fixes                     |
  | Pass 2  (States)     | 3/10 → 8/10 after fixes                     |
  | Pass 3  (Journey)    | 4/10 → 8/10 after fixes                     |
  | Pass 4  (AI Slop)    | 2/10 → 8/10 after fixes                     |
  | Pass 5  (Design Sys) | 3/10 → 8/10 after fixes                     |
  | Pass 6  (Responsive) | 2/10 → 8/10 after fixes                     |
  | Pass 7  (Decisions)  | 2 resolved (plan D2, D3), 0 deferred        |
  +--------------------------------------------------------------------+
  | NOT in scope         | written (4 items)                           |
  | What already exists  | written                                     |
  | TODOS.md updates     | 1 item proposed (accepted)                  |
  | Approved Mockups     | 0 generated, 0 approved (no API key)        |
  | Decisions made       | 15 added to plan                            |
  | Decisions deferred   | 0                                           |
  | Overall design score | 2/10 → 8/10                                 |
  +====================================================================+
```

Why not 10: no mockups, and the values are unverified on a rendered screen (light/dark, Increase Contrast, a 4-way overlap on the smallest iPhone). Run `/design-review` after implementation.

Unresolved design decisions: none.

## Design implementation tasks

- [ ] **DT1 (P1, human: ~2h / CC: ~10min)** — Views — TimelineStyle namespace and BlockView states (upcoming, current, missed, done), content degrade rule, compact short blocks, 44 pt checkbox target
  - Surfaced by: Pass 1, 4, 6 (D3, D4, D9–D11, D13, D14)
  - Files: DailyPlanner/Views/TimelineStyle.swift, DailyPlanner/Views/BlockView.swift
  - Verify: previews for each state, short block, 3-column iPhone width, dark mode
- [ ] **DT2 (P1, human: ~2h / CC: ~10min)** — Views — now-line pill and layering, Now button, scaled hour height
  - Surfaced by: Pass 3, 4, 6 (D8, D12, D15)
  - Files: DailyPlanner/Views/DayTimeline.swift, DailyPlanner/Views/TodayView.swift
  - Verify: previews at default, xxxLarge, accessibility1; seeded app: scroll away, Now appears, tap returns
- [ ] **DT3 (P1, human: ~1h / CC: ~10min)** — Support/Models — effective hour range helper, `isCurrent`, real-span layout tests
  - Surfaced by: Pass 2, 6 (D4, D6, D14)
  - Files: DailyPlanner/Support/TimelineHours.swift, DailyPlanner/Models/Block.swift, DailyPlanner/Support/BlockLayout.swift, tests
  - Verify: xcodebuild test
- [ ] **DT4 (P2, human: ~1h / CC: ~10min)** — Views — empty day overlay, tick animation and haptic, VoiceOver and keyboard spec
  - Surfaced by: Pass 2, 3, 6 (D5, D7, D16)
  - Files: DailyPlanner/Views/DayTimeline.swift, DailyPlanner/Views/BlockView.swift
  - Verify: unseeded launch shows the overlay; VoiceOver reads "Gym, 13:45 to 14:30, done" with a Mark not done action; Reduce Motion
- [ ] **DT5 (P3, human: ~2min / CC: ~1min)** — Docs — DESIGN.md TODO line (D17)
  - Files: docs/TODOS.md

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | Codex via `/plan-eng-review` | Independent 2nd opinion | 1 | issues_found | 3 findings, all resolved |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | ISSUES OPEN | 6 issues, 0 critical gaps |
| Design Review | `/plan-design-review` | UI/UX gaps | 1 | ISSUES OPEN | score: 2/10 → 8/10, 15 decisions |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** Codex plan-review phase completed (3 Medium findings, all resolved). Design phase: Codex completed and a Claude subagent completed (6 and 12 findings, folded into D3–D16).
- **CROSS-MODEL:** Codex and the Claude subagent agree on the main design gaps (block spec, empty state, out-of-range blocks, short-block targets, VoiceOver, past styling). They disagree on 4 of 7 litmus checks, all addressed. In the eng phase, Codex alone caught three test and guard errors.
- **VERDICT:** No review CLEAR. Eng (6 issues) and Design (8/10) findings are all mapped into the plan with 0 unresolved decisions. The status stays issues_open because the fixes are planned work, not done work. Eng review required.

NO UNRESOLVED DECISIONS
