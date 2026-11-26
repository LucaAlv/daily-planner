# Auto-scroll at the top edge during a backlog drag (Mac)

TODOS.md "Auto-scroll during a backlog drag". Spike S6
(`plan-tomorrow.md`): during a system drag the iOS timeline auto-scrolls by
itself, above the iPhone drawer too. On the Mac it scrolls at the bottom edge
but not at the top, so a time above the visible area can't be reached in one
drag.

## Goal

On the Mac, a backlog row held near the top edge of a timeline that takes
drops scrolls it up. The bottom edge stays the system's, so nothing scrolls
twice. iOS is unchanged.

## What exists and is reused

- `Support/EdgeAutoScroll.swift`: zone depth, quadratic speed, frame offset,
  `canScroll`, `frameBase`. Block drags use all of it.
- `Views/DayTimeline.swift`: the frame clock (`isAutoScrolling` plus
  `TimelineView(.animation)`), `followEdge`, `autoScrollFrame`, and
  `onAutoScroll` into `position.scrollTo(y:)`. This path is keyed to
  `lift.liftedID`.
- `TimelineDropDelegate`: `dropUpdated`, `dropExited` and `performDrop`.
  `DropInfo.location` is in scroll-content space (spike S1).

## Changes

### 1. `EdgeAutoScroll` (logic, test-first)

A backlog drag differs from a block drag in three ways:

- **Top edge only.** It never scrolls down, in the bottom zone or past it.
  The system already does, so the view can't scroll twice.
- **Full-depth zone at once.** A block drag that starts in a zone waits until
  the pointer moves toward the edge. A backlog drag starts outside the
  timeline and can enter it sideways, straight into the top zone, so it
  scrolls from its first sample. It then has no history: each drop update
  builds a fresh value.
- **Content-space pointer.** It is built from `DropInfo.location.y` and the
  scroll offset (`visible y = content y - offset`).

Interface:

- `static func backlogDrag(atContentY:offset:visibleHeight:) -> EdgeAutoScroll`
- `func contentY(atOffset:) -> CGFloat`: where the still pointer is over the
  content once the view has scrolled to `offset`. It isn't held inside the
  visible area, so the ghost agrees with what a release there would do.
- A private flag that turns the bottom zone off. `velocity` must check it
  before the bottom comparison: with a bottom reach of 0, a pointer past the
  bottom edge would still count as inside.

`offset(after:from:maxOffset:)`, `canScroll(from:maxOffset:)` and
`frameBase` are used as they are.

### 2. `DayTimeline.swift` (wiring, Mac only)

- `TimelineDropDelegate` gets `report: (DropEvent) -> Void`: `dropEntered`
  sends `entered`; an accepted `dropUpdated` sends `moved` with
  `info.location.y`; `dropExited` and a refused update send `left`;
  `performDrop` sends `dropped`.
- `TimelineContent.followDrop(_:)` has an `#if os(macOS)` body, so iOS does
  nothing. It feeds `tracker.backlog` (a `BacklogDragScroll`, which holds the
  `EdgeAutoScroll` or nil) and calls `followEdge()`. It leaves `isDragging`
  alone, so the scroll view stays enabled and the system's bottom auto-scroll
  keeps working.
- Found while probing: SwiftUI calls `dropUpdated` once more after
  `performDrop`, with the dragged task still set. That restarted the scroll
  after the drop. `BacklogDragScroll` (in `EdgeAutoScroll.swift`, test-first)
  ignores updates after a drop until the next `dropEntered`.
- `followEdge()` and `autoScrollFrame(at:)` branch on `lift.liftedID`: a
  lifted block runs today's path unchanged; otherwise the backlog branch runs.
- A backlog frame stops unless the pointer is still tracked, `drop.hover` is
  still set (on macOS 26 and later a cancelled drag clears it, `DragEndReader`)
  and `canScroll` is true. Otherwise it
  scrolls with `onAutoScroll`, then moves `hoverStart` to the minute now under
  the pointer, so the ghost and pill follow the grid sliding under a still
  pointer.
- Both branches share one frame step (frame base, elapsed time, next offset),
  so the two drags can't drift apart. The block branch's guards and its lift
  update stay as they are (R2).
- The drop-ghost start is computed in one place for the delegate and the
  frame (content y to `BlockDrag.placedStart`).
- The ghost's step animation is off while auto-scrolling, as the block ghost
  and the pill already are.

```
pointer over grid (Mac)
  dropUpdated ── info.location.y ──> followDrop ──> tracker.backlog.edge = backlogDrag(y, offset, h)
                                                     followEdge() ── canScroll up? ──> isAutoScrolling
  frame clock ──> autoScrollFrame ──> lifted block? ── yes ──> block path (unchanged)
                                       └─ no ──> offset up ──> onAutoScroll ──> hoverStart = start under pointer
  dropExited / refused ──> edge = nil, clock off
  performDrop ──> edge = nil, clock off, later updates ignored until dropEntered
  top of content reached ──> canScroll false ──> clock off
```

## Scope

- The Anytime strip, the bottom edge and block drags are not touched.
- Applies to every Mac timeline that takes backlog drops: Plan's planning
  page and the Timeline tab (the backlog bubble). Both use `DayTimeline.drop`.
- No new setting, no new file in `Support/`, no `project.yml` change.
- Files owned by the parallel capacity-hours work are not touched.

## Tests

Seam: `EdgeAutoScroll`'s public interface (the task names it). In
`DailyPlannerTests/EdgeAutoScrollTests.swift`:

- the top zone scrolls up from the first sample, at the same speed as a block
  drag at that depth;
- the bottom zone and past the bottom edge don't scroll;
- the zone follows the visible area: the same content y scrolls or not
  depending on the offset;
- nothing scrolls at the top of the content;
- `contentY(atOffset:)` moves with the offset under a still pointer, and stays
  unheld above the visible area;
- block drags keep both edges (the existing tests);
- an update after a drop doesn't bring the edge back, the next drag does, and
  a drag that left scrolls again on its next update.

The wiring is in a view, which the hostless test bundle doesn't compile. It is
checked by building both platforms and by driving the running Mac app, on a
store that isn't the real synced one:

- a still backlog drag in the top zone scrolls to the top of the day (R3
  probe: log callback timing, offset and rebuilt visible y; not committed);
- a backlog drag in the bottom zone gets no scroll from this code;
- a block drag still scrolls at both edges, at the same speed, and stops at
  the ends (R2).

What can't be driven is reported as unverified. So are `dropExited` for a
cancelled drag (R1), a release during a scroll (R4; after a hitch the gap
could be about four 15-minute slots) and wheel input during a drag (R5).

```
CODE PATHS                                         USER FLOWS
[+] EdgeAutoScroll                                  [+] Drag a backlog row to an earlier time
  ├── backlogDrag(...)                                ├── [GAP, drive] hold at top, day scrolls up
  │   ├── [GAP, unit] top zone, from first sample     ├── [GAP, drive] release creates the block
  │   ├── [GAP, unit] bottom zone and past it         └── [GAP, hand] cancel over the grid (R1)
  │   └── [GAP, unit] content y minus offset        [+] Drag a block (existing)
  ├── contentY(atOffset:) [GAP, unit]                 └── [GAP, drive] both edges unchanged (R2)
  └── block-drag rules    [★★★ TESTED] EdgeAutoScrollTests
[+] DayTimeline (view, no hostless test)
  ├── followDrop / followEdge branch   [GAP, drive]
  └── backlog frame step and ghost     [GAP, drive]
```

## Failure modes

| Failure | Handling |
|---|---|
| A drag is cancelled over the grid with no `dropExited` | On macOS 26+ the frame stops once `drop.hover` clears. On macOS 15 nothing clears it: it scrolls to the top of the day at most and stops there (R1) |
| Something else moves the view mid-frame (wheel, new start hour) | `frameBase` resyncs to the real offset when the move is over 30 pt; a smaller one is overwritten while the pointer holds in the zone |
| `location.y` lags the offset by a frame | The error is one frame's travel: 10 pt at full speed and 60 fps, up to 60 pt after a hitch (`maxElapsed`). Unverified (R3) |
| The system starts scrolling at the top in a later macOS | Both would scroll up; frames build on the requested offset and resync past 30 pt |

## NOT in scope

- iOS auto-scroll (the system's, unchanged).
- A faster or slower system bottom auto-scroll.
- Dragging between two Mac windows (its own TODO).

## Review results

Architecture: no new module or boundary, so no second shape is needed. No
issues beyond the outside voice's R3 and R4.

Code quality, both folded into the wiring above:
- [INFORMATIONAL] (9/10) `DayTimeline.swift:484` a `tracker.drop` field would
  read like the view's `drop` property; named `dropEdge` (built as
  `tracker.backlog`, a `BacklogDragScroll`).
- [INFORMATIONAL] (9/10) `DayTimeline.swift:1219` `let elapsed = tracker.lastFrame...`
  would be copied into the backlog branch; one shared frame step.

Tests: R2 (block-drag regression proof).

Performance: no issues. The frame clock runs only in the top zone; a drop
update builds one small value and writes view state only on a change.

Scope challenge: 4 files of code, tests and docs, no new class, so no
complexity question. One finding, R1 (the cancel signal exists only on macOS
26+). No new pattern to research.

What already exists: see "What exists and is reused". Parallelization:
sequential implementation, no parallelization opportunity. TODOs proposed:
none.

## Implementation Tasks

- [x] **T1 (P1, human: ~1h / CC: ~10min)** — EdgeAutoScroll — backlog-drag value, test-first
  - Surfaced by: the task and Test review
  - Files: `DailyPlanner/Support/EdgeAutoScroll.swift`, `DailyPlannerTests/EdgeAutoScrollTests.swift`
  - Verify: the macOS test command in CLAUDE.md
- [x] **T2 (P1, human: ~2h / CC: ~15min)** — DayTimeline — Mac wiring with one shared frame step, block branch unchanged
  - Surfaced by: Code quality and R2
  - Files: `DailyPlanner/Views/DayTimeline.swift`
  - Verify: build macOS and iOS
- [x] **T3 (P1, human: ~2h / CC: ~30min)** — running app — probe R3 and drive block and backlog drags
  - Surfaced by: R2, R3
  - Files: none committed
  - Verify: probe log
- [x] **T4 (P2, human: ~10min / CC: ~2min)** — docs — tick the TODOS.md box
  - Surfaced by: the task
  - Files: `docs/TODOS.md`
  - Verify: diff

## Reality rows

| Premise | Claim | Receipt | Verdict |
|---|---|---|---|
| P1 | The Mac scrolls at the bottom edge but not the top | `docs/plans/plan-tomorrow.md:1058` | recorded spike on a scratch screen, by hand; not re-measured on today's layout |
| P2 | `DropInfo.location` is in content space | `DailyPlanner/Views/DayTimeline.swift:1372` | holds (spike S1) |
| P3 | Block auto-scroll is keyed to `lift.liftedID` | `DailyPlanner/Views/DayTimeline.swift:1213` | holds |
| P4 | A cancelled drag clears `drop.hover` | `DailyPlanner/Views/TimelineTab.swift:366` | only on macOS 26+; corrected |

REALITY: premise-table finding one premise corrected, unverified=1 (P1) DailyPlanner/Views/TimelineTab.swift:366
REALITY: already-done pass origin/main equals HEAD and no commit adds a top-edge backlog scroll docs/TODOS.md:110
REALITY: surface-check pass no CLI flag or route; the DropDelegate calls used already exist DailyPlanner/Views/DayTimeline.swift:1398
REALITY: binding-decisions pass the branch decision search returned none; no project rule is reversed CLAUDE.md:1
REALITY: numbers finding the 10 pt lag bound was 60 pt after a hitch [measured: EdgeAutoScroll.maxElapsed x maxSpeed] DailyPlanner/Support/EdgeAutoScroll.swift:36
REALITY: deferred-asks pass no linked issue docs/TODOS.md:110
REALITY: pr-count pass no PR is opened by this task; one branch docs/TODOS.md:110

## Completion summary

- Step 0: Scope Challenge — scope accepted as-is
- Reality rows: 7/7 applicable rows emitted, 1 unverified premise
- Architecture Review: 0 issues found
- Code Quality Review: 2 issues found
- Test Review: diagram produced, 1 gap decision (R2)
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 0 items proposed to user
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 1 in this review (R3 remedy, waiting on the probe)
- Outside voice: codex, completed, 3 findings (R3, R4, R5)
- Parallelization: 1 lane, sequential
- Lake Score: N/A (one Completeness-scored answer, D2, picked 8/10)

## Probe results (after implementation)

A throwaway Debug build, never committed, under its own bundle ID and a
redirected home folder, so no real store was touched. It sent a made-up
`NSDraggingInfo` to the app's own drop destination and read the real scroll
view's offset. That is not a hand-held system drag.

| Case | Result |
|---|---|
| `main`, held 20 pt below the top | no scroll |
| Changed, same, updates every 50 ms | scrolls to 0 at about 180 pt/s and stops |
| Changed, same, no further updates | the frame clock alone scrolls to 0 |
| Held in the bottom zone, `main` and changed | no scroll in either: the probe does not trigger the system's bottom scroll |
| Leaving mid-scroll | stops at once |
| Release mid-scroll (R4), 4 runs | the block starts where the last ghost was |
| Release, then a second drag | no movement after the drop; the second drag scrolls |
| Block drag (R2) | not driven: simulated mouse events never lifted a block, on `main` either |

R3: over 82 updates the rebuilt visible y was 20 pt in most, and up to 10.5 pt
lower on screen in a few (6 in one run, 1 in another): about one frame's
travel, toward slower scrolling. It stayed inside the 44 pt zone and the scroll
never stopped. No remedy was added. A hand-held drag is unverified.

By the code, the late update also calls `drop.onHover(true)` and sets
`hoverStart` after a drop, on `main` too. Not changed here.

## Decision ledger

### R1: what stops the scroll if a cancelled drag sends no exit
Finding: 1, INFORMATIONAL, confidence 8/10, `DailyPlanner/Views/TimelineTab.swift:366` (Claude, Scope Challenge premise table)
Plan baseline: the original proposal: stop on `dropExited`, `performDrop`, a refused update, a cleared `drop.hover` or the top of the day. No other guard.
Runtime evidence: `TimelineTab.swift:366` `if #available(iOS 27.0, macOS 26.0, *)` guards the only end-of-drag signal; `project.yml` sets `MACOSX_DEPLOYMENT_TARGET: "15.0"`. Whether SwiftUI calls `dropExited` for a drag cancelled over the grid is unknown (`TODOS.md` records it as not checked).
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| R1 stop after a cancel with no exit | proposed, pending | no extra guard: stops at the top of the day | each frame also stops once the primary mouse button is up |
| Top edge only, full depth at once | original proposal | unchanged | unchanged |
| Bottom edge left to the system | task requirement | unchanged | unchanged |

Question D1:
D1 — What should stop the top-edge scroll if a cancelled drag sends no exit?
Project/branch/task: daily-planner, claude/competent-chaplygin-e610ff, Mac top-edge auto-scroll during a backlog drag.
ELI10: While you hold a dragged task near the top, the app scrolls by itself until it hears the drag left or ended. If you cancel a drag over the timeline, it isn't verified that the app hears about it; on macOS 15 there is no second signal. The worst case is that the day keeps scrolling up to its first hour and stops there.
Stakes if we pick wrong: either a rare cancelled drag leaves the timeline at the top of the day, or an extra mouse-state check stops scrolling in cases where the drag is still alive.
Recommendation: A because the failure is bounded and harmless, and the extra guard would not catch an Esc cancel while the button is still held.
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Keep it bounded (recommended)
  ✅ No AppKit call in the view; the scroll uses only signals the drop delegate already gets
  ✅ Worst case is limited: the scroll ends at the top of the day and the frame clock turns off
  ❌ On macOS 15, if no exit arrives, a cancelled drag scrolls the day to its first hour
B) Check the mouse button
  ✅ Stops within one frame once the primary mouse button is released, on every macOS version
  ✅ Does not depend on whether SwiftUI reports an exit for a drag cancelled over the grid
  ❌ An Esc cancel with the button still held keeps scrolling anyway, and drag-lock input is untested
Net: a small, bounded oddity in a rare cancel versus a second source of truth for whether a drag is alive.
Header: Cancel stop
Options:
A) Keep it bounded (recommended)
No extra guard. Stops on exit, drop, refusal, cleared hover or the top of the day. ✅ Uses only the drop delegate's signals. ✅ Worst case ends at the top of the day. ❌ On macOS 15 a cancel with no exit scrolls the day to its first hour. Effort: none. Risk: low. Maintenance: none. Top edge only, full depth at once, and the system's bottom edge stay as proposed.
B) Check the mouse button
Each backlog frame also stops once the primary mouse button is up (NSEvent.pressedMouseButtons). ✅ Stops at release on every macOS version. ✅ Needs no exit report. ❌ Misses an Esc cancel while the button is held; drag-lock input untested. Effort: human ~30 min / CC ~5 min. Risk: low to medium. Maintenance: one AppKit call. Top edge only, full depth at once, and the system's bottom edge stay as proposed.

State: approved
Actual answer: A) Keep it bounded (recommended); D1, auto-decided by the plan-tune adjudicator hook
Accepted scope: no extra guard. The final report says that `dropExited` for a cancelled drag is still unverified.
History: none

### R2: regression proof for block-drag auto-scroll
Finding: 2, CRITICAL (regression rule), confidence 9/10, `DailyPlanner/Views/DayTimeline.swift:1195` and `:1211` (Claude, Test review)
Plan baseline: the original proposal: `followEdge()` and `autoScrollFrame(at:)` branch on `lift.liftedID`; existing `EdgeAutoScrollTests` cover the block rules.
Runtime evidence: `:1213` `guard let edge = tracker.edge, let start = tracker.start, let id = lift.liftedID, start.id == id,`. The test bundle compiles only `Models` and `Support` (`project.yml`), so no test runs either function. Not run in the app yet.
Comparison grid:

| Choice | Current | A | B |
|---|---|---|---|
| R2 proof that block drags still auto-scroll | logic tests only, pending | block code kept in its own branch, logic tests, plus a driven check of a block drag at both edges in the running Mac app | A's tests, plus the choice of which drag drives the frame moves into `Support` with unit tests |
| R1 cancel stop | no extra guard (D1) | unchanged | unchanged |
| Block-drag behaviour | unchanged (task) | unchanged | unchanged |

Question D2:
D2 — How should we prove block dragging still scrolls at both edges?
Project/branch/task: daily-planner, claude/competent-chaplygin-e610ff, Mac top-edge auto-scroll during a backlog drag.
ELI10: Dragging a block already scrolls the day near both edges. The new backlog scroll shares two functions with it, and the unit tests cannot run view code. We must keep the old behaviour: same speed, both edges, and it stops at the ends.
Stakes if we pick wrong: moving a block near an edge could silently stop scrolling.
Recommendation: A because the choice between the two drags is one condition, and running the app checks the real view while a unit test of that condition would not.
Completeness: A=8/10, B=9/10
Pros / cons:
A) Isolate and drive it (recommended)
  ✅ The block-drag lines stay as they are, in their own branch, so a reviewer can see they did not change
  ✅ Checks the real view in the running Mac app at both edges, which no hostless test can do
  ❌ The app check is a one-off; nothing automated guards the branch in later changes
B) Extract the choice too
  ✅ An automated test would fail if a later change made a backlog pointer override a lifted block
  ✅ Keeps the same app check as A, so the real view is still exercised once by hand
  ❌ Adds a type to Support whose only job is one if-condition, and the test mirrors the code
Net: a one-off check of real behaviour against a permanent test of one condition.
Header: Block drags
Options:
A) Isolate and drive it (recommended)
Keep the block code in its own branch; keep the EdgeAutoScroll block tests; drive a block drag at both edges in the running Mac app, if it can be driven, and say so if not. ✅ Checks the real view. ✅ Block lines stay unchanged. ❌ No automated guard for the branch. Effort: human ~30 min / CC ~10 min. Risk: low. Maintenance: none. D1 and block behaviour unchanged.
B) Extract the choice too
A, plus move "which drag drives the frame" into Support with unit tests. ✅ Automated guard for the branch. ✅ Same app check. ❌ A type for one condition, tested by restating it. Effort: human ~1 h / CC ~15 min. Risk: low. Maintenance: one small type. D1 and block behaviour unchanged.

State: approved
Actual answer: A) Isolate and drive it (recommended); D2, auto-decided by the plan-tune adjudicator hook
Accepted scope: the block-drag code stays in its own branch; the `EdgeAutoScroll` block tests stay; a block drag is driven at both edges in the running Mac app (both directions, same speed, stops at the ends), on a store that isn't the real synced one. If it can't be driven, the report says block auto-scroll is unverified in the running app.
History: none

### R3: how the pointer's visible position is kept during a custom scroll
Finding: OV1, CRITICAL (outside P1), confidence 5/10, `DailyPlanner/Views/DayTimeline.swift:296` (Codex outside voice). Medium confidence, verify this is actually an issue.
Plan baseline: the original proposal and the task: visible y = `DropInfo.location.y` minus the scroll offset, kept between updates.
Runtime evidence: `:296` `.onScrollGeometryChange(for: CGFloat.self) { scroll in` sets the offset apart from the drop callbacks. `plan-tomorrow.md` S1 shows Mac locations line up after a scroll; callback timing during a custom scroll is unknown.
Comparison grid:

| Choice | Current | A | B | C | D |
|---|---|---|---|---|---|
| R3 pointer position | content y minus offset, proposed | read the pointer from AppKit window coordinates instead | content y minus offset | unchanged until a probe in the running app; remedy pending | proposal unresolved |
| R1, R2 | approved (D1, D2) | unchanged | unchanged | unchanged | unchanged |

Question D3:
D3 — Should the pointer position come from somewhere other than the drop location?
Project/branch/task: daily-planner, claude/competent-chaplygin-e610ff, Mac top-edge auto-scroll during a backlog drag.
ELI10: The app works out where the pointer is on screen by taking the drop position inside the long day view and subtracting how far the view has scrolled. Those two numbers update separately. If they ever disagree while it scrolls, the app could think the pointer left the top zone and stop too early.
Stakes if we pick wrong: scrolling stutters or stops while the task is still held at the top.
Recommendation: C because the mismatch is unproven and a probe of the running app settles it without adding AppKit code on a guess.
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Apply this change
  ✅ Removes the dependence on two values updating in step during a scroll
  ✅ The pointer position would stay right even if drop callbacks arrive late
  ❌ Adds AppKit coordinate conversion to the view for a problem nobody has seen
B) Keep current value
  ✅ Matches the task's instruction and uses only what the drop delegate provides
  ✅ No extra code or platform calls beyond the plan as it stands today
  ❌ Leaves the timing assumption unchecked until someone drags by hand
C) Investigate first (recommended)
  ✅ Measures the real view: a still pointer in the top zone, logging the rebuilt position each update
  ✅ No remedy is written unless the log shows the position drifting out of the zone
  ❌ A probe with a synthetic drag is not the same as a hand-held system drag
D) Defer this change
  ✅ Keeps the diff small while the rest of the feature goes ahead unchanged
  ✅ The question stays recorded as open in the report for a later pass
  ❌ The high-severity concern would ship with no evidence either way
Net: guess at a fix now, or measure first.
Header: Pointer
Options:
A) Apply this change
Read the pointer from AppKit window coordinates. ✅ No two-value dependence. ✅ Tolerates late callbacks. ❌ AppKit conversion for an unseen problem. Effort: human ~3 h / CC ~20 min. Risk: medium. Maintenance: platform code. D1 and D2 unchanged.
B) Keep current value
Content y minus offset. ✅ Follows the task. ✅ No extra code. ❌ Timing stays unchecked. Effort: none. Risk: medium. Maintenance: none. D1 and D2 unchanged.
C) Investigate first (recommended)
Bounded probe in a temporary Debug build of the running Mac app, not committed: hold a pointer still in the top zone and log the rebuilt visible y on each drop update until the top of the day. The computation stays as proposed and the remedy stays pending. ✅ Measures the real view. ✅ No speculative code. ❌ A synthetic drag is not a hand drag. Effort: human ~2 h / CC ~20 min. Risk: low. Maintenance: none. D1 and D2 unchanged.
D) Defer this change
Leave this proposal unresolved; nothing else changes. ✅ Small diff. ✅ Recorded as open. ❌ Ships with no evidence. Effort: none. Risk: medium. Maintenance: none. D1 and D2 unchanged.

State: pending
Actual answer: C) Investigate first; D3, auto-decided by the plan-tune adjudicator hook
Accepted scope: an uncommitted probe in a Debug build of the running Mac app, on a store that isn't the real synced one: log callback timing, offset and rebuilt visible y with a still pointer, and whether updates keep arriving. The computation stays as proposed; no remedy is approved. If a synthetic drag can't drive it or doesn't behave like a hand drag, report it as unverified.
History: probe run, see Probe results; no remedy proposed on that evidence. Left pending: a hand-held drag is unverified.

### R4: which position wins if the drag is released mid-scroll
Finding: OV2, INFORMATIONAL, confidence 6/10, `DailyPlanner/Views/DayTimeline.swift:1413` (Codex outside voice). Medium confidence, verify this is actually an issue.
Plan baseline: the original proposal: the frame sets the ghost from the offset it requests in the same update; `performDrop` keeps taking the minute from `DropInfo.location`.
Runtime evidence: `:1413` `let minute = minute(of: info)`. A block drag does the same today: frames use the requested offset (`:1225`), release reads the actual one (`:1161`). The plan's 10 pt bound is wrong: `maxElapsed` 0.1 s allows 60 pt in a hitch frame (factual correction, applied to the failure table). Release behaviour unknown.
Comparison grid:

| Choice | Current | A | B | C | D |
|---|---|---|---|---|---|
| R4 minute a release uses | `DropInfo.location`, proposed | the ghost's own start replaces it on the Mac | `DropInfo.location`, ghost set with the requested offset | unchanged until release-during-scroll is probed | proposal unresolved |
| R1, R2, R3 | D1, D2 approved; R3 probe (D3) | unchanged | unchanged | unchanged | unchanged |

Question D4:
D4 — If a task is released while the day is still scrolling, which position should win?
Project/branch/task: daily-planner, claude/competent-chaplygin-e610ff, Mac top-edge auto-scroll during a backlog drag.
ELI10: While the day scrolls, the dashed preview shows where the task would start. On release, the app works that out again from the pointer's real position. For a split second the two can differ if the scroll hasn't been drawn yet, and times snap to 15 minutes.
Stakes if we pick wrong: the task lands one slot or more away from the preview.
Recommendation: B because preview and scroll change in the same screen update, and the real pointer position is what the drop uses today and what block dragging already does.
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Apply this change
  ✅ The task always lands exactly where the dashed preview last showed it
  ✅ No dependence on whether the drop location already reflects the latest scroll
  ❌ Changes the drop path, and a stale preview would then decide where the task lands
B) Keep current value (recommended)
  ✅ The drop keeps using the system's own pointer position, unchanged from today
  ✅ Preview and scroll are set together, so what is on screen matches what is drawn
  ❌ A release between a scroll request and its drawing could differ by one slot
C) Investigate first
  ✅ Would show whether a release during a scroll ever lands away from the preview
  ✅ Reuses the probe setup that the previous decision already asks for
  ❌ A synthetic release may not hit the narrow window a real one could
D) Defer this change
  ✅ Leaves the drop path alone while the rest of the feature goes ahead
  ✅ The question stays visible in the report for whoever tries it by hand
  ❌ Nobody checks where a mid-scroll release lands before it ships
Net: trust the system's pointer at release, or trust the preview.
Header: Release
Options:
A) Apply this change
On the Mac a release uses the ghost's start. ✅ Lands where shown. ✅ No timing dependence. ❌ A stale ghost would decide the drop. Effort: human ~2 h / CC ~15 min. Risk: medium. Maintenance: a second drop path. Other decisions unchanged.
B) Keep current value (recommended)
Release keeps reading DropInfo.location; the ghost is set together with the requested offset. ✅ Drop path unchanged. ✅ Ghost and scroll set together. ❌ A sub-frame release could differ by a slot. Effort: none. Risk: low. Maintenance: none. Other decisions unchanged.
C) Investigate first
Probe a release during a scroll in the running app and compare the placed start with the ghost; remedy pending. ✅ Evidence. ✅ Reuses the probe. ❌ May miss the window. Effort: human ~1 h / CC ~10 min. Risk: low. Maintenance: none. Other decisions unchanged.
D) Defer this change
Leave this proposal unresolved. ✅ Drop path untouched. ✅ Recorded. ❌ Unchecked. Effort: none. Risk: low. Maintenance: none. Other decisions unchanged.

State: approved
Actual answer: B) Keep current value; D4, auto-decided by the plan-tune adjudicator hook
Accepted scope: `performDrop` is unchanged. Release during a scroll is reported as unverified; after a hitch the gap could be 60 pt, about four 15-minute slots at 60 pt an hour. If the R3 probe runs, it also logs the release position against the ghost's start, without changing the design.
History: none

### R5: a wheel scroll during the backlog auto-scroll
Finding: OV3, INFORMATIONAL, confidence 8/10, `DailyPlanner/Support/EdgeAutoScroll.swift:137` (Codex outside voice)
Plan baseline: the original proposal: backlog frames reuse `frameBase`, and the plan's failure table says a wheel scroll resyncs.
Runtime evidence: `:137` `abs(actual - requested) > resyncDistance ? actual : requested` with `resyncDistance` 30 pt: a move of 30 pt or less in a frame is overwritten. A backlog drag leaves the scroll view enabled; a block drag disables it. Factual correction applied to the failure table. Whether the Mac delivers wheel events during a system drag is unknown.
Comparison grid:

| Choice | Current | A | B | C | D |
|---|---|---|---|---|---|
| R5 wheel input while in the top zone | `frameBase` reused, proposed | backlog frames resync on any external move over 1 pt | `frameBase` reused: small moves are overwritten while the pointer holds in the zone | unchanged until probed | proposal unresolved |
| R1 to R4 | D1, D2, D4 approved; R3 probe (D3) | unchanged | unchanged | unchanged | unchanged |

Question D5:
D5 — Should a small scroll-wheel move be able to interrupt the top-edge scroll?
Project/branch/task: daily-planner, claude/competent-chaplygin-e610ff, Mac top-edge auto-scroll during a backlog drag.
ELI10: While you hold a task near the top, the app scrolls the day by itself. If you also nudge the scroll wheel by a small amount, the next automatic step overwrites your nudge. A large scroll still gets through, and moving the pointer out of the top zone stops the automatic scroll.
Stakes if we pick wrong: either small wheel nudges do nothing inside the top zone, or the automatic scroll stutters.
Recommendation: B because the pointer in the top zone is already asking to scroll up, and the frames must build on the requested offset since the view can lag behind it.
Note: options differ in kind, not coverage — no completeness score.
Pros / cons:
A) Apply this change
  ✅ Any wheel nudge over a point takes effect, even while the pointer holds in the zone
  ✅ The scroll view's real position would always be what the next step starts from
  ❌ A view that lags its requested offset would reset every frame and scroll slowly
B) Keep current value (recommended)
  ✅ Uses the same tested frame rule as block dragging, with no second threshold to tune
  ✅ Moving the pointer out of the 44-point zone hands control back to the wheel at once
  ❌ Wheel nudges of 30 points or less per frame are lost while the pointer is in the zone
C) Investigate first
  ✅ Would show whether the Mac even delivers wheel input during a system drag
  ✅ Would show how far the view lags the requested offset on a real display
  ❌ A synthetic drag cannot show how wheel input behaves during a real drag session
D) Defer this change
  ✅ Keeps the frame rule as it is while the rest of the feature goes ahead
  ✅ The limitation stays written in the plan for anyone who runs into it
  ❌ The wheel behaviour during a backlog drag stays unchecked at ship time
Net: one shared, tested frame rule against responsiveness to a rare second input.
Header: Wheel
Options:
A) Apply this change
Backlog frames resync on external moves over 1 pt. ✅ Nudges work. ✅ Starts from the real position. ❌ A lagging view could crawl. Effort: human ~1 h / CC ~10 min. Risk: medium. Maintenance: a second threshold. Other decisions unchanged.
B) Keep current value (recommended)
Reuse frameBase; document that small wheel moves are overwritten in the zone. ✅ One tested rule. ✅ Leaving the zone returns control. ❌ Small nudges lost in the zone. Effort: none. Risk: low. Maintenance: none. Other decisions unchanged.
C) Investigate first
Probe wheel input and offset lag; remedy pending. ✅ Evidence on delivery. ✅ Evidence on lag. ❌ A synthetic drag can't show it. Effort: human ~1 h / CC ~15 min. Risk: low. Maintenance: none. Other decisions unchanged.
D) Defer this change
Leave this proposal unresolved. ✅ Rule unchanged. ✅ Limitation recorded. ❌ Unchecked. Effort: none. Risk: low. Maintenance: none. Other decisions unchanged.

State: approved
Actual answer: B) Keep current value; D5, auto-decided by the plan-tune adjudicator hook
Accepted scope: `frameBase` is reused. The plan says a wheel move of 30 pt or less is overwritten while the pointer holds in the zone; wheel input during a Mac drag is untested.
History: none

Approval readiness: PASS. R1 (D1), R2 (D2), R4 (D4), R5 (D5) approved. R3 (D3) approves the probe only; its remedy stays pending.

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | codex, via `/plan-eng-review` | Independent 2nd opinion | 1 | completed | 3 findings: R3 probe, R4 and R5 kept as proposed |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | ISSUES OPEN | 3 issues, 0 critical gaps |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | — | — |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** codex (gpt-6.1-sol), plan review, completed, 3 findings.
- **CROSS-MODEL:** the native review found the macOS 26 limit on the cancel signal and the block-drag proof gap; codex alone raised the pointer timing, release position and wheel input. No finding was raised by both.
- **VERDICT:** Eng review has no pending approval that blocks implementation; its status stays ISSUES OPEN until the R3 probe reports.

**UNRESOLVED DECISIONS:**
- R3: whether the pointer position needs another source, waiting on the approved probe (D3)
